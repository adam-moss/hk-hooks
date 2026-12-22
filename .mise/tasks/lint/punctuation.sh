#!/usr/bin/env bash
# [MISE] description="Reject disallowed Unicode punctuation, ruled dividers, and unpaired regions"

#
# Enforce the punctuation rules of this repository: no em-dashes, en-dashes,
# arrows, smart quotes, ellipsis characters, non-breaking spaces, or emoji; and
# the comment rule: sections are marked by `# region <title>` and `# endregion`
# pairs, which editors fold, never by a ruled divider such as `# ----` or
# `# ====`.
#
# Only tracked text files are checked. Generated environments such as .venv,
# build output, and dependency trees must not affect repository lint results.
#
# That makes this check's coverage exactly the set of files git tracks.

set -euo pipefail

export LC_ALL=C.UTF-8

# U+2010..U+2015 hyphens and dashes, U+2018/U+2019 and U+201C/U+201D smart
# quotes, U+2026 ellipsis, U+2192 rightwards arrow, U+00A0 non-breaking space.
# Emoji: U+1F000..U+1FAFF (pictographs, emoticons, symbols), the dingbats and
# symbols that are emoji (U+2705, U+2728, U+274C, U+274E, U+2753..U+2755,
# U+2757, U+26A0, U+26D4, U+2B50, and U+2B55), and the variation selector
# U+FE0F and joiner U+200D that build a sequence. The plain check mark U+2714
# and cross U+2717 are not listed, because docs/reference/hk-behaviour.md quotes the
# output of hk, which prints them.
PATTERN='[\x{2010}-\x{2015}\x{2018}\x{2019}\x{201C}\x{201D}\x{2026}\x{2192}\x{00A0}\x{1F000}-\x{1FAFF}\x{2705}\x{2728}\x{274C}\x{274E}\x{2753}-\x{2755}\x{2757}\x{26A0}\x{26D4}\x{2B50}\x{2B55}\x{FE0F}\x{200D}]'

# The licence texts under LICENSES/ are published verbatim, and the Creative
# Commons texts use typographic quotes. Changing a legal text to satisfy a
# style rule would change what the licence says.
EXCLUDE=(':!node_modules/**' ':!LICENSES/**')

hits="$(mktemp)"
trap 'rm -f "${hits}"' EXIT

# git grep operates only on files tracked by Git and skips binary files by
# default. This is deliberately preferred to grep -r so local virtualenvs and
# other generated files cannot make CI fail.
status=0
git grep -nIP "${PATTERN}" -- . "${EXCLUDE[@]}" >"${hits}" || status=$?

# git grep returns 1 for no matches, and >1 for an actual error.
if [ "${status}" -gt 1 ]; then
  echo "FAIL: punctuation check could not inspect the tracked files" >&2
  exit "${status}"
fi

if [ -s "${hits}" ]; then
  echo "FAIL: disallowed Unicode punctuation or emoji (use - or -- instead, and words for emoji)"
  sed 's/^/  /' "${hits}"
  exit 1
fi

# The number examined, not just the verdict. An exclusion that grew to swallow
# the tree would otherwise read exactly like a clean run.
examined=0
while IFS= read -r _; do
  examined=$((examined + 1))
done < <(git grep -lI '' -- . "${EXCLUDE[@]}")

if [ "${examined}" -eq 0 ]; then
  echo "FAIL: no tracked text files were examined; this check measured nothing" >&2
  exit 1
fi

# region Ruled dividers and region pairs
#
# A divider is a comment line, after `#` or `//`, that holds nothing but a
# run of four or more `-` or `=`. Markdown tables, YAML document markers, and
# rules in prose are not comments and are not matched.
DIVIDER='^[[:space:]]*(#|//)[[:space:]]?(-{4,}|={4,})[[:space:]]*$'
status=0
git grep -nIE "${DIVIDER}" -- . "${EXCLUDE[@]}" >"${hits}" || status=$?
if [ "${status}" -gt 1 ]; then
  echo "FAIL: the divider check could not inspect the tracked files" >&2
  exit "${status}"
fi
if [ -s "${hits}" ]; then
  echo "FAIL: ruled divider(s); mark the section with '# region <title>' and '# endregion'"
  sed 's/^/  /' "${hits}"
  exit 1
fi

# Every `region` is closed by an `endregion` in the same file, in order.
regions=0
unpaired="$(git grep -lIE '^[[:space:]]*(#|//)[[:space:]]?(end)?region\b' -- . "${EXCLUDE[@]}" |
  while IFS= read -r file; do
    awk -v file="${file}" '
      /^[[:space:]]*(#|\/\/)[[:space:]]?region([[:space:]]|$)/ { depth++; opened++; next }
      /^[[:space:]]*(#|\/\/)[[:space:]]?endregion([[:space:]]|$)/ {
        if (depth == 0) { printf "%s:%d: endregion with no open region\n", file, NR; bad = 1 }
        else depth--
      }
      END {
        if (depth > 0) printf "%s: %d region(s) never closed\n", file, depth
        printf "COUNT %d\n", opened
      }' "${file}"
  done)" || {
  echo "FAIL: the region check could not read the tracked files" >&2
  exit 1
}
while IFS= read -r line; do
  case "${line}" in
    "COUNT "*) regions=$((regions + ${line#COUNT })) ;;
  esac
done <<<"${unpaired}"
problems="$(printf '%s\n' "${unpaired}" | grep -v '^COUNT ' || true)"
if [ -n "${problems}" ]; then
  echo "FAIL: region and endregion lines do not pair"
  printf '%s\n' "${problems}" | sed 's/^/  /'
  exit 1
fi
# endregion

echo "OK: no disallowed Unicode punctuation and no ruled divider in ${examined} tracked text file(s), and all ${regions} region(s) close"
