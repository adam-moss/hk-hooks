#!/bin/sh
# Adds one Hooks-Skipped trailer for each skipped step to the commit message
# file named by the first argument. The skipped steps come from
# `hk config get skip_steps`, which prints a flat JSON list of strings such as
# ["a","b"] and merges the Pkl, git config, and environment sources.
# Safe to run more than once: existing Hooks-Skipped trailers are removed
# first, so the result always matches the current list, including an empty
# one.
set -eu

msg_file=${1:?usage: add-skipped-trailer.sh MESSAGE_FILE}
[ -f "$msg_file" ] || { echo "add-skipped-trailer: no such message file" >&2; exit 1; }

list=$(hk config get skip_steps)

# Reduce the JSON list to one sorted, unique step id per line. Step ids are
# plain identifiers, so removing brackets, quotes, and blanks is enough.
steps=$(printf '%s\n' "$list" | tr -d '[]" \t' | tr ',' '\n' | sed '/^$/d' | sort -u)

# `replace` with an empty value removes one existing trailer of the token, and
# --trim-empty drops the empty trailer it leaves, so repeat once per existing
# trailer.
existing=$(git interpret-trailers --parse "$msg_file" | grep -c '^Hooks-Skipped:' || true)
while [ "$existing" -gt 0 ]; do
  git interpret-trailers --in-place --trim-empty --if-exists replace \
    --trailer 'Hooks-Skipped:' "$msg_file"
  existing=$((existing - 1))
done

[ -n "$steps" ] || exit 0

printf '%s\n' "$steps" | while IFS= read -r step; do
  git interpret-trailers --in-place --if-exists addIfDifferent \
    --trailer "Hooks-Skipped: $step" "$msg_file"
done
