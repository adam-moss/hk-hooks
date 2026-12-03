#!/bin/sh
# Adds a Hooks-Config trailer holding the SHA-256 digest of hk.pkl at the
# repository root to the commit message file named by the first argument.
# Safe to run more than once: an existing Hooks-Config trailer is replaced.
#
# An abandoned message is left alone. When the message holds no text once
# git's cleanup is applied, git aborts the commit after commit-msg, so adding
# a trailer would turn the abandoned message into a commit. The cleanup mode
# comes from git_message_cleanup (lib/process-tree.sh, which the step command
# puts in front of this script). Only the strip mode removes comment lines,
# so a message such as `#123 fix the parser` given with -m or -F still gets
# the trailer. The comment character is the one in core.commentChar, as
# `git stripspace --strip-comments` reads it.
#
# A message file with no final newline, which is how git writes MERGE_MSG,
# gets one first, so that the trailer starts its own block.
#
# Only hk.pkl at the repository root is hashed. A configuration that hk finds
# through HK_FILE or in a parent directory is not supported: the script then
# fails with a message.
set -eu

msg_file=${1:?usage: add-config-trailer.sh MESSAGE_FILE}
[ -f "$msg_file" ] || { echo "add-config-trailer: no such message file" >&2; exit 1; }

scissors=' ------------------------ >8 ------------------------$'

# The text that git keeps after its cleanup, without blank lines.
case $(git_message_cleanup) in
  strip) content=$(sed "/$scissors/,\$d" "$msg_file" | git stripspace --strip-comments) ;;
  scissors) content=$(sed "/$scissors/,\$d" "$msg_file" | git stripspace) ;;
  *) content=$(git stripspace <"$msg_file") ;;
esac
[ -n "$content" ] || exit 0

root=$(git rev-parse --show-toplevel)
if [ ! -f "$root/hk.pkl" ]; then
  echo "add-config-trailer: no hk.pkl at the repository root ($root). HK_FILE and an hk.pkl in a parent directory are not supported. Skip this step with HK_SKIP_STEPS=add-config-trailer." >&2
  exit 1
fi

# Read from standard input, so the output holds no file name and no escaping.
if command -v sha256sum >/dev/null 2>&1; then
  digest=$(sha256sum <"$root/hk.pkl")
else
  digest=$(shasum -a 256 <"$root/hk.pkl")
fi
# Keep only the hex digest, dropping the "-" that names standard input.
digest=${digest%% *}

if [ -n "$(tail -c 1 "$msg_file")" ]; then printf '\n' >>"$msg_file"; fi

git interpret-trailers --in-place --if-exists replace \
  --trailer "Hooks-Config: $digest" "$msg_file"
