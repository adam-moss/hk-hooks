#!/usr/bin/env bash
#
# Fail when a scheduled workflow has not succeeded on main recently.
#
# A scheduled job that never starts is not a failure GitHub reports. A job
# waiting for a runner no one provides is cancelled after 24 hours, and a
# cancelled run sends no notification, so the weekly assurance checks can stop
# running for weeks while every visible check is green. This turns "has not
# passed lately" into a failed run of its own, which GitHub does report.
#
# The workflows checked are every one under .github/workflows that declares a
# `schedule:` trigger, other than the workflow that runs this script. They are
# read from the files rather than listed here, so a scheduled workflow added
# later is watched without an edit.
#
# Usage: scripts/scheduled-watchdog.sh
#
# Needs `gh`, authenticated through GH_TOKEN with `actions: read`, and
# GITHUB_REPOSITORY naming the repository. MAX_AGE_DAYS, 8 by default, is how
# long a workflow may go without a successful run on main: a weekly schedule
# with a day's grace.

# No -e, deliberately: every command whose status matters is tested where it
# runs, and its failure reported with what it means, rather than ending the
# script with no word of which check stopped or why.
set -uo pipefail

# The script's own location, not MISE_PROJECT_ROOT, which every child inherits.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}" || exit 1

"${ROOT}/scripts/require-tool.sh" gh || exit 1

if [ -z "${GITHUB_REPOSITORY:-}" ]; then
  echo "FAIL: GITHUB_REPOSITORY is not set, so there is no repository to ask" >&2
  exit 1
fi

max_age_days="${MAX_AGE_DAYS:-8}"
case "${max_age_days}" in
  '' | *[!0-9]*)
    echo "FAIL: MAX_AGE_DAYS must be a whole number of days, not '${max_age_days}'" >&2
    exit 1
    ;;
esac
max_age_seconds=$((max_age_days * 86400))

# The watchdog's own workflow is left out: it cannot report its own absence,
# and its failure is the signal.
SELF=".github/workflows/scheduled-watchdog.yml"

watched=()
for workflow in .github/workflows/*.yml; do
  [ -f "${workflow}" ] || continue
  [ "${workflow}" = "${SELF}" ] && continue
  # grep exits 1 when nothing matches, an answer, and 2 when it could not
  # read the file, which must not read as one.
  status=0
  grep -q '^[[:space:]]*schedule:' "${workflow}" || status=$?
  if [ "${status}" -gt 1 ]; then
    echo "FAIL: ${workflow} could not be read, so whether it is scheduled is unknown" >&2
    exit 1
  fi
  if [ "${status}" -eq 0 ]; then
    watched+=("${workflow}")
  fi
done

# A watchdog over nothing reports success having watched nothing.
if [ "${#watched[@]}" -eq 0 ]; then
  echo "FAIL: no scheduled workflow was found under .github/workflows" >&2
  exit 1
fi

now="$(date -u +%s)" || {
  echo "FAIL: the current time could not be read" >&2
  exit 1
}

failures=0
for workflow in "${watched[@]}"; do
  name="${workflow##*/}"
  created=""
  if ! created="$(gh run list \
    --repo "${GITHUB_REPOSITORY}" \
    --workflow "${name}" \
    --branch main \
    --status success \
    --limit 1 \
    --json createdAt \
    --jq '.[0].createdAt // ""')"; then
    echo "FAIL: the runs of ${name} could not be read" >&2
    failures=$((failures + 1))
    continue
  fi
  if [ -z "${created}" ]; then
    echo "FAIL: ${name} has never succeeded on main" >&2
    failures=$((failures + 1))
    continue
  fi
  if ! succeeded="$(date -u -d "${created}" +%s)"; then
    echo "FAIL: ${name} reported a run time that could not be read: ${created}" >&2
    failures=$((failures + 1))
    continue
  fi
  age=$((now - succeeded))
  if [ "${age}" -gt "${max_age_seconds}" ]; then
    echo "FAIL: ${name} last succeeded on main at ${created}, $((age / 86400)) day(s) ago" >&2
    echo "      the limit is ${max_age_days} day(s); look for runs waiting for a runner" >&2
    echo "      or cancelled, then re-run it with workflow_dispatch" >&2
    failures=$((failures + 1))
    continue
  fi
  echo "OK: ${name} last succeeded on main at ${created}"
done

if [ "${failures}" -ne 0 ]; then
  echo "FAIL: ${failures} of ${#watched[@]} scheduled workflow(s) have not succeeded within ${max_age_days} day(s)" >&2
  exit 1
fi
echo "OK: all ${#watched[@]} scheduled workflow(s) succeeded on main within ${max_age_days} day(s)"
