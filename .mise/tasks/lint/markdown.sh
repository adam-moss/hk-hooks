#!/usr/bin/env bash
# [MISE] description="Lint markdown with rumdl"
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it, so a script run from
# inside another project's task would otherwise name the wrong tree.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

# rumdl must be able to START, not merely be on PATH: the sample below reads a
# rumdl that cannot start as one that accepted the sample, and would blame
# .rumdl.toml for the kernel's refusal.
"${ROOT}/scripts/require-tool.sh" rumdl || exit 1

# rumdl reports a key in .rumdl.toml it does not know as a "[config warning]",
# carries on, and exits 0: with `extend-enable` misspelt it drops the opt-in
# rules and reports no issues over a file they reject. So a configuration
# warning fails the gate, and a clean run is believed only after a sample one
# of those rules must reject has been rejected, which also holds when rumdl
# reads no .rumdl.toml at all and so has nothing to warn about. MD088, opt-in,
# rejects a curly apostrophe; rumdl reads the sample from standard input with
# this repository's configuration. The apostrophe is written as its UTF-8
# bytes because lint:punctuation rejects the character in this file.
status=0
canary="$(printf 'The maintainer\342\200\231s note.\n' | rumdl check - 2>&1)" || status=$?
case "${canary}" in
  *"[MD088]"*) ;;
  *)
    echo "FAIL: rumdl accepted a curly apostrophe (status ${status}), so .rumdl.toml's opt-in rules are not in force" >&2
    printf '%s\n' "${canary}" >&2
    exit 1
    ;;
esac

# rumdl also exits 0 having examined no file, the status a clean run has: with
# every markdown file excluded or ignored it prints "No markdown files left to
# check", and with none to find "No markdown files found to check". This
# repository ships markdown, so either means the check measured nothing.
status=0
output="$(rumdl check . 2>&1)" || status=$?
printf '%s\n' "${output}"
case "${output}" in
  *"[config warning]"*)
    echo "FAIL: rumdl ignored part of .rumdl.toml; the warning above names it" >&2
    exit 1
    ;;
  *"No markdown files left to check"* | *"No markdown files found to check"*)
    echo "FAIL: rumdl examined no file, so this check measured nothing; the line above says why" >&2
    exit 1
    ;;
esac
if [ "${status}" -ne 0 ]; then
  echo "FAIL: rumdl reported the problems above (status ${status})" >&2
  exit "${status}"
fi
echo "OK: rumdl found no problem, with .rumdl.toml's opt-in rules shown to be in force"
