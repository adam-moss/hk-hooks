#!/usr/bin/env bash
# [MISE] description="Check every file states its copyright and licence (REUSE)"
#
# Two things are checked, and each is a failure on its own:
#
# - The REUSE tool reports the tree compliant: every file has copyright and
#   licence information, every licence named has its text under LICENSES/,
#   and every text there is named by something. A planted file with neither
#   must be reported first, so a tool that read nothing cannot pass.
# - The files the tool examined are the files git knows about, less the ones
#   the REUSE specification excludes: REUSE.toml itself, anything under a
#   LICENSES/ directory, and a file named LICENSE or COPYING. A file the tool
#   skipped for another reason is one nothing says the licence of.
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it, so a script run from
# inside another project's task would otherwise name the wrong tree.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

"${ROOT}/scripts/require-tool.sh" reuse python3 git || exit 1

fail=0

# The planted case, in a directory of its own: one file with no copyright or
# licence information, which the tool must report.
sample="$(mktemp -d)"
trap 'rm -rf "${sample}"' EXIT
printf 'no copyright or licence here\n' >"${sample}/uncovered.txt"
status=0
output="$(reuse --root "${sample}" lint 2>&1)" || status=$?
case "${status}:${output}" in
  1:*"uncovered.txt"*) ;;
  *)
    echo "FAIL: reuse did not report a file with no copyright or licence (status ${status}), so its verdict on this tree means nothing" >&2
    printf '%s\n' "${output}" >&2
    fail=1
    ;;
esac

status=0
report="$(reuse lint --json 2>&1)" || status=$?
expected="$(git ls-files --cached --others --exclude-standard |
  grep -Ev '^REUSE\.toml$|(^|/)LICENSES/|(^|/)(LICENSE|COPYING)([.-][^/]*)?$' |
  LC_ALL=C sort -u || true)"
summary="$(printf '%s\n' "${report}" | python3 -I -c '
import json, sys
try:
    report = json.load(sys.stdin)
except ValueError as error:
    print(f"unreadable: {error}")
    sys.exit(0)
summary = report["summary"]
paths = sorted({item["path"] for item in report["files"]})
print("compliant" if summary["compliant"] else "not compliant")
print(summary["files_total"], summary["files_with_copyright_info"], summary["files_with_licensing_info"])
print(" ".join(summary["used_licenses"]))
print("\n".join(paths))
')"
verdict="$(printf '%s\n' "${summary}" | sed -n 1p)"
if [ "${verdict}" != "compliant" ] || [ "${status}" -ne 0 ]; then
  echo "FAIL: reuse reports this tree ${verdict} (status ${status}):" >&2
  reuse lint >&2 || true
  fail=1
fi
read -r total copyright licensing <<<"$(printf '%s\n' "${summary}" | sed -n 2p)"
used="$(printf '%s\n' "${summary}" | sed -n 3p)"
examined="$(printf '%s\n' "${summary}" | sed -n '4,$p' | sed '/^$/d' | LC_ALL=C sort -u)"
# reuse reads git's ignore rules once, when it starts, so a file another gate
# creates and git ignores while the tree is walked is examined although git
# never lists it: lint:spelling's probe, written beside its config, is one,
# and lint runs the two at once. A file git ignores now is no file this
# project ships, so it is dropped before the comparison rather than reported.
if [ -n "${examined}" ]; then
  ignored="$(printf '%s\n' "${examined}" | git check-ignore --stdin || true)"
  if [ -n "${ignored}" ]; then
    examined="$(printf '%s\n' "${examined}" | grep -vxF -- "${ignored}" || true)"
    # The verdict above already covered the dropped files, so they leave the
    # counts too: what is reported is what this project ships.
    dropped="$(printf '%s\n' "${ignored}" | grep -c .)"
    total=$((total - dropped))
    copyright=$((copyright - dropped))
    licensing=$((licensing - dropped))
  fi
fi
want="$(printf '%s\n' "${expected}" | grep -c . || true)"
if [ "${want}" -eq 0 ]; then
  echo "FAIL: git lists no file REUSE must cover, so this check would measure nothing" >&2
  fail=1
fi
if [ "${examined}" != "${expected}" ]; then
  echo "FAIL: reuse examined ${total:-no} file(s) where git lists ${want}; the difference (< reuse, > git):" >&2
  diff <(printf '%s\n' "${examined}") <(printf '%s\n' "${expected}") >&2 || true
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: reuse covers ${licensing} of ${want} file(s) with a licence and ${copyright} with a copyright, using ${used}, and reported the planted uncovered file"
