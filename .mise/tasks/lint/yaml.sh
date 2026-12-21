#!/usr/bin/env bash
# [MISE] description="Lint YAML with ryl"
#
# ryl applies the rules in .ryl.toml to every YAML file in the tree. Three
# things are checked, and each is a failure on its own:
#
# - The rules are in force. A sample with no document start must be refused,
#   so a ryl that read no configuration (and so enabled no rule, which is its
#   default) cannot pass as a clean run.
# - ryl examines every YAML file git knows about, apart from what .ryl.toml
#   excludes: the list it would lint is compared with the one git gives.
# - ryl finds nothing in them.
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

"${ROOT}/scripts/require-tool.sh" ryl git || exit 1

CONFIG="${ROOT}/.ryl.toml"
fail=0

# The sample is read with this repository's own configuration, from a
# directory of its own, so that nothing in the tree decides the result. The
# format is parsable whatever the CI system: the automatic choice under GitHub
# Actions is workflow annotations, which do not name the rule.
samples="$(mktemp -d)"
trap 'rm -rf "${samples}"' EXIT
printf 'key: value\n' >"${samples}/plain.yml"
status=0
output="$(cd "${samples}" && ryl check --no-cache -f parsable -c "${CONFIG}" plain.yml 2>&1)" || status=$?
case "${status}:${output}" in
  1:*"(document-start)"*) ;;
  *)
    echo "FAIL: ryl accepted a YAML file with no document start (status ${status}), so .ryl.toml's rules are not in force" >&2
    printf '%s\n' "${output}" >&2
    fail=1
    ;;
esac

# What ryl would lint, against what git says is there. Untracked files count,
# so a new file is linted before it is committed; ignored ones do not. The
# pathspec mirrors .ryl.toml's `exclude`.
expected="$(git ls-files --cached --others --exclude-standard -- '*.yml' '*.yaml' ':(exclude).mise/locks/' ':(exclude).superpowers/' ':(exclude).pkl-package/' | LC_ALL=C sort -u)"
if ! listed="$(ryl check --no-cache -c "${CONFIG}" --list-files . 2>&1)"; then
  echo "FAIL: ryl could not list the files it would lint" >&2
  printf '%s\n' "${listed}" >&2
  exit 1
fi
listed="$(printf '%s\n' "${listed}" | sed 's|^\./||' | LC_ALL=C sort -u)"
want="$(printf '%s\n' "${expected}" | grep -c . || true)"
got="$(printf '%s\n' "${listed}" | grep -c . || true)"
if [ "${want}" -eq 0 ]; then
  echo "FAIL: git lists no YAML file, so this check would measure nothing" >&2
  fail=1
fi
if [ "${listed}" != "${expected}" ]; then
  echo "FAIL: ryl would lint ${got} YAML file(s) where git lists ${want}; the difference (< ryl, > git):" >&2
  diff <(printf '%s\n' "${listed}") <(printf '%s\n' "${expected}") >&2 || true
  fail=1
fi

status=0
ryl check --no-cache -c "${CONFIG}" . || status=$?
if [ "${status}" -ne 0 ]; then
  echo "FAIL: ryl found problems in the YAML above (status ${status})" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ryl found nothing in ${got} of ${want} YAML file(s) and refused a file with no document start"
