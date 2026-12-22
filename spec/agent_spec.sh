# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329,SC2046,SC2163,SC2286,SC2288
# SC2016: ShellSpec hooks and the generated hook scripts need literal single-quoted code.
# SC2034: the variables are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.
# SC2046: the list of agent variables is split on purpose, also under zsh.
# SC2163: `export "$1"` exports the NAME=value assignment that $1 holds.
# SC2286, SC2288: one-column Parameters rows look like commands to shellcheck.

# Specs for agent detection (src/scripts/lib/agents.sh), add-agent-trailer,
# and block-agent-commits. The steps run as the generated step commands of
# Trailers.addAgentTrailer and Trailers.blockAgentCommits, exactly as hk runs
# them: `sh -o errexit -c <check>` in the repository root, with the message
# file and the trailer key supplied only through the step environment.
#
# These specs may run inside an agent (for example Claude Code, which sets
# CLAUDECODE=1 and is an ancestor process of the spec). Every example first
# removes every agent variable from its environment. Examples that must see
# no agent use a copy of the step command whose process-tree walk is stubbed
# out, because a real agent ancestor would otherwise be found. The
# process-tree examples use fake ancestors (a copy of the system shell named
# claude or opencode) that sit nearer than any real agent.

AG_PT="$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/process-tree.sh"
AG_LIB="$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/agents.sh"

# Every variable of the agent table, and the generic and weak variables that
# are deliberately not used, so that each example starts with none of them.
AG_VARS='CLAUDECODE CLAUDE_CODE CLAUDE_CODE_IS_COWORK CODEX_SANDBOX CODEX_CI
CODEX_THREAD_ID CURSOR_AGENT CURSOR_TRACE_ID CURSOR_EXTENSION_HOST_ROLE
GEMINI_CLI OPENCODE OPENCODE_CLIENT ANTIGRAVITY_AGENT AUGMENT_AGENT
AMP_CURRENT_THREAD_ID CLINE_ACTIVE GOOSE_TERMINAL COPILOT_MODEL
COPILOT_ALLOW_ALL COPILOT_GITHUB_TOKEN COPILOT_CLI PI_CODING_AGENT QWEN_CODE
REPL_ID AGENT AI_AGENT'

clear_agents() {
  for ca_var in $(printf '%s\n' "$AG_VARS"); do unset "$ca_var"; done
}

# hostile: a value that must never reach any output: a command substitution,
# a newline, and 10000 more characters.
hostile() {
  printf '$(touch x)`touch y`\nCLAUDECODE=1\n%s' "$(printf '%10000s' '' | tr ' ' a)"
}

# ---- generated step commands ------------------------------------------------

