#!/bin/sh
# Blocks a push that updates, force-updates, or deletes a protected branch.
# A push that creates it, which is the first push of the branch to a remote
# that does not have it, is allowed. Meant for pre-push. The ref lines that git writes to a pre-push
# hook reach the script as data in REPO_POLICY_PACK_REFS (hk renders its hook_stdin
# template value into it), one line for each ref that the push changes:
#   <local ref> <local object name> <remote ref> <remote object name>
# An up-to-date push gives no line, and the script passes. Evidence for these
# shapes is in docs/reference/hk-behaviour.md (Pre-push input).
#
# Settings arrive as data in the environment, never as code:
#   REPO_POLICY_PACK_PROTECTED     protected branch patterns, separated by spaces
#   REPO_POLICY_PACK_ALLOW_FORCE   the word true allows any update of a protected
#                          branch, including a force update. Any other value,
#                          or none, does not.
#   REPO_POLICY_PACK_ALLOW_DELETE  the word true allows the deletion of a protected
#                          branch. Any other value, or none, does not.
# Pkl has already validated the patterns. The list is split by hand, and
# globbing is switched off, so a pattern cannot expand against the files of
# the working directory.
#
# What counts as protected. Only a branch is protected, which is a remote ref
# that starts with refs/heads/. A tag with the name of a protected branch is
# not. The match uses the remote ref, the third field, because the local ref
# can be HEAD or a branch of another name. A pattern is matched against the
# whole branch name, without the refs/heads/ prefix, with the `case` glob
# rules: * matches any run of characters, INCLUDING a slash, so release/*
# matches release/1.0 and release/1.0/hotfix, but not release. The pattern is
# held in a variable and used as the pattern of a `case`, so it is data: a
# value such as $(touch x) is only text to compare.
#
# What is blocked on a protected branch:
#   deletion       (the new object name is all zeros, 40 or 64 characters)
#                  unless allowDelete is true
#   update         (every push that moves an existing branch, force or not)
#                  unless allowForcePush is true. A direct push is the thing
#                  that a protected branch refuses, so allowForcePush is the
#                  one switch that lifts it: allowing a force update while
#                  refusing a plain fast-forward would protect nothing.
# What is allowed without a switch:
#   creation       (the old object name is all zeros and the new one is not).
#                  A branch that the remote does not have yet has nothing to
#                  protect, and refusing it would stop the first push of a new
#                  repository.
# The message says which kind it was. A force update is a non-fast-forward:
# the old tip exists in this repository and is not an ancestor of the new tip
# (git merge-base --is-ancestor). When the old tip is not in this repository,
# which happens when someone else moved the remote branch since the last
# fetch, a force update cannot be ruled out. The step then fails safely: it
# blocks (unless allowForcePush is true) and says that the old tip is not in
# this repository.
#
# The verdict is accumulated in a variable that the loop sets. The loop reads
# a here-document, not a pipe, so it runs in the current shell. A pipe into
# `while` would run the loop in a subshell in some shells, and the variable
# would be lost. zsh, sh, and bash all keep it here (see the ShellSpec
# example for a block on the second of several refs).
#
# Limits that are not proven: pushes over SSH or HTTPS were not probed, only
# a local bare repository. A branch name is read from the ref lines as text,
# split on single spaces, which is safe because git refuses a space in a ref
# name.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu
set -f

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

# zsh does not read the result of an unquoted expansion as a glob pattern
# unless GLOB_SUBST is set, which sh and bash always do. hk runs the step with
# sh, so this only keeps the script correct when it is run with zsh.
if [ -n "${ZSH_VERSION:-}" ]; then setopt GLOB_SUBST; fi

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

# is_protected <branch>: succeed when a pattern of REPO_POLICY_PACK_PROTECTED matches
# the whole branch name.
is_protected() {
  ip_rest=$REPO_POLICY_PACK_PROTECTED
  while [ -n "$ip_rest" ]; do
    ip_pattern=${ip_rest%% *}
    ip_rest=${ip_rest#"$ip_pattern"}
    ip_rest=${ip_rest# }
    [ -n "$ip_pattern" ] || continue
    # The unquoted variable is the glob pattern of the case, and is not code.
    # shellcheck disable=SC2254
    case $1 in
      $ip_pattern) return 0 ;;
    esac
  done
  return 1
}

# update_kind <old> <new>: print ff when the old tip is an ancestor of the new
# tip, force when it is not, and unknown when either object is not a commit in
# this repository or is not an object name.
update_kind() {
  if ! is_hex "$1" || ! is_hex "$2"; then
    echo unknown
    return 0
  fi
  if ! git cat-file -e "$1^{commit}" 2>/dev/null || ! git cat-file -e "$2^{commit}" 2>/dev/null; then
    echo unknown
    return 0
  fi
  if git merge-base --is-ancestor "$1" "$2" 2>/dev/null; then
    echo ff
  else
    echo force
  fi
}

# refuse <text>: print one refusal line.
refuse() {
  printf 'block-protected-branch-push: %s\n' "$1" >&2
}

if [ -z "${REPO_POLICY_PACK_PROTECTED:-}" ]; then
  refuse 'REPO_POLICY_PACK_PROTECTED is empty, so the step cannot tell which branches are protected'
  exit 1
fi

pb_allow_force=no
[ "${REPO_POLICY_PACK_ALLOW_FORCE:-}" = true ] && pb_allow_force=yes
pb_allow_delete=no
[ "${REPO_POLICY_PACK_ALLOW_DELETE:-}" = true ] && pb_allow_delete=yes

pb_blocked=0
while IFS=' ' read -r _ pb_new pb_ref pb_old _; do
  [ -n "$pb_ref" ] || continue
  case $pb_ref in
    refs/heads/*) pb_branch=${pb_ref#refs/heads/} ;;
    *) continue ;;
  esac
  is_protected "$pb_branch" || continue
  if is_zero_oid "$pb_new"; then
    if [ "$pb_allow_delete" = yes ]; then continue; fi
    refuse "$pb_ref is protected and may not be deleted"
    pb_blocked=1
    continue
  fi
  # A creation: the remote has no such branch, so there is nothing to protect.
  if is_zero_oid "$pb_old"; then continue; fi
  if [ "$pb_allow_force" = yes ]; then continue; fi
  case $(update_kind "$pb_old" "$pb_new") in
    ff) refuse "$pb_ref is protected and may not be updated by a direct push" ;;
    force) refuse "$pb_ref is protected and may not be force-updated (the old tip $pb_old is not an ancestor of the new tip $pb_new)" ;;
    *) refuse "$pb_ref is protected and may not be updated (the old tip $pb_old is not in this repository, so a force update cannot be ruled out; fetch and try again)" ;;
  esac
  pb_blocked=1
done <<EOF_REFS
${REPO_POLICY_PACK_REFS:-}
EOF_REFS

if [ "$pb_blocked" -ne 0 ]; then
  echo >&2
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable' >&2
  exit 1
fi
exit 0
