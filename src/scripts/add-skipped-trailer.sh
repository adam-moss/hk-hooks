#!/bin/sh
# Adds one Hooks-Skipped trailer for each skipped step to the commit message
# file named by the first argument. The skipped steps come from
# `hk config get skip_steps`, which prints a flat JSON list of strings such as
# ["a","b"] and merges the Pkl, git config, and environment sources.
# Safe to run more than once: a step that already has a trailer is not added
# again. An empty list adds nothing.
set -eu

msg_file=${1:?usage: add-skipped-trailer.sh MESSAGE_FILE}

list=$(hk config get skip_steps)

# Reduce the JSON list to one sorted, unique step id per line. Step ids are
# plain identifiers, so removing brackets, quotes, and blanks is enough.
steps=$(printf '%s\n' "$list" | tr -d '[]" \t' | tr ',' '\n' | sed '/^$/d' | sort -u)

[ -n "$steps" ] || exit 0

printf '%s\n' "$steps" | while IFS= read -r step; do
  git interpret-trailers --in-place --if-exists addIfDifferent \
    --trailer "Hooks-Skipped: $step" "$msg_file"
done
