# shellcheck shell=sh
# Detects an AI coding agent and prints its display name.
#
# src/Trailers.pkl concatenates this file after lib/process-tree.sh (whose
# pt_parent and pt_have_proc it uses) and before the add-agent-trailer and
# block-agent-commits scripts. It defines functions only, changes no shell
# option, and works under sh, bash, and zsh.
#
# Detection is best effort and never proof. Every signal can be spoofed, and
# an agent that leaves no trace on the machine is not found. Signals are
# tried in this order, and the first match wins:
#
# 1. The environment (agent_from_env). The table is the "Agent table" in
#    docs/reference/hk-behaviour.md. Only CLAUDECODE=1 is vendor documented (Anthropic).
#    Known false positive of that signal: the same vendor page, as recorded
#    in docs/reference/hk-behaviour.md, says that the Claude Code IDE extensions also
#    set CLAUDECODE in their integrated terminals. A human who runs
#    `git commit` in such a terminal is then detected as Claude Code. This
#    was not tested in a real IDE, and the script cannot tell the two cases
#    apart.
#    Every other variable is community listed: third-party detection
#    libraries name it, and no vendor page read confirms it. A community
#    listed variable counts when it is set and not empty, whatever its value,
#    except CURSOR_EXTENSION_HOST_ROLE, which counts only with the value
#    agent-exec, as the one source that lists it uses it. The values `0` and
#    `false` are not read as an opt out. Deliberately not used: AGENT and
#    AI_AGENT (the sources disagree on their precedence and opt-out values,
#    and they name no table entry); REPL_ID (a source calls it a weak signal
#    present in every Replit workspace, including those of humans); and the
#    Devin marker, which is a file and not a variable. Unproven assumption:
#    that a community listed variable is absent from a human's own shell. A
#    COPILOT_GITHUB_TOKEN exported in a shell profile, for example, marks
#    every commit from that shell as GitHub Copilot.
# 2. The process tree (agent_from_process_tree). Every ancestor of the step
#    shell is compared, by the base name of its executable and never by
#    substring, with the only two names that a vendor page gives: claude
#    (Claude Code) and opencode (OpenCode). Unproven limit: an agent started
#    through an interpreter (for example `node .../cli.js`) shows the
#    interpreter as its executable and is not found this way. Under the ps
#    fallback (no /proc), `ps -o comm=` is used, which some systems truncate.
# 3. An existing trailer (agent_from_trailers), when a message file is given.
#    A Co-Authored-By, Assisted-by, or Generated-by trailer (or one under the
#    configured key), in the trailer block that git itself parses, whose
#    value names a table agent. The key is matched in any letter case. The
#    value matches when, with any `<email>` part removed and in any letter
#    case, it equals a display name, or, for Claude Code only, when its first
#    word is Claude (as in `Claude Opus 5.5 <noreply@anthropic.com>`). Limit:
#    a human co-author whose first name is Claude is read as Claude Code, and
#    one whose whole name is a single-word table name (Amp, Pi, Goose,
#    Cursor, Augment, Cline, Codex, Antigravity, OpenCode) as that agent.
#
# Privacy and safety. Only a display name hard-coded in this file is ever
# printed. An environment value is never printed, executed, stored, or used
# as a path. A presence test uses ${VAR:+x}, which expands to x and never to
# the value, so the value of a credential-like variable
# (COPILOT_GITHUB_TOKEN) is never expanded. Only CLAUDECODE and
# CURSOR_EXTENSION_HOST_ROLE are compared with a fixed value. A command line
# or path from the process tree is compared and never printed. A trailer
# value is compared and never printed.

# agent_from_env: print the display name of the first table entry whose
# variable is set, or return 1. The variables are fixed names, so no value is
# ever interpolated into code.
agent_from_env() {
  # Vendor documented: Claude Code sets CLAUDECODE to 1.
  if [ "${CLAUDECODE:-}" = 1 ]; then
    printf '%s\n' 'Claude Code'
    return 0
  fi
  # Community listed, in the order of the table.
  if [ -n "${CLAUDE_CODE:+x}${CLAUDE_CODE_IS_COWORK:+x}" ]; then
    printf '%s\n' 'Claude Code'
  elif [ -n "${CODEX_SANDBOX:+x}${CODEX_CI:+x}${CODEX_THREAD_ID:+x}" ]; then
    printf '%s\n' 'Codex'
  elif [ -n "${CURSOR_AGENT:+x}${CURSOR_TRACE_ID:+x}" ] ||
    [ "${CURSOR_EXTENSION_HOST_ROLE:-}" = agent-exec ]; then
    printf '%s\n' 'Cursor'
  elif [ -n "${GEMINI_CLI:+x}" ]; then
    printf '%s\n' 'Gemini CLI'
  elif [ -n "${OPENCODE:+x}${OPENCODE_CLIENT:+x}" ]; then
    printf '%s\n' 'OpenCode'
  elif [ -n "${ANTIGRAVITY_AGENT:+x}" ]; then
    printf '%s\n' 'Antigravity'
  elif [ -n "${AUGMENT_AGENT:+x}" ]; then
    printf '%s\n' 'Augment'
  elif [ -n "${AMP_CURRENT_THREAD_ID:+x}" ]; then
    printf '%s\n' 'Amp'
  elif [ -n "${CLINE_ACTIVE:+x}" ]; then
    printf '%s\n' 'Cline'
  elif [ -n "${GOOSE_TERMINAL:+x}" ]; then
    printf '%s\n' 'Goose'
  elif [ -n "${COPILOT_MODEL:+x}${COPILOT_ALLOW_ALL:+x}${COPILOT_GITHUB_TOKEN:+x}${COPILOT_CLI:+x}" ]; then
    printf '%s\n' 'GitHub Copilot'
  elif [ -n "${PI_CODING_AGENT:+x}" ]; then
    printf '%s\n' 'Pi'
  elif [ -n "${QWEN_CODE:+x}" ]; then
    printf '%s\n' 'Qwen Code'
  else
    return 1
  fi
}

