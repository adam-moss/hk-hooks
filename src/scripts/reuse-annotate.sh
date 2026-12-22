#!/bin/sh
# Adds an SPDX header to each staged file that states no copyright or
# licence. Meant for pre-commit, as a fix. The settings arrive as data:
#   REPO_POLICY_PACK_REUSE_COPYRIGHT  the copyright holder, written into the header
#   REPO_POLICY_PACK_REUSE_LICENSE    one SPDX licence identifier
#   REPO_POLICY_PACK_REUSE_STYLES     space-separated suffix=style pairs for files
#                             whose comment style the reuse tool does not
#                             know by name, for example .pkl=cppsingle
#
# Which files: the staged files that are added, copied, modified, or renamed
# (git diff --cached --diff-filter=ACMR), asked of reuse one at a time with
# reuse lint-file. The reuse tool runs with LC_ALL=C and no LANGUAGE, because
# the script reads its English messages. A file that reuse already says is
# covered, by a header or by REUSE.toml, is left as it is. Only the part that
# is missing is written:
# a file with a copyright notice and no licence gets only the licence line.
# The files under LICENSES/ and REUSE.toml itself are never touched.
#
# The year is the year of the commit that added the file, as git records it
# and followed across renames (git log --follow --diff-filter=A). A file git
# has not committed yet is being added by this commit, so it gets the current
# year, which is the year of the commit unless the commit is made across a
# year boundary.
#
# What the script will not do, and says so, failing the step:
#   - a staged file with unstaged changes, whether or not it needs a header:
#     hk stages the files the step processed, so the unstaged changes would
#     be committed with it. The check comes before the test of coverage and
#     reads each path literally (git --literal-pathspecs). Setting
#     stash = "git" on the hook keeps unstaged work out of the step, so that
#     a partly staged file is committed as it is staged
#   - a file whose comment style reuse does not know and the styles setting
#     does not name: nothing is written, and the file belongs in REUSE.toml
#   - a file that takes no comment, such as an image: reuse writes a file of
#     the same name with .license added, which the script leaves unstaged and
#     names, so the person adds it to the commit
#   - a path that git writes in quoted form, such as one holding a newline
#   - a tool that is not installed, or that fails: lint-file must exit 0, or
#     exit 1 with a message that the script recognises, and any other status
#     is reported with its output
# The script never stages anything. hk stages the files the step processed
# (Step.stage in the hk 2.18.0 Config.pkl), not only the files it changed.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu
set -f

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

complain() {
  printf 'reuse-annotate: %s\n' "$1" >&2
}

if ! command -v reuse >/dev/null 2>&1; then
  complain 'the reuse tool is not installed or not on PATH'
  exit 1
fi
ra_holder=${REPO_POLICY_PACK_REUSE_COPYRIGHT:-}
ra_license=${REPO_POLICY_PACK_REUSE_LICENSE:-}
ra_styles=${REPO_POLICY_PACK_REUSE_STYLES:-}
if [ -z "$ra_holder" ] || [ -z "$ra_license" ]; then
  complain 'the copyright holder and the licence are required settings'
  exit 1
fi
ra_root=$(git rev-parse --show-toplevel) || {
  complain 'this is not a git working tree'
  exit 1
}
cd "$ra_root"

# reuse_c <arguments>: run the reuse tool with its messages in English, the
# language the script reads. gettext reads LANGUAGE before the locale, so both
# are set.
reuse_c() {
  env LC_ALL=C LANGUAGE= reuse "$@"
}

# next_word <list>: print the first space-separated word of the list.
next_word() {
  printf '%s\n' "${1%% *}"
}

