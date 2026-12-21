#!/usr/bin/env bash
# Prove that each named tool can start, and say what is missing when it cannot.
#
# `command -v` finds a file; it does not show that the file can run. A tool
# that is on PATH but cannot start (a dangling interpreter in its shebang, a
# truncated download) would otherwise be read as a gate that examined nothing
# and found nothing.
#
# Usage: scripts/require-tool.sh <tool> [<tool> ...]
#
# Exit status 0 when every tool can start, 1 at the first that cannot, and 2
# for a call with no tool named. Statuses 126 and 127 are the two a shell gives
# for "found it, could not run it"; any other status from --version is the
# tool's own business, because not every tool takes the flag.
set -uo pipefail

if [ "$#" -eq 0 ]; then
  echo "usage: ${0##*/} <tool> [<tool> ...]" >&2
  exit 2
fi

for tool in "$@"; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "FAIL: ${tool} is not installed; run 'mise install'" >&2
    exit 1
  fi
  status=0
  "${tool}" --version >/dev/null 2>&1 || status="$?"
  case "${status}" in
    126 | 127)
      echo "FAIL: ${tool} is on PATH but cannot be executed" >&2
      echo "      $(command -v "${tool}")" >&2
      echo "      Reinstall it with 'mise install --force ${tool}'." >&2
      exit 1
      ;;
    *) ;;
  esac
done
