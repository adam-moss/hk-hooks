#!/bin/sh
# Adds a trailer naming a detected AI coding agent, for example
# `Assisted-by: Claude Code`, to the commit message file named by
# REPO_POLICY_PACK_MESSAGE_FILE. The trailer key comes from REPO_POLICY_PACK_TRAILER_KEY
# (AgentTrailerOptions.key in src/Options.pkl, Assisted-by by default). Both
# are data in the step environment and are never evaluated.
#
# Detection is agent_detect (lib/agents.sh, which the step command puts in
# front of this script, after lib/process-tree.sh): the environment, then
# the process tree, then an existing trailer. It is best effort and never
# proof. The value written is the display name from the table in
# lib/agents.sh and nothing else: no environment value, command line, path,
# or model name.
#
# Safe to run more than once. Nothing is added when a Co-Authored-By,
# Assisted-by, or Generated-by trailer (or one under the configured key)
# already names the detected agent. A trailer for a different agent is kept
# and the new one is added, with git's addIfDifferent rule. No trailer is
# ever removed or rewritten.
#
# The key is checked again here, against the same rule as the Pkl
# TrailerKey type: letters, digits, and - only, not starting with -. git
# accepts no other character in a trailer key; with a key such as X.Agent it
# writes a line that is not a trailer, and a new one on every amend. The
# check also keeps a step built outside Pkl from passing a key holding
# whitespace, a colon, or a shell metacharacter. A bad key fails the step
# before the message is read.
#
# An abandoned message is left alone. When git would abort the commit
# because the message is empty, adding the trailer would turn the abandoned
# message into a commit. git_message_is_empty (lib/process-tree.sh) applies
# git's own rules, as for the Hooks-Config trailer, with the same known
# limits: when it cannot be certain of the cleanup mode or the template, it
# treats the message as empty and adds nothing.
#
# A message file with no final newline, which is how git writes MERGE_MSG,
# gets one first, so that the trailer starts its own block.
#
# Requirement: git 2.15 or later, for `git interpret-trailers --parse`, which
# lib/agents.sh uses to read the existing trailers. With an older git the
# existing trailers are not read, so the step can add a trailer next to a
# Co-Authored-By trailer for the same agent. addIfDifferent still prevents a
# duplicate under the same key.
set -eu

msg_file=${REPO_POLICY_PACK_MESSAGE_FILE:?add-agent-trailer: REPO_POLICY_PACK_MESSAGE_FILE is not set}
key=${REPO_POLICY_PACK_TRAILER_KEY-Assisted-by}

case $key in
  '' | -* | *[!A-Za-z0-9-]*)
    echo "add-agent-trailer: the trailer key is not a valid git trailer key (letters, digits, and - only, not starting with -). Set AgentTrailerOptions.key in hk.pkl." >&2
    exit 1
    ;;
esac

[ -f "$msg_file" ] || { echo "add-agent-trailer: no such message file" >&2; exit 1; }

if git_message_is_empty "$msg_file"; then exit 0; fi

if ! name=$(agent_detect "$msg_file" "$key"); then exit 0; fi

# An existing trailer that already names this agent prevents a second one.
if agent_trailer_names "$msg_file" "$key" | grep -q -x -F -- "$name"; then exit 0; fi

if [ -n "$(tail -c 1 "$msg_file")" ]; then printf '\n' >>"$msg_file"; fi

git_trailers --in-place --if-exists addIfDifferent \
  --trailer "$key: $name" "$msg_file"