# rest_words <list>: print the list without its first word and the space
# after it.
rest_words() {
  rw_first=${1%% *}
  rw_rest=${1#"$rw_first"}
  printf '%s\n' "${rw_rest# }"
}

# style_for <path>: print the style that the styles setting names for the
# path's suffix, or nothing. The suffix is matched at the end of the path.
# The setting is split with parameter expansion, not by the shell, so that
# every shell splits it the same way.
style_for() {
  sf_rest=$ra_styles
  while [ -n "$sf_rest" ]; do
    sf_pair=$(next_word "$sf_rest")
    sf_rest=$(rest_words "$sf_rest")
    sf_suffix=${sf_pair%%=*}
    sf_style=${sf_pair#*=}
    case $1 in
      *"$sf_suffix")
        printf '%s' "$sf_style"
        return 0
        ;;
    esac
  done
  return 0
}

# year_for <path>: the year of the commit that added the path, or the
# current year for a path that no commit holds. A path that is staged as a
# rename has no history under its new name, so its old name is asked for.
year_for() {
  yf_path=$1
  yf_old=$(git -c core.quotePath=off diff --cached -M --name-status --diff-filter=R |
    YF_PATH=$yf_path awk -F '\t' '$3 == ENVIRON["YF_PATH"] { print $2; exit }') || yf_old=
  if [ -n "$yf_old" ]; then yf_path=$yf_old; fi
  yf_year=$(git log --follow --diff-filter=A --format=%ad --date=format:%Y -- "$yf_path" 2>/dev/null | tail -n 1) || yf_year=
  if [ -z "$yf_year" ]; then yf_year=$(date +%Y); fi
  printf '%s' "$yf_year"
}

ra_failed=0
ra_changed=0
ra_files=$(git -c core.quotePath=off diff --cached --name-only --diff-filter=ACMR) || {
  complain 'git could not list the staged files'
  exit 1
}
while IFS= read -r ra_file; do
  [ -n "$ra_file" ] || continue
  case $ra_file in
    '"'*)
      complain "the path $ra_file is quoted by git, so it cannot be handled; add it to REUSE.toml"
      ra_failed=1
      continue
      ;;
  esac
  # Every staged file, covered or not: hk stages what the step processed.
  if [ -n "$(git --literal-pathspecs diff --name-only -- "$ra_file")" ]; then
    complain "$ra_file has unstaged changes; stage or stash them, then commit again"
    ra_failed=1
    continue
  fi
  case $ra_file in
    REUSE.toml | LICENSES/* | */LICENSES/*) continue ;;
  esac
  ra_status=0
  ra_report=$(reuse_c lint-file -- "$ra_file" 2>&1) || ra_status=$?
  [ "$ra_status" -ne 0 ] || continue
  ra_need_copyright=no
  ra_need_license=no
  ra_known=no
  case $ra_report in
    *': no copyright notice'*)
      ra_need_copyright=yes
      ra_known=yes
      ;;
  esac
  case $ra_report in
    *': no license identifier'*)
      ra_need_license=yes
      ra_known=yes
      ;;
  esac
  case $ra_report in
    *": missing license '"*) ra_known=yes ;;
  esac
  if [ "$ra_status" -ne 1 ] || [ "$ra_known" = no ]; then
    complain "reuse could not check $ra_file (status $ra_status):"
    printf '%s\n' "$ra_report" >&2
    ra_failed=1
    continue
  fi
  if [ "$ra_need_copyright" = no ] && [ "$ra_need_license" = no ]; then
    # Covered, except for a licence text that is missing, which is for
    # reuse-lint to report.
    continue
  fi
  ra_style=$(style_for "$ra_file")
  ra_year=$(year_for "$ra_file")
  set -- annotate --year "$ra_year"
  if [ "$ra_need_copyright" = yes ]; then set -- "$@" --copyright "$ra_holder"; fi
  if [ "$ra_need_license" = yes ]; then set -- "$@" --license "$ra_license"; fi
  if [ -n "$ra_style" ]; then
    set -- "$@" --style "$ra_style"
  else
    set -- "$@" --skip-unrecognised
  fi
  ra_status=0
  ra_had_license_file=no
  if [ -e "$ra_file.license" ]; then ra_had_license_file=yes; fi
  ra_out=$(reuse_c "$@" -- "$ra_file" 2>&1) || ra_status=$?
  if [ "$ra_status" -ne 0 ]; then
    complain "reuse could not annotate $ra_file:"
    printf '%s\n' "$ra_out" >&2
    ra_failed=1
    continue
  fi
  if [ "$ra_had_license_file" = no ] && [ -e "$ra_file.license" ]; then
    complain "$ra_file takes no comment, so reuse wrote ${ra_file}.license beside it; stage that file with git add, then commit again"
    ra_failed=1
    continue
  fi
  case $ra_out in
    *'Skipped unrecognised'*)
      complain "$ra_file has a comment style that reuse does not know; name its suffix in the styles setting or cover it in REUSE.toml"
      ra_failed=1
      ;;
    *)
      ra_changed=$((ra_changed + 1))
      printf 'reuse-annotate: added a header to %s (%s)\n' "$ra_file" "$ra_year" >&2
      ;;
  esac
done <<EOF_FILES
$ra_files
EOF_FILES

[ "$ra_failed" -eq 0 ] || exit 1
exit 0
