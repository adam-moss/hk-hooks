#!/usr/bin/env bash
# [MISE] description="Lint the GitHub workflows with arbitre and zizmor"
#
# Both tools read every workflow under .github/workflows. Each is believed
# only after it has refused a planted defect, and the number of workflows that
# zizmor completed is compared with the number git lists, so a run that read
# less than the directory cannot pass.
#
# A third check reads the jobs: every job that runs a mise task must end with
# `mise run tree:unchanged`, so a task that changes the checkout fails the job
# that ran it. That rule is believed only after it has refused a planted job.
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

"${ROOT}/scripts/require-tool.sh" arbitre zizmor git || exit 1

fail=0

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
mkdir -p "${work}/.github/workflows"

# A workflow that uses an action by a movable tag and keeps the checkout
# credentials. zizmor must report it.
printf '%s\n' \
  '---' \
  'name: planted' \
  'on: push' \
  'jobs:' \
  '  planted:' \
  '    runs-on: ubuntu-24.04' \
  '    steps:' \
  '      - uses: actions/checkout@v4' >"${work}/.github/workflows/planted.yml"
status=0
(cd "${work}" && zizmor --offline .github/workflows >/dev/null 2>&1) || status=$?
if [ "${status}" -eq 0 ]; then
  echo "FAIL: zizmor accepted a workflow that uses an action by a movable tag, so it checks nothing" >&2
  fail=1
fi

# A workflow with a misspelt key. arbitre must refuse it.
printf '%s\n' \
  '---' \
  'name: planted' \
  'on: push' \
  'jobs:' \
  '  planted:' \
  '    runs-onn: ubuntu-24.04' \
  '    steps:' \
  '      - run: echo ok' >"${work}/.github/workflows/planted.yml"
status=0
(cd "${work}" && arbitre .github/workflows/planted.yml >/dev/null 2>&1) || status=$?
if [ "${status}" -eq 0 ]; then
  echo "FAIL: arbitre accepted a workflow with a misspelt key, so it checks nothing" >&2
  fail=1
fi

listed="$(git ls-files --cached --others --exclude-standard -- '.github/workflows/*.yml' '.github/workflows/*.yaml')"
want="$(printf '%s\n' "${listed}" | grep -c . || true)"
if [ "${want}" -eq 0 ]; then
  echo "FAIL: git lists no workflow, so this check would measure nothing" >&2
  exit 1
fi

status=0
output="$(zizmor --offline .github/workflows 2>&1)" || status=$?
printf '%s\n' "${output}"
got="$(printf '%s\n' "${output}" | grep -c 'completed \.github/workflows/' || true)"
if [ "${got}" -ne "${want}" ]; then
  echo "FAIL: zizmor completed ${got} workflow(s) where git lists ${want}" >&2
  fail=1
fi
if [ "${status}" -ne 0 ]; then
  echo "FAIL: zizmor reported the problems above (status ${status})" >&2
  fail=1
fi

status=0
# shellcheck disable=SC2086
arbitre ${listed} || status=$?
if [ "${status}" -ne 0 ]; then
  echo "FAIL: arbitre reported the problems above (status ${status})" >&2
  fail=1
fi

# region Every job that runs a task ends by proving the checkout unchanged
#
# A task that rewrites a tracked file or leaves an undenied one passes every
# gate and leaves the change in a checkout nobody reads. tree:unchanged fails
# on both, but only where it runs, so every job that runs a task must run it
# after its last other task. A comment line is not a step, and a job that
# runs no task has nothing to prove.

# unchanged_verdicts <workflow>: one line per job that runs a task, naming the
# job and "ok" when its last `mise run` is tree:unchanged, else "missing".
unchanged_verdicts() {
  awk '
    function flush() {
      if (job != "" && tasks > 0) print job, (last == "unchanged" ? "ok" : "missing")
    }
    /^jobs:[[:space:]]*$/ { in_jobs = 1; next }
    in_jobs && /^[^[:space:]#]/ { flush(); in_jobs = 0; job = "" }
    in_jobs && /^  [A-Za-z0-9_-]+:[[:space:]]*$/ {
      flush(); job = $1; sub(/:$/, "", job); tasks = 0; last = ""; next
    }
    in_jobs && job != "" && !/^[[:space:]]*#/ && /mise run / {
      if ($0 ~ /mise run tree:unchanged/) { last = "unchanged" } else { tasks++; last = "task" }
    }
    END { flush() }
  ' "$1"
}

# The rule is believed only once it has refused a job that runs a task and
# does not end with tree:unchanged, and accepted one that does.
printf '%s\n' \
  'jobs:' \
  '  planted:' \
  '    steps:' \
  '      - run: mise run lint' >"${work}/planted-unchanged.yml"
printf '%s\n' \
  'jobs:' \
  '  planted:' \
  '    steps:' \
  '      - run: mise run lint' \
  '      - run: mise run tree:unchanged' >"${work}/planted-unchanged-ok.yml"
if [ "$(unchanged_verdicts "${work}/planted-unchanged.yml")" != "planted missing" ] ||
  [ "$(unchanged_verdicts "${work}/planted-unchanged-ok.yml")" != "planted ok" ]; then
  echo "FAIL: the tree:unchanged rule did not tell a planted job that has the step from one that has not" >&2
  exit 1
fi

unchanged_jobs=0
unchanged_offences=0
for workflow in ${listed}; do
  if ! verdicts="$(unchanged_verdicts "${workflow}")"; then
    echo "FAIL: ${workflow} could not be read for its jobs' tasks" >&2
    exit 1
  fi
  while read -r job verdict; do
    [ -n "${job}" ] || continue
    unchanged_jobs=$((unchanged_jobs + 1))
    if [ "${verdict}" != ok ]; then
      if [ "${unchanged_offences}" -eq 0 ]; then
        echo "FAIL: a job runs a task and does not end with 'mise run tree:unchanged'," >&2
        echo "      so a task that changes the checkout passes there unseen:" >&2
      fi
      echo "  ${workflow}: ${job}" >&2
      unchanged_offences=$((unchanged_offences + 1))
    fi
  done <<<"${verdicts}"
done
if [ "${unchanged_jobs}" -eq 0 ]; then
  echo "FAIL: no job in ${want} workflow(s) runs a task; the tree:unchanged rule read nothing" >&2
  exit 1
fi
if [ "${unchanged_offences}" -ne 0 ]; then
  fail=1
fi
# endregion

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: zizmor and arbitre found nothing in ${want} workflow(s), each refused a planted defect, and all ${unchanged_jobs} job(s) that run a task end with mise run tree:unchanged"
