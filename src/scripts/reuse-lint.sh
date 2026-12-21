#!/bin/sh
# Fails when the working tree is not compliant with the REUSE specification:
# a file without copyright and licence information, a licence named but with
# no text under LICENSES/, or a text that nothing names. Meant for pre-commit,
# after reuse-annotate. It reads the whole tree, not only the staged files,
# because a licence text and REUSE.toml decide the verdict for every file. It
# has no settings. It runs reuse with LC_ALL=C and no LANGUAGE, so that the
# report is in English whatever the person's settings are.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu
set -f

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

if ! command -v reuse >/dev/null 2>&1; then
  echo 'reuse-lint: the reuse tool is not installed or not on PATH' >&2
  exit 1
fi
rl_root=$(git rev-parse --show-toplevel) || {
  echo 'reuse-lint: this is not a git working tree' >&2
  exit 1
}
cd "$rl_root"

rl_status=0
rl_out=$(env LC_ALL=C LANGUAGE= reuse lint 2>&1) || rl_status=$?
if [ "$rl_status" -ne 0 ]; then
  printf '%s\n' "$rl_out" >&2
  echo >&2
  echo 'reuse-lint: the tree is not REUSE compliant. reuse-annotate adds a header to a staged file; a licence text comes from: reuse download <identifier>' >&2
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable' >&2
  exit 1
fi
exit 0
