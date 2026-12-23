#!/usr/bin/env bash
# [MISE] description="Scan every commit in the git history for exposed secrets"
#
# lint:secrets scans the tracked tree, which is what a pull request changes.
# A secret committed and then deleted is no longer in the tree and is still in
# every clone, so this scans the history as well. The weekly
# scheduled-secrets workflow runs it.
#
# Run through mise, betterleaks comes from mise.lock: its checksum and its
# attestation are both verified, and its version is the one mise.toml pins,
# which is the version .betterleaks.toml was written for.
#
# Live validation stays off: detection needs no network, and a gate that sends
# candidate secrets to third parties to check them does something this
# repository never asked it to do.
#
# Without -e, because every command whose status matters is tested where it
# runs and its failure reported with what it means.
set -uo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}" || exit 1

"${ROOT}/scripts/require-tool.sh" betterleaks git || exit 1

if [ ! -f .betterleaks.toml ]; then
  echo "FAIL: .betterleaks.toml is missing; the scan would run with the default rules" >&2
  exit 1
fi

# A shallow clone holds part of the history, and a scan of part of it passes
# over every commit it was never given. actions/checkout is shallow unless
# fetch-depth is 0.
if ! shallow="$(git rev-parse --is-shallow-repository)"; then
  echo "FAIL: git could not say whether this clone is shallow" >&2
  exit 1
fi
if [ "${shallow}" != "false" ]; then
  echo "FAIL: this clone is shallow, so most of the history is not here to scan;" >&2
  echo "      fetch it all ('git fetch --unshallow', or fetch-depth: 0)" >&2
  exit 1
fi

if ! commits="$(git rev-list --count --all)"; then
  echo "FAIL: git could not count the commits to scan" >&2
  exit 1
fi
if [ "${commits}" -eq 0 ]; then
  echo "FAIL: the repository has no commits; this scan would measure nothing" >&2
  exit 1
fi

# With no ref, betterleaks walks HEAD and every ref that is not a note, and
# contacts no credential provider unless told to. Three more resources are
# added to what it reads by default: merge patches, because a conflict
# resolution can add a secret; commit messages, because a secret pasted into
# one is in the history and in no file; and tag messages, for the same reason.
if ! betterleaks git . \
  --config .betterleaks.toml \
  --include=merges,commit-messages,tag-messages \
  --no-banner --no-color --redact; then
  echo "FAIL: betterleaks reported a secret, or could not complete, in ${commits} commit(s)" >&2
  exit 1
fi
echo "OK: betterleaks found no secret in all ${commits} commit(s) of every ref"
