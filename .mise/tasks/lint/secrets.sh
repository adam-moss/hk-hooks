#!/usr/bin/env bash
# [MISE] description="Scan the tracked files for secrets, with the config this repository ships"

#
# Scan this repository for secrets, with the config it ships.
#
# The workflow scans on every push and pull request with `betterleaks fs`, so
# this runs the same command over the files git is tracking and prints how
# many it examined. A git-history scan is a different question.

# Without -e, because every command whose status matters is tested where it
# runs and its failure reported with what it means; under -e an unexpected
# failure would end the scan with the shell's message alone, naming no check.
# The cost is that nothing stops at a failure nobody tested for, so each step
# that lists, copies, or creates what the scan reads is tested, and its failure
# fails the gate before a scan over less than the tree can be believed.
set -uo pipefail

# The script's own location, and nothing else. mise exports MISE_PROJECT_ROOT
# into a task's environment and every child process inherits it, so a gate that
# read it would name the wrong tree when run from inside another project.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}" || exit 1

# The scanner must be able to START, not merely be on PATH. With a betterleaks
# that could not start, a gate would otherwise name a file it never read.
"${ROOT}/scripts/require-tool.sh" betterleaks || exit 1

if [ ! -f "${ROOT}/.betterleaks.toml" ]; then
  echo "FAIL: .betterleaks.toml is missing; the scan would run with the default rules" >&2
  echo "      and report the fixtures the redaction tests exist to redact" >&2
  exit 1
fi

# The config must load as betterleaks reads it. From version 2 an unknown key,
# such as the version 1 `allowlists` table, fails the load rather than being
# ignored, and `config check` also compiles every filter expression, so a
# config that would quietly scan with less than it says fails here first.
if ! check="$(betterleaks config check --config "${ROOT}/.betterleaks.toml" 2>&1)"; then
  echo "FAIL: .betterleaks.toml does not load as betterleaks reads it:" >&2
  while IFS= read -r line; do
    echo "        ${line}" >&2
  done <<<"${check}"
  exit 1
fi

# One scratch directory for the staged tree, the list it is built from, and
# the canaries, removed however the script ends. An unchecked mktemp leaves an
# empty name, and every path below it then names the root directory.
if ! work="$(mktemp -d)"; then
  echo "FAIL: no scratch directory could be created; nothing was scanned" >&2
  exit 1
fi
trap 'rm -rf "${work}"' EXIT
staging="${work}/tree"
listing="${work}/tracked"
canary_dir="${work}/canaries"
if ! mkdir "${staging}" "${canary_dir}"; then
  echo "FAIL: the scratch directory ${work} could not be laid out; nothing was scanned" >&2
  exit 1
fi

# The tracked files, copied out, so that scratch directories cannot change the
# result. Tracked rather than committed: an
# uncommitted secret is the one worth catching before it is committed.
#
# The list is written to a file, with git's status checked, before it is read:
# a loop fed by `< <(git ls-files -z)` never sees git fail, and a variable
# cannot hold the NUL that separates the names. Each copy is checked too: a
# tracked file deleted from the working tree, or one that cannot be read, is a
# file the scan never sees, and counting it as examined reports it clean.
if ! git ls-files -z >"${listing}"; then
  echo "FAIL: git could not list the tracked files; nothing was scanned" >&2
  exit 1
fi

examined=0
while IFS= read -r -d '' path; do
  examined=$((examined + 1))
  if ! mkdir -p "${staging}/$(dirname "${path}")" ||
    ! cp "${path}" "${staging}/${path}"; then
    echo "FAIL: the tracked file ${path} could not be copied for scanning, so it" >&2
    echo "      would not have been scanned. Restore it, or remove it from the" >&2
    echo "      index with 'git rm --cached'." >&2
    exit 1
  fi
done <"${listing}"

if [ "${examined}" -eq 0 ]; then
  echo "FAIL: git tracks no files here; this scan measured nothing" >&2
  exit 1
fi