# agent_exe <pid>: print the base name of the executable of the process.
agent_exe() {
  if pt_have_proc "$1"; then
    ae_exe=$(tr '\0' '\n' <"/proc/$1/cmdline" | sed -n 1p)
  else
    ae_exe=$(ps -o comm= -p "$1" 2>/dev/null | sed -n 1p)
  fi
  printf '%s\n' "${ae_exe##*/}"
}

# agent_from_process_tree [pid]: walk up from the parent of the pid (by
# default this shell) and print the display name of the nearest ancestor
# whose executable is a known agent, or return 1. At most 64 levels.
agent_from_process_tree() {
  apt_pid=${1:-$$}
  apt_depth=0
  while [ "$apt_depth" -lt 64 ]; do
    apt_pid=$(pt_parent "$apt_pid")
    case $apt_pid in
      '' | *[!0-9]* | 0 | 1) return 1 ;;
    esac
    case $(agent_exe "$apt_pid") in
      claude)
        printf '%s\n' 'Claude Code'
        return 0
        ;;
      opencode)
        printf '%s\n' 'OpenCode'
        return 0
        ;;
    esac
    apt_depth=$((apt_depth + 1))
  done
  return 1
}

# agent_name_of <trailer value>: print the display name that the value names,
# or return 1.
agent_name_of() {
  # The < is quoted, because zsh reads an unquoted <...> as a number range.
  ano_value=${1%%"<"*}
  ano_value=$(printf '%s\n' "$ano_value" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  case $ano_value in
    'claude' | 'claude '*) printf '%s\n' 'Claude Code' ;;
    'codex') printf '%s\n' 'Codex' ;;
    'cursor') printf '%s\n' 'Cursor' ;;
    'gemini cli') printf '%s\n' 'Gemini CLI' ;;
    'opencode') printf '%s\n' 'OpenCode' ;;
    'antigravity') printf '%s\n' 'Antigravity' ;;
    'augment') printf '%s\n' 'Augment' ;;
    'amp') printf '%s\n' 'Amp' ;;
    'cline') printf '%s\n' 'Cline' ;;
    'goose') printf '%s\n' 'Goose' ;;
    'github copilot') printf '%s\n' 'GitHub Copilot' ;;
    'pi') printf '%s\n' 'Pi' ;;
    'qwen code') printf '%s\n' 'Qwen Code' ;;
    *) return 1 ;;
  esac
}

# agent_trailer_names <message file> [key]: print the display name named by
# each agent trailer in the trailer block, one per line, in order. The keys
# are Co-Authored-By, Assisted-by, Generated-by, and the given key.
agent_trailer_names() {
  [ -f "$1" ] || return 0
  atn_key=$(printf '%s\n' "${2:-}" | tr '[:upper:]' '[:lower:]')
  atn_parsed=$(git_trailers --parse "$1" 2>/dev/null) || return 0
  while IFS= read -r atn_line; do
    case $atn_line in
      *:*) ;;
      *) continue ;;
    esac
    atn_this=$(printf '%s\n' "${atn_line%%:*}" | tr '[:upper:]' '[:lower:]')
    case $atn_this in
      co-authored-by | assisted-by | generated-by) ;;
      *) [ -n "$atn_key" ] && [ "$atn_this" = "$atn_key" ] || continue ;;
    esac
    agent_name_of "${atn_line#*:}" || true
  done <<EOF_ATN
$atn_parsed
EOF_ATN
}

# agent_from_trailers <message file> [key]: print the display name named by
# the first agent trailer in the trailer block, or return 1.
agent_from_trailers() {
  aft_name=$(agent_trailer_names "$1" "${2:-}" | sed -n 1p)
  [ -n "$aft_name" ] || return 1
  printf '%s\n' "$aft_name"
}

# agent_detect [message file] [key]: print the display name of the detected
# agent and return 0, or print nothing and return 1. The environment comes
# first, then the process tree, then, when a message file is given, its
# existing trailers.
agent_detect() {
  if agent_from_env; then return 0; fi
  if agent_from_process_tree; then return 0; fi
  if [ -n "${1:-}" ] && agent_from_trailers "$1" "${2:-}"; then return 0; fi
  return 1
}