# build_checks: write the generated step commands, and a copy of each with
# the process-tree walk stubbed out, inserted after the libraries and before
# the step script (which starts its code with `set -eu`).
build_checks() {
  AG_DIR=$(mktemp -d)
  bc_ca="${REPO_POLICY_PACK_PKL_CA:-}"
  if [ -z "$bc_ca" ] && [ -f /root/.ccr/ca-bundle.crt ]; then bc_ca=/root/.ccr/ca-bundle.crt; fi
  for bc_pair in 'add:addAgentTrailer(new Options.AgentTrailerOptions {}).check' 'block:blockAgentCommits.check'; do
    bc_name=${bc_pair%%:*}
    bc_expr=${bc_pair#*:}
    if [ -n "$bc_ca" ]; then
      pkl eval --ca-certificates "$bc_ca" -f plain -x "$bc_expr" \
        "$SHELLSPEC_PROJECT_ROOT/src/Trailers.pkl" >"$AG_DIR/$bc_name.sh" 2>"$AG_DIR/$bc_name.err" || true
    else
      pkl eval -f plain -x "$bc_expr" \
        "$SHELLSPEC_PROJECT_ROOT/src/Trailers.pkl" >"$AG_DIR/$bc_name.sh" 2>"$AG_DIR/$bc_name.err" || true
    fi
    awk '!done && $0 == "set -eu" { print "agent_from_process_tree() { return 1; }"; done = 1 } { print }' \
      "$AG_DIR/$bc_name.sh" >"$AG_DIR/$bc_name-notree.sh"
  done
}
drop_checks() { rm -rf "$AG_DIR"; }

prepare() {
  clear_agents
  AG_BASE=$(mktemp -d)
  AG_REPO="$AG_BASE/repo with space"
  mkdir "$AG_REPO" "$AG_BASE/bin"
  git init --quiet --initial-branch=main "$AG_REPO"
  git -C "$AG_REPO" config user.name 'repo-policy-pack test'
  git -C "$AG_REPO" config user.email 'repo-policy-pack-test@example.invalid'
  git -C "$AG_REPO" config commit.gpgsign false
}
cleanup() { rm -rf "$AG_BASE"; }

# install <check name> [trailer key]: the generated command as the commit-msg
# hook. Without a key, REPO_POLICY_PACK_TRAILER_KEY is Assisted-by, as Pkl sets it.
install() {
  cp "$AG_DIR/$1.sh" "$AG_BASE/check.sh"
  {
    printf '%s\n' '#!/bin/sh'
    printf 'REPO_POLICY_PACK_MESSAGE_FILE="$1" REPO_POLICY_PACK_TRAILER_KEY=%s "%s" -o errexit -c "$(cat "%s")"\n' \
      "${2:-Assisted-by}" "$SHELLSPEC_SHELL" "$AG_BASE/check.sh"
  } >"$AG_REPO/.git/hooks/commit-msg"
  chmod +x "$AG_REPO/.git/hooks/commit-msg"
}

# run_step <check name> <message text, printf %b> [trailer key]: run the step
# command directly on a message file, in the repository. An empty key is
# passed as empty; only a missing one becomes Assisted-by.
run_step() {
  printf '%b' "$2" >"$AG_BASE/msg file"
  (cd "$AG_REPO" && REPO_POLICY_PACK_MESSAGE_FILE="$AG_BASE/msg file" REPO_POLICY_PACK_TRAILER_KEY="${3-Assisted-by}" \
    run_hook -o errexit -c "$(cat "$AG_DIR/$1.sh")" </dev/null)
}

g() { require_scratch_repo "$AG_REPO"; GIT_EDITOR=${ED:-true} GIT_SEQUENCE_EDITOR=${SEQ:-true} git -C "$AG_REPO" "$@"; }
count() { require_scratch_repo "$AG_REPO"; git -C "$AG_REPO" rev-list --count HEAD 2>/dev/null || echo 0; }
parsed_of() { require_scratch_repo "$AG_REPO"; git -C "$AG_REPO" log -1 --format=%B "$1" | git interpret-trailers --parse; }
# key_count <rev> <exact trailer line>: how often git parses that trailer.
key_count() { parsed_of "$1" | grep -c -x -F -- "$2" || true; }

# editor <name> <sh body>: write an editor program and print its path.
editor() {
  printf '#!/bin/sh\n%s\n' "$2" >"$AG_BASE/$1.sh"
  chmod +x "$AG_BASE/$1.sh"
  printf '%s\n' "$AG_BASE/$1.sh"
}

# ---- detection, as a function ----------------------------------------------

# detect [VAR=value...]: run agent_detect in the shell under test, under
# errexit and nounset, with only the given agent variables and the process
# tree stubbed out. Runs in an empty directory, so that a hostile value that
# ran a command would leave a file there.
detect() {
  dt_dir=$(mktemp -d)
  (
    clear_agents
    for dt_a in "$@"; do export "$dt_a"; done
    cd "$dt_dir" && "$SHELLSPEC_SHELL" -o errexit -o nounset -c \
      '. "$1"; . "$2"; agent_from_process_tree() { return 1; }; agent_detect' sh "$AG_PT" "$AG_LIB"
  )
  dt_rc=$?
  dt_left=$(ls -A "$dt_dir")
  rm -rf "$dt_dir"
  [ -z "$dt_left" ] || { echo "files left: $dt_left"; return 99; }
  return "$dt_rc"
}

# detect_msg <message text, printf %b> [key]: as detect with no variables,
# with the message file given, so that the trailer signal is used.
detect_msg() {
  dm_dir=$(mktemp -d)
  printf '%b' "$1" >"$dm_dir/msg"
  (
    clear_agents
    cd "$dm_dir" && "$SHELLSPEC_SHELL" -o errexit -o nounset -c \
      '. "$1"; . "$2"; agent_from_process_tree() { return 1; }; agent_detect "$3" "$4"' \
      sh "$AG_PT" "$AG_LIB" "$dm_dir/msg" "${2:-}"
  )
  dm_rc=$?
  rm "$dm_dir/msg"
  dm_left=$(ls -A "$dm_dir")
  rm -rf "$dm_dir"
  [ -z "$dm_left" ] || { echo "files left: $dm_left"; return 99; }
  return "$dm_rc"
}

Describe 'agent_detect'
  Describe 'from each entry of the agent table'
    Parameters
      'CLAUDECODE=1' 'Claude Code'
      'CLAUDE_CODE=1' 'Claude Code'
      'CLAUDE_CODE_IS_COWORK=1' 'Claude Code'
      'CODEX_SANDBOX=seatbelt' 'Codex'
      'CODEX_CI=1' 'Codex'
      'CODEX_THREAD_ID=abc' 'Codex'
      'CURSOR_AGENT=1' 'Cursor'
      'CURSOR_TRACE_ID=abc' 'Cursor'
      'CURSOR_EXTENSION_HOST_ROLE=agent-exec' 'Cursor'
      'GEMINI_CLI=1' 'Gemini CLI'
      'OPENCODE=1' 'OpenCode'
      'OPENCODE_CLIENT=cli' 'OpenCode'
      'ANTIGRAVITY_AGENT=1' 'Antigravity'
      'AUGMENT_AGENT=1' 'Augment'
      'AMP_CURRENT_THREAD_ID=T-1' 'Amp'
      'CLINE_ACTIVE=true' 'Cline'
      'GOOSE_TERMINAL=1' 'Goose'
      'COPILOT_MODEL=some-model' 'GitHub Copilot'
      'COPILOT_ALLOW_ALL=true' 'GitHub Copilot'
      'COPILOT_GITHUB_TOKEN=ghu_secretvalue' 'GitHub Copilot'
      'COPILOT_CLI=1' 'GitHub Copilot'
      'PI_CODING_AGENT=1' 'Pi'
      'QWEN_CODE=1' 'Qwen Code'
    End

    It "finds $2 from $1 and prints only the display name"
      When call detect "$1"
      The status should be success
      The output should equal "$2"
    End
  End

  Describe 'from values that are not a signal'
    Parameters
      'CLAUDECODE=0'
      'CLAUDECODE=true'
      'CLAUDECODE='
      'GEMINI_CLI='
      'CURSOR_EXTENSION_HOST_ROLE=user'
      'REPL_ID=abc'
      'AGENT=claude-code'
      'AI_AGENT=codex'
    End

    It "finds nothing from $1"
      When call detect "$1"
      The status should equal 1
      The output should equal ''
    End
  End

  It 'finds nothing with no agent variable'
    When call detect
    The status should equal 1
    The output should equal ''
  End

  It 'prefers the vendor documented CLAUDECODE over a community listed variable'
    When call detect 'CURSOR_TRACE_ID=abc' 'CLAUDECODE=1'
    The output should equal 'Claude Code'
  End

  It 'prints only the display name for a hostile value of a presence variable'
    When call detect "CODEX_THREAD_ID=$(hostile)"
    The status should be success
    The output should equal 'Codex'
  End

  It 'prints only the display name for a hostile value of a credential-like variable'
    When call detect "COPILOT_GITHUB_TOKEN=$(hostile)"
    The status should be success
    The output should equal 'GitHub Copilot'
  End

  It 'finds nothing, and runs nothing, for a hostile CLAUDECODE value'
    When call detect "CLAUDECODE=$(hostile)"
    The status should equal 1
    The output should equal ''
  End

  It 'finds nothing, and runs nothing, for a hostile CURSOR_EXTENSION_HOST_ROLE value'
    When call detect "CURSOR_EXTENSION_HOST_ROLE=$(hostile)"
    The status should equal 1
    The output should equal ''
  End

  Describe 'from an existing trailer'
    Parameters
      'subject\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n' 'Claude Code'
      'subject\n\nCo-Authored-By: Claude <noreply@anthropic.com>\n' 'Claude Code'
      'subject\n\nco-authored-by: claude\n' 'Claude Code'
      'subject\n\nAssisted-by: Claude Code\n' 'Claude Code'
      'subject\n\nAssisted-by: Gemini CLI\n' 'Gemini CLI'
      'subject\n\nGenerated-by: OpenCode\n' 'OpenCode'
      'subject\n\nASSISTED-BY: github copilot <x@example.invalid>\n' 'GitHub Copilot'
    End

    It "finds $2 in the trailer block"
      When call detect_msg "$1"
      The status should be success
      The output should equal "$2"
    End
  End

  Describe 'from a message whose body holds a --- line'
    It 'reads the trailer block that follows it'
      When call detect_msg 'subject\n\nbody\n---\nmore body\n\nAssisted-by: Gemini CLI\n'
      The status should be success
      The output should equal 'Gemini CLI'
    End
  End

  Describe 'from trailers that name no agent'
    Parameters
      'subject\n\nCo-authored-by: Jane Doe <jane@example.invalid>\n'
      'subject\n\nAssisted-by: Somebody\n'
      'subject\n\nSigned-off-by: Claude Code\n'
      'subject\n\nAssisted-by: Claude Code\n\nlast paragraph, so no trailer block above\n'
      'subject\n\nAssisted-by: Claudette\n'
      'subject\n'
    End

    It "finds nothing in: $1"
      When call detect_msg "$1"
      The status should equal 1
      The output should equal ''
    End
  End

  It 'finds an agent under a custom trailer key only when that key is given'
    both_keys() {
      detect_msg 'subject\n\nX-Agent: Codex\n' || echo "without key: none"
      detect_msg 'subject\n\nX-Agent: Codex\n' X-Agent
    }
    When call both_keys
    The line 1 of output should equal 'without key: none'
    The line 2 of output should equal 'Codex'
  End

  It 'runs nothing for a hostile trailer value'
    When call detect_msg 'subject\n\nAssisted-by: $(touch x) `touch y`\n'
    The status should equal 1
    The output should equal ''
  End
End

# ---- detection from the process tree ----------------------------------------

# fake_agent <name>: a copy of the system shell named <name>. Started with -c
# and a command list that ends in `:`, it forks for the command instead of
# replacing itself, so it stays an ancestor.
fake_agent() {
  cp "$(command -v sh)" "$AG_BASE/bin/$1"
  printf '%s\n' "$AG_BASE/bin/$1"
}

# tree_detect <extra library text>: agent_detect with no agent variables, the
# real process-tree walk, and the extra text after the libraries.
tree_cmd='. "$1"; . "$2"; eval "$3"; agent_detect'

Describe 'agent_from_process_tree'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'finds a fake opencode ancestor nearer than any real agent'
    under_opencode() {
      oc=$(fake_agent opencode)
      "$oc" -c '"$1" -c "$2" sh "$3" "$4" ""; :' sh "$SHELLSPEC_SHELL" "$tree_cmd" "$AG_PT" "$AG_LIB"
    }
    When call under_opencode
    The status should be success
    The output should equal 'OpenCode'
  End

  It 'finds a fake claude ancestor that sits below a fake opencode ancestor'
    claude_under_opencode() {
      oc=$(fake_agent opencode)
      cl=$(fake_agent claude)
      "$oc" -c '"$1" -c "\"\$1\" -c \"\$2\" sh \"\$3\" \"\$4\" \"\"; :" sh "$2" "$3" "$4" "$5"; :' \
        sh "$cl" "$SHELLSPEC_SHELL" "$tree_cmd" "$AG_PT" "$AG_LIB"
    }
    When call claude_under_opencode
    The output should equal 'Claude Code'
  End

  It 'does not match a name that only contains an agent name'
    near_names() {
      oc=$(fake_agent opencode)
      nm=$(fake_agent claude-helper)
      "$oc" -c '"$1" -c "\"\$1\" -c \"\$2\" sh \"\$3\" \"\$4\" \"\"; :" sh "$2" "$3" "$4" "$5"; :' \
        sh "$nm" "$SHELLSPEC_SHELL" "$tree_cmd" "$AG_PT" "$AG_LIB"
    }
    When call near_names
    The output should equal 'OpenCode'
  End

  It 'finds a fake opencode ancestor through the ps fallback'
    ps_fallback() {
      command -v ps >/dev/null 2>&1 || { echo no-ps; return 0; }
      oc=$(fake_agent opencode)
      "$oc" -c '"$1" -c "$2" sh "$3" "$4" "pt_have_proc() { return 1; }"; :' sh "$SHELLSPEC_SHELL" "$tree_cmd" "$AG_PT" "$AG_LIB"
    }
    When call ps_fallback
    The output should equal 'OpenCode'
  End

  It 'walks a stubbed tree and prints only the display name'
    stub_tree() {
      "$SHELLSPEC_SHELL" -o errexit -o nounset -c '
        . "$1"; . "$2"
        pt_parent() { case $1 in 500) echo 400 ;; 400) echo 300 ;; 300) echo 1 ;; esac; }
        agent_exe() { case $1 in 300) echo claude ;; *) echo bash ;; esac; }
        agent_from_process_tree 500
        pt_parent() { case $1 in 500) echo 400 ;; 400) echo 1 ;; esac; }
        agent_from_process_tree 500 || echo none' sh "$AG_PT" "$AG_LIB"
    }
    When call stub_tree
    The line 1 of output should equal 'Claude Code'
    The line 2 of output should equal 'none'
  End
