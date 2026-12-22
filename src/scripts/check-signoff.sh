#!/bin/sh
# Fails a commit message that has no Signed-off-by trailer. The message file
# is named by REPO_POLICY_PACK_MESSAGE_FILE and is only read, never changed.
#
# REPO_POLICY_PACK_MATCH_AUTHOR is true or false. When it is true, a sign-off must
# also name the commit author, as `Name <email>` exactly as git reports the
# author identity (`git var GIT_AUTHOR_IDENT`, which honours GIT_AUTHOR_NAME,
# GIT_AUTHOR_EMAIL, user.name, and user.email). git exports GIT_AUTHOR_NAME,
# GIT_AUTHOR_EMAIL, and GIT_AUTHOR_DATE to the commit-msg hook, so
# `git commit --author=...` and an amend that keeps an earlier author are both
# honoured. The identity and the trailer values are compared as data and are
# never evaluated. Limit: git's own `git commit --signoff` signs as the
# committer, so when author and committer differ, `git commit -s` alone does
# not satisfy matchAuthor: the sign-off must be added by hand.
#
# Requirement: git 2.15 or later, for `git interpret-trailers --parse`. The
# script tests that first and fails closed with a message when git is older.
# The release notes of git 2.15.0 introduce the option. A git before 2.19 has
# no --no-divider, which git_trailers (lib/process-tree.sh) uses so that a ---
# line in the body does not end the message, and reads a body with such a line
# as it did before.
#
# Known limits inherited from git_message_is_empty, which decides that git
# would abort the commit and so lets the step exit 0: a commit made with
# `--allow-empty-message` and an empty message, and a message of a commit whose
# cleanup option or template the helper cannot read (an unknown or ambiguous
# option, or a relative -t path with GIT_PREFIX unset), are treated as empty,
# so they are not checked. These paths fail open.
#
# The trailers come from `git interpret-trailers --parse`, so only the
# trailer block at the end of the message counts. A folded trailer is
# unfolded by git, the key is matched in any letter case, and trailing
# whitespace is ignored. A Signed-off-by: line in the body or in a quote does
# not count. A message with no final newline, which is how git writes
# MERGE_MSG, is read as if it had one.
#
# An abandoned message is left alone. When git would abort the commit because
# the message is empty, failing here would only add a second error to
# git's own. git_message_is_empty (lib/process-tree.sh, which the step command
# puts in front of this script) applies git's own rules, including that a
# message holding nothing but Signed-off-by: lines is empty.
set -eu

msg_file=${REPO_POLICY_PACK_MESSAGE_FILE:?check-signoff: REPO_POLICY_PACK_MESSAGE_FILE is not set}
match_author=${REPO_POLICY_PACK_MATCH_AUTHOR:-false}
case $match_author in
  true | false) ;;
  *)
    echo "check-signoff: REPO_POLICY_PACK_MATCH_AUTHOR must be true or false" >&2
    exit 1
    ;;
esac
# Capability probe: fail closed on a git without `interpret-trailers --parse`.
if ! git interpret-trailers --parse </dev/null >/dev/null 2>&1; then
  echo "check-signoff: this step needs git 2.15 or later (git interpret-trailers --parse). Update git, or skip this step with HK_SKIP_STEPS=check-signoff." >&2
  exit 1
fi
[ -f "$msg_file" ] || { echo "check-signoff: no such message file" >&2; exit 1; }

if git_message_is_empty "$msg_file"; then exit 0; fi

author=
if [ "$match_author" = true ]; then
  author=$(git var GIT_AUTHOR_IDENT) || {
    echo "check-signoff: git could not report the author identity" >&2
    exit 1
  }
  # Drop the timestamp and the time zone, which end the identity line.
  author=${author% *}
  author=${author% *}
fi

# The file is read through a pipe, so a missing final newline is added to the
# copy that git reads and not to the file.
trailers=$({
  cat "$msg_file"
  if [ -n "$(tail -c 1 "$msg_file")" ]; then printf '\n'; fi
} | git_trailers --parse)

found=no
while IFS= read -r line; do
  key=${line%%:*}
  [ "$key" != "$line" ] || continue
  key=${key%"${key##*[![:space:]]}"}
  case $key in
    [Ss][Ii][Gg][Nn][Ee][Dd]-[Oo][Ff][Ff]-[Bb][Yy]) ;;
    *) continue ;;
  esac
  value=${line#*:}
  value=${value#"${value%%[![:space:]]*}"}
  value=${value%"${value##*[![:space:]]}"}
  if [ "$match_author" = false ] || [ "$value" = "$author" ]; then
    found=yes
    break
  fi
done <<EOF_TRAILERS
$trailers
EOF_TRAILERS

if [ "$found" = yes ]; then exit 0; fi

if [ "$match_author" = true ]; then
  printf 'check-signoff: no Signed-off-by trailer names the commit author (%s). Add a Signed-off-by trailer with exactly that name and email. git commit --signoff signs as the committer, so it satisfies this check only when the committer is the author. Or skip this step with HK_SKIP_STEPS=check-signoff.\n' "$author" >&2
else
  echo "check-signoff: the commit message has no Signed-off-by trailer. Add one with git commit --signoff (-s), or skip this step with HK_SKIP_STEPS=check-signoff." >&2
fi
exit 1
