#!/usr/bin/env sh
# [MISE] description="Check every document's front matter: six fields, or none on a conventional file"
#
# Every tracked Markdown document carries front matter with title, subtitle,
# description, owner, diataxis_type, and icon. diataxis_type names one of the
# four Diataxis types, and icon is a Lucide icon written lucide/ followed by a
# lower-case hyphenated name, README.md included. The files whose names a forge or a
# tool defines carry none: CHANGELOG.md, CONTRIBUTING.md, SECURITY.md,
# SUPPORT.md, CODE_OF_CONDUCT.md, AGENTS.md, and CLAUDE.md, wherever they are. Files under
# .github/ and .gitlab/ are left alone: the forge defines their front matter,
# where they have any.
set -eu

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "${ROOT}" || exit 1

# check_file prints nothing for a file that follows its rule, and one line
# naming the defect for a file that does not. $2 is "exempt" or "document".
check_file() {
  awk -v kind="$2" '
    kind == "exempt" && !started {
      started = 1
      if ($0 == "---") { print "carries front matter, which a conventional file must not"; bad = 1 }
      exit
    }
    NR == 1 {
      if ($0 != "---") {
        if (kind == "document") { print "has no front matter"; bad = 1 }
        exit
      }
      if (kind == "exempt") { print "carries front matter, which a conventional file must not"; bad = 1; exit }
      open = 1
      next
    }
    open && $0 == "---" { closed = 1; exit }
    open && match($0, /^[a-z_]+:/) {
      key = substr($0, 1, RLENGTH - 1)
      value = substr($0, RLENGTH + 1)
      gsub(/^[ \t]+|[ \t]+$/, "", value)
      gsub(/^["\047]|["\047]$/, "", value)
      seen[key] = value
    }
    END {
      if (bad || kind == "exempt") exit
      if (!open) { print "has no front matter"; exit }
      if (!closed) { print "has front matter that is never closed"; exit }
      split("title subtitle description owner diataxis_type icon", required, " ")
      for (i = 1; i <= 6; i++) {
        if (!(required[i] in seen) || seen[required[i]] == "") {
          missing = missing " " required[i]
        }
      }
      if (missing != "") { print "lacks" missing; exit }
      type = seen["diataxis_type"]
      if (type != "tutorial" && type != "how-to" && type != "reference" && type != "explanation") {
        print "names diataxis_type \"" type "\", which is not tutorial, how-to, reference, or explanation"
        exit
      }
      if (seen["icon"] !~ /^lucide\/[a-z0-9]+(-[a-z0-9]+)*$/) {
        print "names icon \"" seen["icon"] "\", which is not lucide/ and a lower-case hyphenated name"
      }
    }
  ' "$1"
}

kind_of() {
  case "$1" in
    .github/* | */.github/* | .gitlab/* | */.gitlab/*)
      echo forge
      return
      ;;
  esac
  case "${1##*/}" in
    CHANGELOG.md | CONTRIBUTING.md | SECURITY.md | SUPPORT.md | \
      CODE_OF_CONDUCT.md | AGENTS.md | CLAUDE.md)
      echo exempt
      ;;
    *) echo document ;;
  esac
}

# The gate is believed only once it has rejected a document that lacks a
# field and a conventional file that carries front matter; a check_file that
# accepts everything would otherwise pass the tree it was given.
probe="$(mktemp)"
trap 'rm -f "${probe}"' EXIT
printf '%s\n' '---' 'title: T' 'subtitle: S' 'description: D' 'diataxis_type: how-to' 'icon: lucide/book-open' '---' >"${probe}"
case "$(check_file "${probe}" document)" in
  "lacks owner") ;;
  *)
    echo "FAIL: the front matter check accepted a document with no owner, so it checks nothing" >&2
    exit 1
    ;;
esac
case "$(check_file "${probe}" exempt)" in
  "carries front matter"*) ;;
  *)
    echo "FAIL: the front matter check accepted front matter on a conventional file, so it checks nothing" >&2
    exit 1
    ;;
esac
listing="$(mktemp)"
trap 'rm -f "${probe}" "${listing}"' EXIT
git ls-files -- '*.md' >"${listing}"

total=0
documents=0
exempt=0
forge=0
failures=0
while IFS= read -r file; do
  [ -n "${file}" ] || continue
  total=$((total + 1))
  kind="$(kind_of "${file}")"
  case "${kind}" in
    forge)
      forge=$((forge + 1))
      continue
      ;;
    exempt) exempt=$((exempt + 1)) ;;
    *) documents=$((documents + 1)) ;;
  esac
  verdict="$(check_file "${file}" "${kind}")"
  if [ -n "${verdict}" ]; then
    echo "  ${file}: ${verdict}" >&2
    failures=$((failures + 1))
  fi
done <"${listing}"

tracked="$(wc -l <"${listing}" | tr -d ' ')"
if [ "${total}" -eq 0 ] || [ "${total}" -ne "${tracked}" ]; then
  echo "FAIL: examined ${total} Markdown file(s) of the ${tracked} git tracks, so the check measured less than the tree" >&2
  exit 1
fi
if [ "${failures}" -ne 0 ]; then
  echo "FAIL: ${failures} of ${total} Markdown file(s) break the front matter rule; each is named above" >&2
  exit 1
fi
echo "OK: all ${documents} document(s) carry the six front matter fields, all ${exempt} conventional file(s) carry none, and ${forge} forge template(s) are left to the forge, of ${total} tracked Markdown file(s)"