End

# ---- the steps through real git ---------------------------------------------

# with_agent <VAR=value or none> <command...>: run the command with only that
# agent variable set.
with_agent() {
  (
    clear_agents
    [ "$1" = none ] || export "$1"
    shift
    "$@"
  )
}

# route <check> <agent> <commit|amend|reword>: make the change through that
# route with the agent variable set, and print the status and the number of
# Assisted-by: trailers that git parses for each agent.
route() {
  install "$1"
  rt_agent=$2
  echo base >"$AG_REPO/base.txt"; g add base.txt; g commit --quiet --no-verify -m base
  case $3 in
    commit)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      with_agent "$rt_agent" g commit --quiet -m subject >/dev/null 2>&1; rt_rc=$?
      rt_rev=HEAD
      ;;
    amend)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      g commit --quiet --no-verify -m subject
      with_agent "$rt_agent" g commit --quiet --amend --no-edit >/dev/null 2>&1; rt_rc=$?
      if [ "$rt_rc" -eq 0 ]; then
        with_agent "$rt_agent" g commit --quiet --amend --no-edit >/dev/null 2>&1; rt_rc=$?
      fi
      rt_rev=HEAD
      ;;
    reword)
      echo 1 >"$AG_REPO/t1.txt"; g add t1.txt; g commit --quiet --no-verify -m t1
      echo 2 >"$AG_REPO/t2.txt"; g add t2.txt; g commit --quiet --no-verify -m t2
      printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$AG_BASE/seq.sh"
      chmod +x "$AG_BASE/seq.sh"
      SEQ="$AG_BASE/seq.sh" with_agent "$rt_agent" g rebase --quiet -i HEAD~2 >/dev/null 2>&1; rt_rc=$?
      [ "$rt_rc" -eq 0 ] || g rebase --abort >/dev/null 2>&1
      printf 'picked=%s ' "$(key_count HEAD 'Assisted-by: Claude Code')"
      rt_rev=HEAD~1
      ;;
  esac
  printf 'rc_zero=%s claude=%s gemini=%s subject=%s\n' \
    "$([ "$rt_rc" -eq 0 ] && echo yes || echo no)" \
    "$(key_count "$rt_rev" 'Assisted-by: Claude Code')" \
    "$(key_count "$rt_rev" 'Assisted-by: Gemini CLI')" \
    "$(git -C "$AG_REPO" log -1 --format=%s "$rt_rev")"
}

