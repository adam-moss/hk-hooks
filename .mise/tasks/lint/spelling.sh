#!/usr/bin/env bash
# [MISE] description="Check British spelling with cspell"
#
# cspell reads every file git knows about, apart from what .cspell.config.yaml
# ignores, with British English and the project word list. Four things are
# checked, and each is a failure on its own:
#
# - Every dictionary named in the configuration exists. cspell reports an
#   unknown dictionary name nowhere, so a typo would read as coverage.
# - cspell reports a misspelling it is given, so a run that read no
#   configuration cannot pass as a clean one.
# - cspell examined every file in the list, and the count is printed.
# - Every entry of .cspell/project-words.txt appears in some file, as a word or
#   inside an identifier, so the list does not keep a word that nothing needs.
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

"${ROOT}/scripts/require-tool.sh" cspell node git || exit 1

fail=0

# Dictionary names.
if ! known="$(cspell dictionaries --no-color 2>&1)"; then
  echo "FAIL: cspell could not list its dictionaries" >&2
  printf '%s\n' "${known}" >&2
  exit 1
fi
known="$(printf '%s\n' "${known}" | awk 'NR > 1 { sub(/\*$/, "", $1); print $1 }')"
names="$(awk '/^dictionaries:/ { on = 1; next } on && /^  - / { print $2; next } on { exit }' .cspell.config.yaml)"
if [ -z "${names}" ]; then
  echo "FAIL: .cspell.config.yaml names no dictionary, so this check cannot test them" >&2
  fail=1
fi
while IFS= read -r name; do
  [ -n "${name}" ] || continue
  if ! grep -qx -- "${name}" <<<"${known}" && [ "${name}" != "project-words" ]; then
    echo "FAIL: .cspell.config.yaml names the dictionary '${name}', which cspell does not have" >&2
    fail=1
  fi
done <<<"${names}"

# A misspelling that must be reported, read through this repository's
# configuration. A cspell that read none would pass it. The misspelling is
# deliberate, so the directive below tells cspell to leave this one line alone.
# cspell:disable-next-line
bad="recieved"
status=0
output="$(printf 'The maintainers %s a letter.\n' "${bad}" | cspell lint --no-progress --no-summary --config "${ROOT}/.cspell.config.yaml" stdin 2>&1)" || status=$?
case "${status}:${output}" in
  1:*"Unknown word (${bad})"*) ;;
  *)
    echo "FAIL: cspell did not report a planted misspelling (status ${status}), so it checks nothing" >&2
    printf '%s\n' "${output}" >&2
    fail=1
    ;;
esac

# The files git knows about, which is also what cspell reads: untracked files
# count so a new file is checked before it is committed; ignored ones do not.
# The pathspec mirrors ignorePaths in .cspell.config.yaml.
list="$(mktemp)"
trap 'rm -f "${list}"' EXIT
git ls-files --cached --others --exclude-standard -z -- . \
  ':(exclude).superpowers' ':(exclude)mise.lock' ':(exclude)mise.devcontainer.lock' ':(exclude).mise/locks' \
  ':(exclude).pkl-package' ':(exclude).shellspec-local' ':(exclude)LICENSES' | tr '\0' '\n' >"${list}"
want="$(grep -c . "${list}" || true)"
if [ "${want}" -eq 0 ]; then
  echo "FAIL: git lists no file, so this check would measure nothing" >&2
  exit 1
fi
status=0
output="$(cspell lint --no-progress --config "${ROOT}/.cspell.config.yaml" --file-list stdin <"${list}" 2>&1)" || status=$?
printf '%s\n' "${output}"
got="$(printf '%s\n' "${output}" | sed -n 's/^CSpell: Files checked: \([0-9][0-9]*\),.*/\1/p')"
if [ -z "${got}" ]; then
  echo "FAIL: cspell did not report how many files it checked, so the count cannot be compared" >&2
  exit 1
fi
if [ "${got}" -ne "${want}" ]; then
  echo "FAIL: cspell checked ${got} file(s) where git lists ${want}" >&2
  fail=1
fi
if [ "${status}" -ne 0 ]; then
  echo "FAIL: cspell reported the problems above (status ${status})" >&2
  fail=1
fi

# A project word that nothing uses.
words=0
unused=0
while IFS= read -r word; do
  [ -n "${word}" ] || continue
  words=$((words + 1))
  if ! grep -rIiqF --exclude-dir=.git --exclude-dir=.superpowers --exclude-dir=.pkl-package \
    --exclude-dir=.shellspec-local --exclude-dir=LICENSES --exclude=project-words.txt --exclude=mise.lock \
    -- "${word}" . 2>/dev/null; then
    echo "FAIL: .cspell/project-words.txt holds '${word}', which no file uses" >&2
    unused=$((unused + 1))
  fi
done <.cspell/project-words.txt
if [ "${unused}" -ne 0 ]; then
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: cspell checked ${got} of ${want} file(s), reported a planted misspelling, and all ${words} project word(s) are used"
