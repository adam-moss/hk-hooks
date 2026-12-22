#!/bin/sh
# Fails a commit when an AI coding agent is detected, for projects that do
# not accept agent contributions. The message file is named by
# REPO_POLICY_PACK_MESSAGE_FILE and is only read, never changed.
#
# Detection is agent_detect (lib/agents.sh, which the step command puts in
# front of this script, after lib/process-tree.sh): the environment, then
# the process tree, then a Co-Authored-By, Assisted-by, or Generated-by
# trailer that names an agent. The failure message names only the display
# name from the table in lib/agents.sh, never an environment value, command
# line, path, or trailer value.
#
# This is a convenience and not an access control. Detection is best effort:
# an agent that unsets its variables, runs git outside its own process tree,
# or is not in the table passes, and anyone can skip the step. Commits that
# git makes without running commit-msg (for example a rebase pick, or a
# commit with --no-verify) are not checked. A server-side policy remains
# necessary where the rule matters.
#
# Detection can also block a human:
# - Anthropic documents that the Claude Code IDE extensions set CLAUDECODE
#   in their integrated terminals (recorded in docs/reference/hk-behaviour.md). A human
#   who runs `git commit` in such a terminal is detected as Claude Code and
#   blocked. This was not tested in a real IDE.
# - A community listed variable that a human sets in their own shell, for
#   example COPILOT_GITHUB_TOKEN, blocks every commit from that shell.
# - The trailer signal (agent_from_trailers in lib/agents.sh) reads a
#   Co-Authored-By, Assisted-by, or Generated-by trailer whose first word is
#   Claude, or whose name is exactly a single-word table name such as Amp,
#   Pi, Goose, Cursor, or Augment, as that agent. A human co-author with
#   exactly that name is blocked.
# The trailer signal is kept in this step, rather than used only to avoid a
# duplicate in add-agent-trailer, because an agent that unsets its variables
# but still writes its own co-author trailer is otherwise not caught, and a
# project that forbids agent commits should rather see a false positive,
# which the skip below resolves, than accept a commit that names an agent.
#
# Unlike the trailer steps, this step does not leave an abandoned message
# alone: git_message_is_empty treats a message it cannot judge as empty, and
# a commit made with --allow-empty-message would then pass unchecked. An
# abandoned message that git would abort anyway only gets a second error.
set -eu

msg_file=${REPO_POLICY_PACK_MESSAGE_FILE:?block-agent-commits: REPO_POLICY_PACK_MESSAGE_FILE is not set}
[ -f "$msg_file" ] || { echo "block-agent-commits: no such message file" >&2; exit 1; }

if name=$(agent_detect "$msg_file"); then
  printf 'block-agent-commits: this commit looks like the work of an AI coding agent (%s), and this project does not accept agent commits.\n' "$name" >&2
  echo "Detection is best effort. If this is wrong, skip the step for one commit with HK_SKIP_STEPS=block-agent-commits, or remove block-agent-commits from the commit-msg steps in hk.pkl." >&2
  exit 1
fi