Describe 'add-agent-trailer generated command'
  BeforeAll 'build_checks'
  AfterAll 'drop_checks'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'is generated by pkl'
    generated() { [ -s "$AG_DIR/add.sh" ] && [ -s "$AG_DIR/block.sh" ] || { cat "$AG_DIR"/*.err; return 1; }; }
    When call generated
    The status should be success
  End

  Describe 'on a new commit'
    It 'adds Assisted-by: Claude Code from CLAUDECODE=1'
      When call route add-notree CLAUDECODE=1 commit
      The output should equal 'rc_zero=yes claude=1 gemini=0 subject=subject'
    End
    It 'adds Assisted-by: Gemini CLI from GEMINI_CLI'
      When call route add-notree GEMINI_CLI=1 commit
      The output should equal 'rc_zero=yes claude=0 gemini=1 subject=subject'
    End
    It 'adds nothing and succeeds with no agent'
      When call route add-notree none commit
      The output should equal 'rc_zero=yes claude=0 gemini=0 subject=subject'
    End
  End

  Describe 'on git commit --amend, twice'
    It 'adds one Assisted-by: Claude Code from CLAUDECODE=1, with no duplicate'
      When call route add-notree CLAUDECODE=1 amend
      The output should equal 'rc_zero=yes claude=1 gemini=0 subject=subject'
    End
    It 'adds one Assisted-by: Gemini CLI from GEMINI_CLI, with no duplicate'
      When call route add-notree GEMINI_CLI=1 amend
      The output should equal 'rc_zero=yes claude=0 gemini=1 subject=subject'
    End
    It 'adds nothing with no agent'
      When call route add-notree none amend
      The output should equal 'rc_zero=yes claude=0 gemini=0 subject=subject'
    End
  End

  Describe 'on a rebase reword'
    It 'adds Assisted-by: Claude Code to the reworded commit only'
      When call route add-notree CLAUDECODE=1 reword
      The output should equal 'picked=0 rc_zero=yes claude=1 gemini=0 subject=t1'
    End
    It 'adds Assisted-by: Gemini CLI to the reworded commit'
      When call route add-notree GEMINI_CLI=1 reword
      The output should equal 'picked=0 rc_zero=yes claude=0 gemini=1 subject=t1'
    End
    It 'adds nothing with no agent'
      When call route add-notree none reword
      The output should equal 'picked=0 rc_zero=yes claude=0 gemini=0 subject=t1'
    End
  End

  It 'adds the trailer from a fake opencode ancestor with the real process-tree walk'
    tree_commit() {
      install add
      oc=$(fake_agent opencode)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      "$oc" -c 'GIT_EDITOR=true git -C "$1" commit --quiet -m subject >/dev/null 2>&1; :' sh "$AG_REPO"
      parsed_of HEAD
    }
    When call tree_commit
    The output should equal 'Assisted-by: OpenCode'
  End

  # commit_msg <agent> <message text, printf %b> [check] [key]: a new commit
  # with the message, through the hook. Prints the trailers git parses.
  commit_msg() {
    install "${3:-add-notree}" "${4:-}"
    printf '%b' "$2" >"$AG_BASE/msg.txt"
    echo a >"$AG_REPO/a.txt"; g add a.txt
    with_agent "$1" g commit --quiet -F "$AG_BASE/msg.txt" >/dev/null 2>&1 || { echo failed; return 0; }
    parsed_of HEAD
  }

  It 'does not duplicate an existing identical trailer, also on amend'
    identical() {
      commit_msg CLAUDECODE=1 'subject\n\nAssisted-by: Claude Code\n' >/dev/null
      with_agent CLAUDECODE=1 g commit --quiet --amend --no-edit >/dev/null 2>&1 || echo failed
      parsed_of HEAD
    }
    When call identical
    The output should equal 'Assisted-by: Claude Code'
  End

  It 'adds no second trailer when Co-Authored-By already names Claude'
    When call commit_msg CLAUDECODE=1 'subject\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n'
    The output should equal 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
  End

  It 'keeps a different agent trailer and adds the detected one'
    When call commit_msg CLAUDECODE=1 'subject\n\nAssisted-by: Codex\n'
    The line 1 of output should equal 'Assisted-by: Codex'
    The line 2 of output should equal 'Assisted-by: Claude Code'
    The lines of output should equal 2
  End

  It 'never removes or rewrites a user trailer'
    When call commit_msg CLAUDECODE=1 'subject\n\nFixes:\nSigned-off-by: A <a@example.invalid>\nCo-authored-by: Jane <jane@example.invalid>\n'
    The line 1 of output should equal 'Fixes: '
    The line 2 of output should equal 'Signed-off-by: A <a@example.invalid>'
    The line 3 of output should equal 'Co-authored-by: Jane <jane@example.invalid>'
    The line 4 of output should equal 'Assisted-by: Claude Code'
    The lines of output should equal 4
  End

  It 'honours a custom trailer key'
    When call commit_msg CLAUDECODE=1 'subject\n' add-notree X-Agent
    The output should equal 'X-Agent: Claude Code'
  End

  It 'does not duplicate an existing trailer under a custom key'
    When call commit_msg CLAUDECODE=1 'subject\n\nX-Agent: Claude Code\n' add-notree X-Agent
    The output should equal 'X-Agent: Claude Code'
  End

  It 'writes only the display name for a hostile environment value, and runs nothing'
    hostile_commit() {
      install add-notree
      echo a >"$AG_REPO/a.txt"; g add a.txt
      (clear_agents; CODEX_THREAD_ID=$(hostile); export CODEX_THREAD_ID; cd "$AG_REPO" && g commit --quiet -m subject) >/dev/null 2>&1 || echo failed
      printf '%s\n' "$(git -C "$AG_REPO" log -1 --format=%B)"
      [ ! -e "$AG_REPO/x" ] && [ ! -e "$AG_REPO/y" ] && echo no-injection
    }
    When call hostile_commit
    The line 1 of output should equal 'subject'
    The line 2 of output should equal ''
    The line 3 of output should equal 'Assisted-by: Codex'
    The line 4 of output should equal 'no-injection'
    The lines of output should equal 4
  End

  Describe 'on an abandoned or empty message'
    # outcome <agent> <git commit args>: commit a staged change with the
    # editor in ED and print aborted, or the trailers git parses.
    outcome() {
      install add-notree
      oc_agent=$1; shift
      echo a >>"$AG_REPO/a.txt"; g add a.txt
      oc_before=$(count)
      with_agent "$oc_agent" g commit --quiet "$@" >/dev/null 2>&1; oc_rc=$?
      if [ "$oc_rc" -ne 0 ] && [ "$(count)" -eq "$oc_before" ]; then echo "aborted commits=$(count)"; return 0; fi
      printf 'committed subject=%s line2=[%s]\n' "$(git -C "$AG_REPO" log -1 --format=%s)" \
        "$(git -C "$AG_REPO" log -1 --format=%B | sed -n 2p)"
      parsed_of HEAD
    }

    It 'aborts a commit whose editor leaves only comments'
      run() { ED=$(editor comments-only '{ grep "^#" "$1" || true; } >"$1.new" && mv "$1.new" "$1"') outcome CLAUDECODE=1; }
      When call run
      The output should equal 'aborted commits=0'
    End

    It 'aborts an amend whose editor empties the message'
      run() {
        echo a >"$AG_REPO/a.txt"; g add a.txt; g commit --quiet --no-verify -m first
        ED=$(editor empty ': >"$1"') outcome CLAUDECODE=1 --amend
      }
      When call run
      The output should equal 'aborted commits=1'
    End

    It 'aborts git commit -s with the editor quit unchanged'
      When call outcome CLAUDECODE=1 -s
      The output should equal 'aborted commits=0'
    End

    It 'aborts an unedited commit.template message'
      run() {
        printf 'Subject line\n\n# Write the body.\n' >"$AG_BASE/template.txt"
        git -C "$AG_REPO" config commit.template "$AG_BASE/template.txt"
        outcome CLAUDECODE=1
      }
      When call run
      The output should equal 'aborted commits=0'
    End

    It 'aborts -s with an unedited commit.template message'
      run() {
        printf 'Subject line\n' >"$AG_BASE/template.txt"
        git -C "$AG_REPO" config commit.template "$AG_BASE/template.txt"
        outcome CLAUDECODE=1 -s
      }
      When call run
      The output should equal 'aborted commits=0'
    End

    It 'keeps the subject of an edited commit.template message separate from the trailer'
      run() {
        printf 'Subject line\n' >"$AG_BASE/template.txt"
        git -C "$AG_REPO" config commit.template "$AG_BASE/template.txt"
        ED=$(editor add-body 'printf "\\nbody\\n" >>"$1"') outcome CLAUDECODE=1
      }
      When call run
      The line 1 of output should equal 'committed subject=Subject line line2=[]'
      The line 2 of output should equal 'Assisted-by: Claude Code'
    End

    It 'keeps the trailer out of the subject when the strip cleanup removes the comments'
      run() { ED=$(editor subject-and-comments 'printf "subject\\n# a comment\\n# another\\n" >"$1"') outcome CLAUDECODE=1; }
      When call run
      The line 1 of output should equal 'committed subject=subject line2=[]'
      The line 2 of output should equal 'Assisted-by: Claude Code'
      The lines of output should equal 2
    End
  End

  Describe 'on a merge'
    # merge_with <merge args...>: a real merge with CLAUDECODE=1, then the
    # subject, the second line, and the trailers git parses.
    merge_with() {
      install add-notree
      echo base >"$AG_REPO/base.txt"; g add base.txt; g commit --quiet --no-verify -m base
      g checkout --quiet -b topic
      echo t >"$AG_REPO/t.txt"; g add t.txt; g commit --quiet --no-verify -m topic
      g checkout --quiet main
      echo m >"$AG_REPO/m.txt"; g add m.txt; g commit --quiet --no-verify -m ahead
      with_agent CLAUDECODE=1 g merge --quiet --no-ff "$@" topic >/dev/null 2>&1 || { echo failed; return 0; }
      printf 'subject=%s line2=[%s]\n' "$(git -C "$AG_REPO" log -1 --format=%s)" \
        "$(git -C "$AG_REPO" log -1 --format=%B | sed -n 2p)"
      parsed_of HEAD
    }

    It 'keeps the subject of git merge -m and adds a separate trailer block'
      When call merge_with -m 'merge the topic'
      The line 1 of output should equal 'subject=merge the topic line2=[]'
      The line 2 of output should equal 'Assisted-by: Claude Code'
    End

    It 'keeps the subject of the default merge message and adds a separate trailer block'
      When call merge_with
      The line 1 of output should equal "subject=Merge branch 'topic' line2=[]"
      The line 2 of output should equal 'Assisted-by: Claude Code'
    End

    It 'adds the trailer to the final block of a message that holds a --- line'
      divider() {
        (clear_agents; CLAUDECODE=1; export CLAUDECODE; run_step add-notree 'subject\n\nbody\n---\nmore body\n') || return 1
        cat "$AG_BASE/msg file"
      }
      When call divider
      The line 4 of output should equal '---'
      The line 5 of output should equal 'more body'
      The line 6 of output should equal ''
      The line 7 of output should equal 'Assisted-by: Claude Code'
      The lines of output should equal 7
    End

    It 'starts its own block when the message file has no final newline'
      no_newline() {
        (clear_agents; CLAUDECODE=1; export CLAUDECODE; run_step add-notree "Merge branch 'topic'") || return 1
        cat "$AG_BASE/msg file"
      }
      When call no_newline
      The line 1 of output should equal "Merge branch 'topic'"
      The line 2 of output should equal ''
      The line 3 of output should equal 'Assisted-by: Claude Code'
      The lines of output should equal 3
    End
  End

  Describe 'with a bad trailer key'
    Parameters
      'bad key'
      '$(touch x)'
      ''
      'X_Agent'
      'X.Agent'
      'a/b'
      'x*'
      '-x'
    End

    It "fails, runs nothing, and leaves the message alone for the key [$1]"
      bad_key() {
        (clear_agents; CLAUDECODE=1; export CLAUDECODE; run_step add-notree 'subject\n' "$1")
        bk_rc=$?
        cat "$AG_BASE/msg file"
        [ ! -e "$AG_REPO/x" ] && echo no-injection
        return "$bk_rc"
      }
      When call bad_key "$1"
      The status should be failure
      The line 1 of output should equal 'subject'
      The line 2 of output should equal 'no-injection'
      The stderr should include 'add-agent-trailer: the trailer key'
      The stderr should include 'letters, digits, and -'
    End
  End

  It 'fails a real commit closed, with no commit made, for the key X.Agent'
    dotted_key() {
      install add-notree X.Agent
      echo a >"$AG_REPO/a.txt"; g add a.txt
      with_agent CLAUDECODE=1 g commit --quiet -m subject 2>"$AG_BASE/err" >/dev/null && echo committed
      printf 'commits=%s\n' "$(count)"
      grep -c 'add-agent-trailer: the trailer key' "$AG_BASE/err"
    }
    When call dotted_key
    The line 1 of output should equal 'commits=0'
    The line 2 of output should equal 1
  End
End

# route_msg <route> <message, printf %b> [key]: the commit under test is
# made from the message, through the route (a new commit; a commit then two
# amends; or a rebase reword), with CLAUDECODE=1 and the process-tree walk
# stubbed out. Prints the status and the trailers git parses for it.
route_msg() {
  install add-notree "${3:-}"
  printf '%b' "$2" >"$AG_BASE/msg.txt"
  echo base >"$AG_REPO/base.txt"; g add base.txt; g commit --quiet --no-verify -m base
  case $1 in
    commit)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      with_agent CLAUDECODE=1 g commit --quiet -F "$AG_BASE/msg.txt" >/dev/null 2>&1; rm_rc=$?
      rm_rev=HEAD
      ;;
    amend)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      g commit --quiet --no-verify -F "$AG_BASE/msg.txt"
      with_agent CLAUDECODE=1 g commit --quiet --amend --no-edit >/dev/null 2>&1; rm_rc=$?
      if [ "$rm_rc" -eq 0 ]; then
        with_agent CLAUDECODE=1 g commit --quiet --amend --no-edit >/dev/null 2>&1; rm_rc=$?
      fi
      rm_rev=HEAD
      ;;
    reword)
      echo 1 >"$AG_REPO/t1.txt"; g add t1.txt; g commit --quiet --no-verify -F "$AG_BASE/msg.txt"
      echo 2 >"$AG_REPO/t2.txt"; g add t2.txt; g commit --quiet --no-verify -m t2
      printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$AG_BASE/seq.sh"
      chmod +x "$AG_BASE/seq.sh"
      SEQ="$AG_BASE/seq.sh" with_agent CLAUDECODE=1 g rebase --quiet -i HEAD~2 >/dev/null 2>&1; rm_rc=$?
      [ "$rm_rc" -eq 0 ] || g rebase --abort >/dev/null 2>&1
      rm_rev=HEAD~1
      ;;
  esac
  echo "rc_zero=$([ "$rm_rc" -eq 0 ] && echo yes || echo no)"
  parsed_of "$rm_rev"
}

# abandon_route <route>: the editor empties the message, with CLAUDECODE=1.
# Prints whether git failed, and how many Assisted-by trailers exist in the
# whole history afterwards.
abandon_route() {
  install add-notree
  ar_ed=$(editor empty ': >"$1"')
  echo base >"$AG_REPO/base.txt"; g add base.txt; g commit --quiet --no-verify -m base
  case $1 in
    commit)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      ED=$ar_ed with_agent CLAUDECODE=1 g commit --quiet >/dev/null 2>&1; ar_rc=$?
      ;;
    amend)
      ED=$ar_ed with_agent CLAUDECODE=1 g commit --quiet --amend >/dev/null 2>&1; ar_rc=$?
      ;;
    reword)
      echo 1 >"$AG_REPO/t1.txt"; g add t1.txt; g commit --quiet --no-verify -m t1
      echo 2 >"$AG_REPO/t2.txt"; g add t2.txt; g commit --quiet --no-verify -m t2
      printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$AG_BASE/seq.sh"
      chmod +x "$AG_BASE/seq.sh"
      ED=$ar_ed SEQ="$AG_BASE/seq.sh" with_agent CLAUDECODE=1 g rebase --quiet -i HEAD~2 >/dev/null 2>&1; ar_rc=$?
      [ "$ar_rc" -eq 0 ] || g rebase --abort >/dev/null 2>&1
      ;;
  esac
  printf 'rc_zero=%s assisted=%s\n' "$([ "$ar_rc" -eq 0 ] && echo yes || echo no)" \
    "$(git -C "$AG_REPO" log --all --format=%B | grep -c '^Assisted-by:' || true)"
}

Describe 'add-agent-trailer on each route'
  BeforeAll 'build_checks'
  AfterAll 'drop_checks'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  Parameters
    commit
    amend
    reword
  End

  It "writes exactly one trailer under a valid custom key, on $1"
    When call route_msg "$1" 'subject\n' X-Agent
    The line 1 of output should equal 'rc_zero=yes'
    The line 2 of output should equal 'X-Agent: Claude Code'
    The lines of output should equal 2
  End

  It "adds no second trailer when Co-Authored-By already names Claude, on $1"
    When call route_msg "$1" 'subject\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n'
    The line 1 of output should equal 'rc_zero=yes'
    The line 2 of output should equal 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
    The lines of output should equal 2
  End

  It "does not duplicate an existing identical trailer, on $1"
    When call route_msg "$1" 'subject\n\nAssisted-by: Claude Code\n'
    The line 1 of output should equal 'rc_zero=yes'
    The line 2 of output should equal 'Assisted-by: Claude Code'
    The lines of output should equal 2
  End

  It "fails closed for the key X_Agent, on $1"
    When call route_msg "$1" 'subject\n' X_Agent
    The line 1 of output should equal 'rc_zero=no'
    The lines of output should equal 1
  End

  It "turns no abandoned message into a commit, on $1"
    When call abandon_route "$1"
    The output should equal 'rc_zero=no assisted=0'
  End
End

Describe 'block-agent-commits generated command'
  BeforeAll 'build_checks'
  AfterAll 'drop_checks'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  Parameters
    commit
    amend
    reword
  End

  It "blocks with CLAUDECODE=1 on $1"
    When call route block-notree CLAUDECODE=1 "$1"
    The output should include 'rc_zero=no claude=0 gemini=0'
  End

  It "blocks with GEMINI_CLI on $1"
    When call route block-notree GEMINI_CLI=1 "$1"
    The output should include 'rc_zero=no claude=0 gemini=0'
  End

  It "passes with no agent on $1"
    When call route block-notree none "$1"
    The output should include 'rc_zero=yes claude=0 gemini=0'
  End
End

Describe 'block-agent-commits messages'
  BeforeAll 'build_checks'
  AfterAll 'drop_checks'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'names only the display name and the way out, never the value'
    blocked() {
      (clear_agents; GEMINI_CLI=$(hostile); export GEMINI_CLI; run_step block-notree 'subject\n')
      bl_rc=$?
      [ ! -e "$AG_REPO/x" ] && [ ! -e "$AG_REPO/y" ] && echo no-injection
      return "$bl_rc"
    }
    When call blocked
    The status should be failure
    The output should equal 'no-injection'
    The stderr should include 'block-agent-commits: '
    The stderr should include '(Gemini CLI)'
    The stderr should include 'HK_SKIP_STEPS=block-agent-commits'
    The stderr should not include 'touch'
    The stderr should not include 'aaaa'
  End

  It 'blocks a message whose trailer names an agent'
    When call run_step block-notree 'subject\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n'
    The status should be failure
    The stderr should include '(Claude Code)'
  End

  It 'never writes to the message file'
    untouched() {
      (clear_agents; CLAUDECODE=1; export CLAUDECODE; run_step block-notree "Merge branch 'topic'") 2>/dev/null
      printf 'bytes=%s\n' "$(wc -c <"$AG_BASE/msg file" | tr -d ' ')"
    }
    When call untouched
    The output should equal 'bytes=20'
  End

  It 'passes with no agent'
    When call run_step block-notree 'subject\n'
    The status should be success
  End

  It 'blocks with the real process-tree walk under a fake claude ancestor'
    tree_block() {
      install block
      cl=$(fake_agent claude)
      echo a >"$AG_REPO/a.txt"; g add a.txt
      "$cl" -c 'GIT_EDITOR=true git -C "$1" commit --quiet -m subject 2>"$2"; echo "rc=$?"; :' sh "$AG_REPO" "$AG_BASE/err"
      grep -c 'block-agent-commits: .*(Claude Code)' "$AG_BASE/err"
    }
    When call tree_block
    The line 1 of output should not equal 'rc=0'
    The line 2 of output should equal 1
  End
End

Describe 'the agent steps through real hk'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  real_hk() {
    command -v hk >/dev/null 2>&1 || { echo no-hk; return 0; }
    cat >"$AG_REPO/hk.pkl" <<EOF
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/Trailers.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/Options.pkl"
hooks { ["commit-msg"] { steps { ["add-agent-trailer"] = Trailers.addAgentTrailer(new Options.AgentTrailerOptions {}) } } }
EOF
    (cd "$AG_REPO" && hk install >/dev/null 2>&1) || { echo install-failed; return 1; }
    echo a >"$AG_REPO/a.txt"; git -C "$AG_REPO" add a.txt hk.pkl
    with_agent CLAUDECODE=1 git -C "$AG_REPO" commit --quiet -m subject >/dev/null 2>&1 || return 1
    with_agent CLAUDECODE=1 git -C "$AG_REPO" commit --quiet --amend --no-edit >/dev/null 2>&1 || return 1
    echo "trailers=$(key_count HEAD 'Assisted-by: Claude Code')"
    cat >"$AG_REPO/hk.pkl" <<EOF
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/Trailers.pkl"
hooks { ["commit-msg"] { steps { ["block-agent-commits"] = Trailers.blockAgentCommits } } }
EOF
    git -C "$AG_REPO" add hk.pkl
    if with_agent CLAUDECODE=1 git -C "$AG_REPO" commit --quiet -m second >/dev/null 2>&1; then echo blocked=no; else echo blocked=yes; fi
  }
  It 'adds one trailer across an amend, then blocks, with CLAUDECODE=1'
    When call real_hk
    The line 1 of output should equal 'trailers=1'
    The line 2 of output should equal 'blocked=yes'
  End
End