# Before believing a clean scan, make the scanner prove it can report one.
#
# Everything above this point checks the gate's own inputs: that git tracks
# files, that the config loads, that no allowlist is silently OR'd. None of it
# says the tool does anything with them. A betterleaks whose rules failed to
# load, or a stub on PATH named betterleaks, passes every file it is given and
# this gate prints the same healthy count over a tree it never really read.
#
# So: three credential shapes, one file each, scanned with the same config as
# the real scan, and every one of them required to be reported. Three rather
# than one because a single shape going quiet is indistinguishable from the
# whole rule set going quiet, and this should be able to tell those apart.
#
# Two things about the canary values are load-bearing and neither is obvious:
#
#   They are built from fragments at run time. A detectable secret written
#   whole into this script would be a detectable secret in a TRACKED file,
#   which the real scan below would then report - the gate would fail on its
#   own probe, and the only fix would be an allowlist entry that also permits
#   that shape everywhere else. The concatenation keeps the literal out of the
#   tree while the file written at run time still carries it.
#
#   They are not the published example credentials. Those are allowlisted BY
#   the default rule set, which drops any finding matching `.+EXAMPLE$`, so the
#   textbook AWS key id from Amazon's own documentation is reported by nothing.
#   A probe built from it reports a working scanner as broken.
canaries=0
canary_failures=0

# plant <name> <file> <content> writes <content> to <file> in a directory of
# its own and scans that directory alone.
plant() {
  canaries=$((canaries + 1))
  local name="$1" file="$2" content="$3" probe="${canary_dir}/${canaries}"
  # A canary that was never written is scanned as an empty directory, which
  # reports nothing and would read as a scanner that cannot see this shape.
  if ! mkdir -p "$(dirname "${probe}/${file}")" ||
    ! printf '%s\n' "${content}" >"${probe}/${file}"; then
    echo "FAIL: the planted ${name} could not be written to ${probe}/${file}" >&2
    exit 1
  fi
  if betterleaks fs "${probe}" \
    --config "${ROOT}/.betterleaks.toml" \
    --no-banner --no-color --redact >/dev/null 2>&1; then
    echo "FAIL: betterleaks reported no leak in a planted ${name}" >&2
    canary_failures=$((canary_failures + 1))
  fi
}

plant "password" canary.conf "$(printf 'password = "%s"' 'Kx9wQz2Lm4Rt7Vb3Nc8Fh')"
plant "access-token" canary.conf "$(printf 'token = %s%s' 'ghp_' 'Ab3Kd9Xm2Qw7Zt4Rv6Yn1Pc8Hs5Jf0Lg2Bd')"
plant "webhook-url" canary.conf "$(printf 'url = https://hooks.slack.com/services/%s' 'T00000000/B00000000/XXXXXXXXXXXXXXXXXXXXXXXX')"

# The filter's bounds, shown to hold the same way. A filter drops a finding
# when its expression is true, so a clause that loses one of its && terms
# allows far more than it says while the scan of the tree still reports
# nothing. The public key it allows is therefore planted in another file, and
# another key of the same shape in the file it allows, and both must be
# reported. The key is built from fragments for the reason above.
mise_key="$(printf '%s%s' 'RWTC3g8W3z4RZK3V3qv7fa1QY4JEW' 'yBtqIHW+85QlJpZc5yG+uNYNBSZ')"
other_key="$(printf '%s%s' 'RWQf6LRCGA9i53mlYecO4IzT51TGP' 'pvWucNSCh1CBM0QTaLn73Y7GFO3')"
plant "allowed public key outside the file it is allowed in" elsewhere/Dockerfile \
  "$(printf 'ARG mise_key="%s"' "${mise_key}")"
plant "other key in the file the public key is allowed in" .devcontainer/Dockerfile \
  "$(printf 'ARG mise_key="%s"' "${other_key}")"

if [ "${canary_failures}" -ne 0 ]; then
  echo "      ${canary_failures} of ${canaries} planted credential(s) went unreported, so a" >&2
  echo "      clean run over the tree would mean nothing. Check that betterleaks is" >&2
  echo "      the real binary, that .betterleaks.toml still extends the default" >&2
  echo "      rules, and that each clause of its filter still names a rule, a path," >&2
  echo "      and a value; if a rule was retired upstream, replace that shape here." >&2
  exit 1
fi

if ! betterleaks fs "${staging}" \
  --config "${ROOT}/.betterleaks.toml" \
  --no-banner --no-color --redact; then
  echo "FAIL: betterleaks reported a secret in one of ${examined} tracked file(s)" >&2
  echo "      If it is a test fixture, allow it in .betterleaks.toml with a filter" >&2
  echo "      clause that names its rule, its path, and its value, joined with &&;" >&2
  echo "      anything else is a leak." >&2
  exit 1
fi

echo "OK: a scanner that reports all ${canaries} planted credential(s) finds none in ${examined} tracked file(s)"
