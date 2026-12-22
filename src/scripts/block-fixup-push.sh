#!/bin/sh
# Blocks a push that carries a commit whose subject starts with fixup!,
# squash!, amend!, or a work-in-progress marker. Meant for pre-push. The ref
# lines that git writes to a pre-push hook reach the script as data in
# REPO_POLICY_PACK_REFS (hk renders its hook_stdin template value into it), one line for each ref
# that the push changes:
#   <local ref> <local object name> <remote ref> <remote object name>
# An up-to-date push gives no line, and the script passes. Evidence for these
# shapes is in docs/reference/hk-behaviour.md (Pre-push input). The step has no
# settings.
#
# Which subjects are blocked, as the case patterns of is_unwanted_subject.
# The match is on the start of the subject, and is case sensitive for the
# autosquash prefixes, as git is:
#   fixup!  squash!  amend!      for example "fixup! Add parser"
#   WIP  WIP:  WIP <text>        in any letter case
#   [WIP]  (WIP)                 in any letter case
# A subject such as "wipe the cache" or "Explain the fixup! prefix" passes.
# The subject is the first paragraph of the message with its lines joined,
# which is what git log --format=%s prints, so a line of the body or a second
# paragraph never counts, and a blank first line is skipped as git skips it.
#
# Which commits are inspected, for each changed ref, never the deleted ones:
#   an update           the commits in <old>..<new>
#   a new branch        the commits of the new tip that no remote-tracking ref
#                       holds (git log <new> --not --remotes). With no
#                       remote-tracking ref, which is the first push to an
#                       empty remote, that is the whole history.
#   an old tip that is not in this repository (the remote moved since the
#   last fetch) is handled as a new branch, so that more commits are
#   inspected, never fewer.
# The remote-tracking refs can be older than the remote, so a commit that the
# remote already holds but that no local remote-tracking ref lists is inspected
# too. That can block a push for an old commit. It never lets a new one pass.
# A tag that points at a tree or a blob holds no commit and passes. A new tip
# that is not in this repository at all fails safely: the step blocks and says
# so.
#
# The verdict is accumulated in a variable that the loops set. Both loops
# read a here-document, not a pipe, so they run in the current shell. A pipe
# into `while` would run in a subshell in some shells and lose the variable.
#
# Limits that are not proven: pushes over SSH or HTTPS were not probed, only a
# local bare repository. Subjects are read line by line from git log, one
# commit for each line, which is safe because %s never holds a newline.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu
set -f

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

# is_zero_oid <name>: succeed when the name is all zeros, 40 characters for
# SHA-1 or 64 for SHA-256.
is_zero_oid() {
  case $1 in
    0000000000000000000000000000000000000000) return 0 ;;
    0000000000000000000000000000000000000000000000000000000000000000) return 0 ;;
  esac
  return 1
}

# is_hex <name>: succeed when the name is a non-empty run of lowercase hex
# digits, so that it can never be read as an option.
is_hex() {
  case $1 in
    '' | *[!0-9a-f]*) return 1 ;;
  esac
  return 0
}

# is_unwanted_subject <subject>: succeed when the subject starts with an
# autosquash prefix or a work-in-progress marker. The subject is only
# compared, never evaluated.
is_unwanted_subject() {
  case $1 in
    'fixup!'* | 'squash!'* | 'amend!'*) return 0 ;;
    [Ww][Ii][Pp] | [Ww][Ii][Pp]':'* | [Ww][Ii][Pp]' '*) return 0 ;;
    '['[Ww][Ii][Pp]']'* | '('[Ww][Ii][Pp]')'*) return 0 ;;
  esac
  return 1
}

# complain <text>: print one line.
complain() {
  printf 'block-fixup-push: %s\n' "$1" >&2
}

fp_blocked=0
while IFS=' ' read -r _ fp_new fp_ref fp_old _; do
  [ -n "$fp_new" ] || continue
  if is_zero_oid "$fp_new"; then continue; fi
  if ! is_hex "$fp_new" || ! git cat-file -e "$fp_new" 2>/dev/null; then
    complain "the new tip $fp_new of $fp_ref is not in this repository, so its commits cannot be checked"
    fp_blocked=1
    continue
  fi
  # A tag of a tree or a blob has no commit to inspect.
  git cat-file -e "$fp_new^{commit}" 2>/dev/null || continue
  # Only a hex name reaches git, so it cannot be read as an option.
  if is_hex "$fp_old" && ! is_zero_oid "$fp_old" && git cat-file -e "$fp_old^{commit}" 2>/dev/null; then
    fp_log_status=0
    fp_log=$(git log --format='%h %s' "$fp_new" --not "$fp_old" 2>/dev/null) || fp_log_status=$?
  else
    fp_log_status=0
    fp_log=$(git log --format='%h %s' "$fp_new" --not --remotes 2>/dev/null) || fp_log_status=$?
  fi
  if [ "$fp_log_status" -ne 0 ]; then
    complain "the commits of $fp_ref could not be read, so they cannot be checked"
    fp_blocked=1
    continue
  fi
  fp_named=no
  while IFS= read -r fp_line; do
    [ -n "$fp_line" ] || continue
    fp_subject=${fp_line#* }
    if is_unwanted_subject "$fp_subject"; then
      if [ "$fp_named" = no ]; then
        complain "$fp_ref carries commits that must be squashed, reworded, or finished before a push:"
        fp_named=yes
      fi
      printf '  %s\n' "$fp_line" >&2
      fp_blocked=1
    fi
  done <<EOF_LOG
$fp_log
EOF_LOG
done <<EOF_REFS
${REPO_POLICY_PACK_REFS:-}
EOF_REFS

if [ "$fp_blocked" -ne 0 ]; then
  echo >&2
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable' >&2
  exit 1
fi
exit 0
