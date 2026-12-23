#!/usr/bin/env bash
# [MISE] description="Fail when a task has changed a tracked file or left one untracked: run it after the gates"
#
# A gate reads the tree; it must not write it. A task that rewrites a tracked
# file, such as a formatter or a lockfile update, shows only in `git status`,
# which nobody reads in CI. Every workflow runs this as the last step of each
# job that runs a task, and lint:workflows holds them to that, so a task that
# changes the checkout fails the job that ran it, with the difference printed.
#
# It compares the working tree with the index, not with HEAD, so it also works
# with work in progress: stage what you meant to change, run the gates, and
# this reports only what they changed. A CI checkout starts with the index
# equal to HEAD, so there it covers every tracked file.
#
# Untracked files count as well, unless the ignore file denies them, because a
# file a task leaves that is not denied is one the next commit would pick up.
#
# It is not part of `lint`, because lint's gates run in parallel and this has
# to run after all of them.
set -euo pipefail

# The script's own location, not MISE_PROJECT_ROOT, which every child inherits.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

"${ROOT}/scripts/require-tool.sh" git || exit 1

if ! changed="$(git diff --name-status)" ||
  ! untracked="$(git ls-files --others --exclude-standard)" ||
  ! tracked="$(git ls-files | wc -l | tr -d ' ')"; then
  echo "FAIL: git could not compare the working tree with the index; nothing was checked" >&2
  exit 1
fi

status=0
if [ -n "${changed}" ]; then
  echo "FAIL: a task changed tracked file(s); a gate must read the tree, not write it" >&2
  printf '%s\n' "${changed}" | sed 's/^/  /' >&2
  git --no-pager diff --stat >&2
  status=1
fi
if [ -n "${untracked}" ]; then
  echo "FAIL: a task left file(s) the ignore file does not deny, which the next commit would pick up" >&2
  printf '%s\n' "${untracked}" | sed 's/^/  /' >&2
  status=1
fi
if [ "${status}" -eq 0 ]; then
  echo "OK: none of the ${tracked} tracked file(s) was changed by the tasks that ran before this, and no task left a file the ignore file does not deny"
fi
exit "${status}"
