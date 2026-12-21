#!/usr/bin/env bash
# [MISE] description="Lint the GitHub workflows with arbitre and zizmor"
#
# Both tools read every workflow under .github/workflows. Each is believed
# only after it has refused a planted defect, and the number of workflows that
# zizmor completed is compared with the number git lists, so a run that read
# less than the directory cannot pass.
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

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: zizmor and arbitre found nothing in ${want} workflow(s), and each refused a planted defect"
