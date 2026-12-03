#!/bin/sh
# Adds one Hooks-Skipped trailer for each skipped step to the commit message
# file named by the first argument. The skipped steps come from
# `hk config get skip_steps`, which prints a flat JSON list of strings such as
# ["a","b"] and merges the Pkl, git config, and environment sources.
# Safe to run more than once: existing Hooks-Skipped trailers are removed
# first, so the result always matches the current list, including an empty
# one. Other trailers, including empty ones such as `Fixes:`, are kept.
#
# An abandoned message is left alone. When the message holds no text once
# git's cleanup is applied, git aborts the commit after commit-msg, so adding
# a trailer would turn the abandoned message into a commit. The cleanup mode
# comes from git_message_cleanup (lib/process-tree.sh, which the step command
# puts in front of this script). Only the strip mode removes comment lines,
# so a message such as `#123 fix the parser` given with -m or -F still gets
# its trailers. The comment character is the one in core.commentChar, as
# `git stripspace --strip-comments` reads it.
#
# A message file with no final newline, which is how git writes MERGE_MSG,
# gets one first, so that the trailer starts its own block.
set -eu

msg_file=${1:?usage: add-skipped-trailer.sh MESSAGE_FILE}
[ -f "$msg_file" ] || { echo "add-skipped-trailer: no such message file" >&2; exit 1; }

scissors=' ------------------------ >8 ------------------------$'

# The text that git keeps after its cleanup, without blank lines.
case $(git_message_cleanup) in
  strip) content=$(sed "/$scissors/,\$d" "$msg_file" | git stripspace --strip-comments) ;;
  scissors) content=$(sed "/$scissors/,\$d" "$msg_file" | git stripspace) ;;
  *) content=$(git stripspace <"$msg_file") ;;
esac
[ -n "$content" ] || exit 0

list=$(hk config get skip_steps)

# Reduce the JSON list to one sorted, unique step id per line. Step ids are
# plain identifiers, so removing brackets, quotes, and blanks is enough.
steps=$(printf '%s\n' "$list" | tr -d '[]" \t' | tr ',' '\n' | sed '/^$/d' | sort -u)

if [ -n "$(tail -c 1 "$msg_file")" ]; then printf '\n' >>"$msg_file"; fi

# Remove the existing Hooks-Skipped trailers and nothing else. git finds the
# trailers in the last paragraph before the comments and the scissors line,
# so the last lines that start with Hooks-Skipped: before the scissors line,
# as many as git found, are the trailers. A body line that starts the same
# way lies above them and is kept.
existing=$(git interpret-trailers --parse "$msg_file" | grep -c '^Hooks-Skipped:' || true)
if [ "$existing" -gt 0 ]; then
  tmp=$(mktemp)
  # The pattern travels in the environment, so awk does not read escapes in it.
  SCISSORS=$scissors awk -v n="$existing" '
    { line[NR] = $0 }
    END {
      last = NR
      for (i = 1; i <= NR; i++) if (line[i] ~ ENVIRON["SCISSORS"]) { last = i - 1; break }
      for (i = last; i >= 1 && n > 0; i--) if (line[i] ~ /^Hooks-Skipped:/) { drop[i] = 1; n-- }
      for (i = 1; i <= NR; i++) if (!(i in drop)) print line[i]
    }' "$msg_file" >"$tmp" || { rm -f "$tmp"; exit 1; }
  # Copy back over the file, so that it keeps its own permissions.
  cat "$tmp" >"$msg_file"
  rm -f "$tmp"
fi

[ -n "$steps" ] || exit 0

printf '%s\n' "$steps" | while IFS= read -r step; do
  git interpret-trailers --in-place --if-exists addIfDifferent \
    --trailer "Hooks-Skipped: $step" "$msg_file"
done
