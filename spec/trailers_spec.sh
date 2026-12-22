# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks and the generated hook scripts need literal single-quoted code.
# SC2034: the script paths are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# Specs for the commit-msg trailer scripts. Real git decides when the hook
# fires, as recorded in docs/reference/hk-behaviour.md: a new commit and an amend fire
# it, a rebase reword fires it (through a child amend), a rebase pick does
# not, and an edit stop followed by an amend fires it.

CONFIG_SCRIPT="$SHELLSPEC_PROJECT_ROOT/src/scripts/add-config-trailer.sh"
SKIPPED_SCRIPT="$SHELLSPEC_PROJECT_ROOT/src/scripts/add-skipped-trailer.sh"

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d ' ' -f 1
  else
    shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

# prepare <script> <skip-json>: a throwaway repository whose path contains a
# space, an hk.pkl with known content, a fake hk on PATH that answers
# `hk config get skip_steps`, and a real commit-msg hook running the script
# with the shell that runs the spec.
prepare() {
  P_ROOT=$(mktemp -d)
  P_REPO="$P_ROOT/repo with space"
  mkdir -p "$P_REPO" "$P_ROOT/bin"
  git init --quiet "$P_REPO"
  git -C "$P_REPO" config user.name 'repo-policy-pack test'
  git -C "$P_REPO" config user.email 'repo-policy-pack-test@example.invalid'
  git -C "$P_REPO" config commit.gpgsign false
  printf 'amends "x"\n// known content\n' >"$P_REPO/hk.pkl"
  printf '%s\n' "$2" >"$P_ROOT/skip.json"
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' 'if [ "$1 $2 $3" = "config get skip_steps" ]; then'
    printf 'cat "%s/skip.json"\n' "$P_ROOT"
    printf '%s\n' '  exit 0'
    printf '%s\n' 'fi'
    printf '%s\n' 'exit 1'
  } >"$P_ROOT/bin/hk"
  chmod +x "$P_ROOT/bin/hk"
  # The script as the step runs it: the process-tree functions, then the
  # script text (see src/Trailers.pkl).
  P_SCRIPT="$P_ROOT/$(basename "$1")"
  cat "$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/process-tree.sh" "$1" >"$P_SCRIPT"
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' 'echo run >>"$(git rev-parse --git-dir)/hook-runs"'
    printf '"%s" "%s" "$1"\n' "$SHELLSPEC_SHELL" "$P_SCRIPT"
  } >"$P_REPO/.git/hooks/commit-msg"
  chmod +x "$P_REPO/.git/hooks/commit-msg"
  P_PATH="$P_ROOT/bin:$PATH"
  : >"$P_REPO/.git/hook-runs"
}

set_skip() { printf '%s\n' "$1" >"$P_ROOT/skip.json"; }

# Runs the generated step command, exactly as `Trailers.steps[...].check`
# evaluates, the way hk runs it: `sh -o errexit -c <check>` in the repository
# root, with the message file path supplied only through the step env.
pkl_check() { pkl_step_check Trailers.pkl "$1"; }

run_check() { # run_check <step id> <message file>
  chk=$(pkl_check "$1") || return 1
  (cd "$P_REPO" && PATH="$P_PATH" REPO_POLICY_PACK_MESSAGE_FILE="$2" run_hook -o errexit -c "$chk")
}

cleanup() { rm -rf "$P_ROOT"; }

# g <git args>: git in the repository, fake hk first on PATH, nothing waits.
g() {
  : "${P_REPO:?prepare has not run}"
  PATH="$P_PATH" GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git -C "$P_REPO" "$@"
}

msg_of() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" log -1 --format=%B "$1"; }

runs() { wc -l <"$P_REPO/.git/hook-runs" | tr -d ' '; }

count() { grep -c -- "$1" || true; }

# summary <rev>: counts of each trailer in the message of a commit.
summary() {
  m=$(msg_of "$1")
  printf '%s: config=%s skipped_a=%s skipped_b=%s\n' "$1" \
    "$(printf '%s\n' "$m" | count '^Hooks-Config: ')" \
    "$(printf '%s\n' "$m" | count '^Hooks-Skipped: a$')" \
    "$(printf '%s\n' "$m" | count '^Hooks-Skipped: b$')"
}

# Rewrites the first pick of the todo list to the given verb.
seq_editor() {
  printf '#!/bin/sh\nsed "1s/^pick/%s/" "$1" >"$1.new" && mv "$1.new" "$1"\n' "$1" >"$P_ROOT/seq.sh"
  chmod +x "$P_ROOT/seq.sh"
}

# Two plain commits on topic, made without hooks, replayed onto a moved main
# so a rebase performs real cherry-picks.
rebase_setup() {
  echo base >"$P_REPO/base.txt"
  g add base.txt hk.pkl
  g commit --quiet --no-verify -m base
  g checkout --quiet -b topic
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet --no-verify -m t1
  echo 2 >"$P_REPO/t2.txt"; g add t2.txt; g commit --quiet --no-verify -m t2
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo ahead >"$P_REPO/ahead.txt"; g add ahead.txt; g commit --quiet --no-verify -m ahead
  g checkout --quiet topic
  : >"$P_REPO/.git/hook-runs"
}

rebase_with() { # rebase_with <editor program>
  PATH="$P_PATH" GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$1" git -C "$P_REPO" rebase --quiet -i main >/dev/null 2>&1
}

scenario_direct_twice() {
  printf 'subject\n\nbody\n' >"$P_ROOT/msg file.txt"
  (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
  (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
  cat "$P_ROOT/msg file.txt"
}

scenario_commit() {
  echo a >"$P_REPO/a.txt"
  g add a.txt hk.pkl
  g commit --quiet -m first
  summary HEAD
  echo "runs=$(runs)"
}

scenario_amend() {
  echo a >"$P_REPO/a.txt"
  g add a.txt hk.pkl
  g commit --quiet -m first
  g commit --quiet --amend --no-edit
  g commit --quiet --amend --no-edit
  summary HEAD
  echo "runs=$(runs)"
}

scenario_reword() {
  rebase_setup
  seq_editor reword
  rebase_with "$P_ROOT/seq.sh"
  summary HEAD~1
  summary HEAD
  echo "runs=$(runs)"
}

scenario_reword_twice() {
  rebase_setup
  seq_editor reword
  rebase_with "$P_ROOT/seq.sh"
  g checkout --quiet -B main HEAD~2
  g checkout --quiet topic
  : >"$P_REPO/.git/hook-runs"
  rebase_with "$P_ROOT/seq.sh"
  summary HEAD~1
  echo "runs=$(runs)"
}

scenario_pick() {
  rebase_setup
  rebase_with true
  summary HEAD~1
  summary HEAD
  echo "runs=$(runs)"
}

# Commits made through the hook carry trailers; a later pick keeps them.
scenario_pick_keeps() {
  echo base >"$P_REPO/base.txt"; g add base.txt hk.pkl; g commit --quiet -m base
  g checkout --quiet -b side
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 side)"
  echo ahead >"$P_REPO/ahead.txt"; g add ahead.txt; g commit --quiet --no-verify -m ahead
  g checkout --quiet side
  before=$(msg_of HEAD)
  : >"$P_REPO/.git/hook-runs"
  rebase_with true
  [ "$before" = "$(msg_of HEAD)" ] && echo unchanged
  summary HEAD
  echo "runs=$(runs)"
}

scenario_edit() {
  rebase_setup
  seq_editor edit
  rebase_with "$P_ROOT/seq.sh"
  echo "runs after stop=$(runs)"
  g commit --quiet --amend --no-edit
  PATH="$P_PATH" GIT_EDITOR=true git -C "$P_REPO" rebase --continue >/dev/null 2>&1
  summary HEAD~1
  summary HEAD
  echo "runs=$(runs)"
}

# shared_assertions: expectations that depend on the trailer under test are
# written in each Describe below; the firing counts are the same for both.

Describe 'add-config-trailer.sh'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'
  AfterEach 'cleanup'

  It 'adds the digest of hk.pkl once after two runs, with spaces in both paths'
    digest_ok() {
      out=$(scenario_direct_twice) || return 1
      want="Hooks-Config: $(sha256_of "$P_REPO/hk.pkl")"
      [ "$(printf '%s\n' "$out" | grep -c -x -- "$want")" -eq 1 ] || return 1
      [ "$(printf '%s\n' "$out" | grep -c '^Hooks-Config: ')" -eq 1 ] || return 1
      printf '%s\n' "$out" | grep -q '^body$' || return 1
      echo ok
    }
    When call digest_ok
    The status should be success
    The output should equal ok
  End

  It 'adds the trailer to the final block of a message that holds a --- line'
    divider() {
      printf 'subject\n\nbody\n---\nmore body\n' >"$P_ROOT/msg file.txt"
      (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
      cat "$P_ROOT/msg file.txt"
    }
    When call divider
    The line 4 of output should equal '---'
    The line 5 of output should equal 'more body'
    The line 6 of output should equal ''
    The line 7 of output should match pattern 'Hooks-Config: ????????????????????????????????????????????????????????????????'
    The lines of output should equal 7
  End

  It 'keeps only the hex digest, 64 characters'
    digest_shape() {
      scenario_direct_twice | grep '^Hooks-Config: ' | grep -c -E '^Hooks-Config: [0-9a-f]{64}$'
    }
    When call digest_shape
    The output should equal 1
  End

  It 'adds one trailer on a new commit'
    When call scenario_commit
    The line 1 of output should equal 'HEAD: config=1 skipped_a=0 skipped_b=0'
    The line 2 of output should equal 'runs=1'
  End

  It 'adds no duplicate on repeated amends'
    When call scenario_amend
    The line 1 of output should equal 'HEAD: config=1 skipped_a=0 skipped_b=0'
    The line 2 of output should equal 'runs=3'
  End

  It 'adds one trailer to a reworded commit and leaves a picked one alone'
    When call scenario_reword
    The line 1 of output should equal 'HEAD~1: config=1 skipped_a=0 skipped_b=0'
    The line 2 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
    The line 3 of output should equal 'runs=1'
  End

  It 'keeps one trailer when a commit is reworded a second time'
    When call scenario_reword_twice
    The line 1 of output should equal 'HEAD~1: config=1 skipped_a=0 skipped_b=0'
    The line 2 of output should equal 'runs=1'
  End

  It 'does not run on a plain pick'
    When call scenario_pick
    The line 1 of output should equal 'HEAD~1: config=0 skipped_a=0 skipped_b=0'
    The line 2 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
    The line 3 of output should equal 'runs=0'
  End

  It 'leaves existing trailers unchanged on a plain pick'
    When call scenario_pick_keeps
    The line 1 of output should equal 'unchanged'
    The line 2 of output should equal 'HEAD: config=1 skipped_a=0 skipped_b=0'
    The line 3 of output should equal 'runs=0'
  End

  It 'behaves like an amend after an edit stop'
    When call scenario_edit
    The line 1 of output should equal 'runs after stop=0'
    The line 2 of output should equal 'HEAD~1: config=1 skipped_a=0 skipped_b=0'
    The line 3 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
    The line 4 of output should equal 'runs=1'
  End
End

Describe 'add-skipped-trailer.sh'
  AfterEach 'cleanup'

  Describe 'with an empty skip list'
    BeforeEach 'prepare "$SKIPPED_SCRIPT" "[]"'

    empty_run() {
      printf 'subject\n\nbody\n' >"$P_ROOT/msg file.txt"
      (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt")
      rc=$?
      cat "$P_ROOT/msg file.txt"
      return "$rc"
    }
    It 'adds no trailer and exits 0'
      When call empty_run
      The status should be success
      The output should not include 'Hooks-Skipped'
      The output should include 'body'
    End

    It 'adds no trailer on a new commit'
      When call scenario_commit
      The line 1 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
      The line 2 of output should equal 'runs=1'
    End
  End

  Describe 'with the list b,a,b'
    BeforeEach 'prepare "$SKIPPED_SCRIPT" "[\"b\",\"a\",\"b\"]"'

    twice() {
      scenario_direct_twice || return 1
      printf 'skipped_lines=%s\n' "$(scenario_direct_twice | grep -c '^Hooks-Skipped: ')"
    }
    It 'adds a and b once each after two runs, with spaces in both paths'
      When call twice
      The status should be success
      The output should include 'Hooks-Skipped: a'
      The output should include 'Hooks-Skipped: b'
      The output should include 'skipped_lines=2'
    End

    It 'adds each once on a new commit'
      When call scenario_commit
      The line 1 of output should equal 'HEAD: config=0 skipped_a=1 skipped_b=1'
      The line 2 of output should equal 'runs=1'
    End

    It 'adds no duplicate on repeated amends'
      When call scenario_amend
      The line 1 of output should equal 'HEAD: config=0 skipped_a=1 skipped_b=1'
      The line 2 of output should equal 'runs=3'
    End

    It 'adds each once to a reworded commit and leaves a picked one alone'
      When call scenario_reword
      The line 1 of output should equal 'HEAD~1: config=0 skipped_a=1 skipped_b=1'
      The line 2 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
      The line 3 of output should equal 'runs=1'
    End

    It 'keeps each once when a commit is reworded a second time'
      When call scenario_reword_twice
      The line 1 of output should equal 'HEAD~1: config=0 skipped_a=1 skipped_b=1'
    End

    It 'does not run on a plain pick'
      When call scenario_pick
      The line 3 of output should equal 'runs=0'
    End

    It 'leaves existing trailers unchanged on a plain pick'
      When call scenario_pick_keeps
      The line 1 of output should equal 'unchanged'
      The line 2 of output should equal 'HEAD: config=0 skipped_a=1 skipped_b=1'
      The line 3 of output should equal 'runs=0'
    End

    It 'behaves like an amend after an edit stop'
      When call scenario_edit
      The line 1 of output should equal 'runs after stop=0'
      The line 2 of output should equal 'HEAD~1: config=0 skipped_a=1 skipped_b=1'
      The line 3 of output should equal 'HEAD: config=0 skipped_a=0 skipped_b=0'
      The line 4 of output should equal 'runs=1'
    End
  End

  Describe 'with a list of one'
    BeforeEach 'prepare "$SKIPPED_SCRIPT" "[ \"a\" ]"'
    It 'tolerates spaces inside the list'
      When call scenario_commit
      The line 1 of output should equal 'HEAD: config=0 skipped_a=1 skipped_b=0'
    End
  End
End

Describe 'Hooks-Skipped on a message that holds a --- line'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$SKIPPED_SCRIPT" "[\"a\"]"'

  divider_skipped() {
    printf 'subject\n\nbody\n---\nmore body\n' >"$P_ROOT/msg file.txt"
    (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
    cat "$P_ROOT/msg file.txt"
  }
  It 'adds the trailer after the final block, not above the --- line'
    When call divider_skipped
    The line 4 of output should equal '---'
    The line 5 of output should equal 'more body'
    The line 6 of output should equal ''
    The line 7 of output should equal 'Hooks-Skipped: a'
    The lines of output should equal 7
  End
End

Describe 'trailer refresh across amends'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$SKIPPED_SCRIPT" "[\"a\",\"b\"]"'

  change_list() {
    echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
    g commit --quiet -m first
    set_skip '["b","c"]'
    g commit --quiet --amend --no-edit
    msg_of HEAD | grep '^Hooks-Skipped: ' | tr '\n' ' '
  }
  It 'replaces stale Hooks-Skipped trailers when the list changes'
    When call change_list
    The output should equal 'Hooks-Skipped: b Hooks-Skipped: c '
  End

  empty_list() {
    echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
    g commit --quiet -m first
    set_skip '[]'
    g commit --quiet --amend --no-edit
    echo "left=$(msg_of HEAD | grep -c '^Hooks-Skipped: ' || true)"
  }
  It 'removes every Hooks-Skipped trailer when the list becomes empty'
    When call empty_list
    The output should equal 'left=0'
  End

  missing_file() { (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/nope"); }
  It 'fails on a message file that does not exist'
    When call missing_file
    The status should be failure
    The stderr should include 'no such message file'
  End
End

Describe 'generated step command'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[\"a\"]"'

  hostile_path() { printf '%s' "$P_ROOT/it's \$(touch PWNED) \"x\" file"; }

  both_steps() {
    f=$(hostile_path)
    printf 'subject\n' >"$f"
    run_check add-config-trailer "$f" || return 1
    run_check add-skipped-trailer "$f" || return 1
    run_check add-config-trailer "$f" || return 1
    run_check add-skipped-trailer "$f" || return 1
    cat "$f"
    [ ! -e "$P_REPO/PWNED" ] && echo no-injection
  }
  It 'runs under sh -o errexit -c with a hostile message file path and injects nothing'
    When call both_steps
    The status should be success
    The output should include 'Hooks-Config: '
    The output should include 'Hooks-Skipped: a'
    The output should include 'no-injection'
  End

  one_each() {
    f=$(hostile_path)
    printf 'subject\n' >"$f"
    run_check add-config-trailer "$f"; run_check add-skipped-trailer "$f"
    run_check add-config-trailer "$f"; run_check add-skipped-trailer "$f"
    printf 'config=%s skipped=%s\n' "$(grep -c '^Hooks-Config: ' "$f")" "$(grep -c '^Hooks-Skipped: ' "$f")"
  }
  It 'is idempotent when run twice'
    When call one_each
    The output should equal 'config=1 skipped=1'
  End

  marker_check() {
    chk=$(pkl_check add-config-trailer) || return 1
    case $chk in *'{{'*) echo marker ;; *) echo clean ;; esac
  }
  It 'holds no template marker in the command'
    When call marker_check
    The output should equal clean
  End
End

Describe 'both steps through real hk'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  real_hk() {
    command -v hk >/dev/null 2>&1 || { echo no-hk; return 0; }
    cat >"$P_REPO/hk.pkl" <<EOF
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/Trailers.pkl"
hooks { ["commit-msg"] { steps = Trailers.steps } }
EOF
    rm -f "$P_REPO/.git/hooks/commit-msg"
    ( cd "$P_REPO" && git config hk.skipSteps b,a && hk install >/dev/null 2>&1 ) || return 1
    echo a >"$P_REPO/a.txt"; git -C "$P_REPO" add a.txt hk.pkl
    for i in 1 2 3; do
      git -C "$P_REPO" commit --quiet --allow-empty -m "c$i" >/dev/null 2>&1 || return 1
      git -C "$P_REPO" commit --quiet --amend --allow-empty --no-edit >/dev/null 2>&1 || return 1
    done
    f="$P_ROOT/it's \$(touch PWNED) file"
    printf 'subject\n' >"$f"
    ( cd "$P_REPO" && hk run commit-msg --from-hook "$f" >/dev/null 2>&1 ) || return 1
    m=$(git -C "$P_REPO" log -1 --format=%B)
    printf 'config=%s skipped=%s\n' "$(printf '%s\n' "$m" | grep -c '^Hooks-Config: ')" "$(printf '%s\n' "$m" | grep -c '^Hooks-Skipped: ')"
    printf 'hostile config=%s skipped=%s\n' "$(grep -c '^Hooks-Config: ' "$f")" "$(grep -c '^Hooks-Skipped: ' "$f")"
    [ ! -e "$P_REPO/PWNED" ] && echo no-injection
  }
  It 'writes one Hooks-Config and one of each skipped step, with nothing injected'
    When call real_hk
    The line 1 of output should equal 'config=1 skipped=2'
    The line 2 of output should equal 'hostile config=1 skipped=2'
    The line 3 of output should equal 'no-injection'
  End
End

# ---- empty messages, merge messages, and user trailers ------------------

# run_on <text>: write the text (printf format, no added newline) to a
# message file, run the script under test on it, and print the result.
run_on() {
  # shellcheck disable=SC2059
  printf "$1" >"$P_ROOT/msg file.txt"
  (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
  cat "$P_ROOT/msg file.txt"
}

# unchanged_on <text>: succeed and print unchanged when the script leaves the
# message file byte for byte as it was.
unchanged_on() {
  # shellcheck disable=SC2059
  printf "$1" >"$P_ROOT/msg file.txt"
  cp "$P_ROOT/msg file.txt" "$P_ROOT/before.txt"
  (cd "$P_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
  if cmp -s "$P_ROOT/before.txt" "$P_ROOT/msg file.txt"; then echo unchanged; else cat "$P_ROOT/msg file.txt"; fi
}

SCISSORS='# ------------------------ >8 ------------------------'

# parsed <file>: the trailers that git itself finds in a message file.
parsed() { git interpret-trailers --parse "$1"; }

# abandon: a commit whose editor leaves only the template comments. Prints
# the status and the number of commits.
abandon() {
  echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
  g commit --quiet >/dev/null 2>&1; rc=$?
  echo "rc_zero=$([ "$rc" -eq 0 ] && echo yes || echo no) commits=$(git -C "$P_REPO" rev-list --count HEAD 2>/dev/null || echo 0)"
}

# abandon_amend: an amend whose editor empties the message.
abandon_amend() {
  echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
  g commit --quiet -m first || return 1
  before=$(git -C "$P_REPO" rev-parse HEAD)
  printf '#!/bin/sh\n: >"$1"\n' >"$P_ROOT/empty-editor.sh"; chmod +x "$P_ROOT/empty-editor.sh"
  PATH="$P_PATH" GIT_EDITOR="$P_ROOT/empty-editor.sh" git -C "$P_REPO" commit --quiet --amend >/dev/null 2>&1; rc=$?
  echo "rc_zero=$([ "$rc" -eq 0 ] && echo yes || echo no) head=$([ "$before" = "$(git -C "$P_REPO" rev-parse HEAD)" ] && echo kept || echo changed)"
}

Describe 'an abandoned commit message'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]'
    "$SKIPPED_SCRIPT" '["a"]'
  End

  It "is left alone by $(basename "$1") when only comments remain"
    prepare "$1" "$2"
    When call unchanged_on '\n# Please enter the commit message.\n#\n# On branch main\n'
    The status should be success
    The output should equal unchanged
  End

  It "is left alone by $(basename "$1") when the file is empty"
    prepare "$1" "$2"
    When call unchanged_on ''
    The output should equal unchanged
  End

  It "is left alone by $(basename "$1") when only comments precede the scissors line"
    prepare "$1" "$2"
    When call unchanged_on "# comment\n$SCISSORS\n# Do not modify or remove the line above.\ndiff --git a/a.txt b/a.txt\n+text\n"
    The output should equal unchanged
  End

  It "is left alone by $(basename "$1") when core.commentChar is changed and only comments remain"
    prepare "$1" "$2"
    git -C "$P_REPO" config core.commentChar ';'
    When call unchanged_on '; Please enter the commit message.\n;\n'
    The output should equal unchanged
  End

  It "aborts a commit when the editor leaves only comments, with $(basename "$1")"
    prepare "$1" "$2"
    When call abandon
    The output should equal 'rc_zero=no commits=0'
  End

  It "aborts an amend when the editor empties the message, with $(basename "$1")"
    prepare "$1" "$2"
    When call abandon_amend
    The output should equal 'rc_zero=no head=kept'
  End
End

Describe 'a message with text and a scissors line'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  above_scissors() {
    run_on "subject\n$SCISSORS\ndiff text\n" >/dev/null || return 1
    sed -n '1,/>8/p' "$P_ROOT/msg file.txt" | grep -c '^Hooks-Config: '
  }
  It 'gets the trailer above the scissors line'
    When call above_scissors
    The output should equal 1
  End
End

Describe 'a message file with no final newline, as git writes MERGE_MSG'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]' 'Hooks-Config'
    "$SKIPPED_SCRIPT" '["a"]' 'Hooks-Skipped'
  End

  merge_msg() {
    run_on "Merge branch 'topic'" >/dev/null || return 1
    printf 'subject=%s\n' "$(sed -n 1p "$P_ROOT/msg file.txt")"
    printf 'blank=%s\n' "$(sed -n 2p "$P_ROOT/msg file.txt")"
    printf 'parsed=%s\n' "$(parsed "$P_ROOT/msg file.txt" | grep -c "^$1: " || true)"
  }
  It "gets $3 in its own trailer block, separate from the subject"
    prepare "$1" "$2"
    When call merge_msg "$3"
    The line 1 of output should equal "subject=Merge branch 'topic'"
    The line 2 of output should equal 'blank='
    The line 3 of output should equal 'parsed=1'
  End
End

Describe 'user trailers next to Hooks-Skipped'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$SKIPPED_SCRIPT" "[\"b\"]"'

  keep_user() {
    run_on 'subject\n\nFixes:\nSigned-off-by: A <a@example.invalid>\nHooks-Skipped: a\n' >/dev/null || return 1
    parsed "$P_ROOT/msg file.txt"
  }
  It 'keeps an empty user trailer and replaces only Hooks-Skipped'
    When call keep_user
    The line 1 of output should equal 'Fixes: '
    The line 2 of output should equal 'Signed-off-by: A <a@example.invalid>'
    The line 3 of output should equal 'Hooks-Skipped: b'
    The lines of output should equal 3
  End

  body_line() {
    run_on 'subject\n\nHooks-Skipped: in the body, not a trailer\nmore body\n\nHooks-Skipped: a\n' >/dev/null || return 1
    grep -c '^Hooks-Skipped: in the body' "$P_ROOT/msg file.txt"
  }
  It 'leaves a body line that starts like the trailer alone'
    When call body_line
    The output should equal 1
  End
End

Describe 'add-config-trailer.sh and the hk.pkl file'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  missing_config() {
    rm "$P_REPO/hk.pkl"
    run_on 'subject\n'
  }
  It 'fails with a clear message when hk.pkl is missing at the repository root'
    When call missing_config
    The status should be failure
    The stderr should include 'add-config-trailer: no hk.pkl at the repository root'
  End

  backslash_root() {
    B_REPO="$P_ROOT/back\\slash"
    mkdir -p "$B_REPO"
    git init --quiet "$B_REPO"
    cp "$P_REPO/hk.pkl" "$B_REPO/hk.pkl"
    printf 'subject\n' >"$P_ROOT/msg file.txt"
    (cd "$B_REPO" && PATH="$P_PATH" run_hook "$P_SCRIPT" "$P_ROOT/msg file.txt") || return 1
    grep '^Hooks-Config: ' "$P_ROOT/msg file.txt"
  }
  It 'writes a plain hex digest when the repository path holds a backslash'
    When call backslash_root
    The output should equal "Hooks-Config: $(sha256_of "$P_REPO/hk.pkl")"
  End
End

# ---- messages whose every line starts with the comment character ---------

# text_editor: an editor that replaces the message with one line that starts
# with the comment character.
text_editor() {
  printf '#!/bin/sh\nprintf "%%s\\n" "#123 fix the parser" >"$1"\n' >"$P_ROOT/text-editor.sh"
  chmod +x "$P_ROOT/text-editor.sh"
  printf '%s\n' "$P_ROOT/text-editor.sh"
}

# hash_commit <trailer key> <git commit args>: a staged change, then the
# commit. Prints the status, the subject, and how many trailers with the key
# git itself parses.
hash_commit() {
  key=$1; shift
  echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
  PATH="$P_PATH" git -C "$P_REPO" commit --quiet "$@" >/dev/null 2>&1; rc=$?
  if [ "$rc" -ne 0 ]; then echo "rc_zero=no commits=$(git -C "$P_REPO" rev-list --count HEAD 2>/dev/null || echo 0)"; return 0; fi
  echo "rc_zero=yes subject=$(git -C "$P_REPO" log -1 --format=%s) parsed=$(git -C "$P_REPO" log -1 --format=%B | git interpret-trailers --parse | grep -c "^$key: " || true)"
}

with_file() { printf '%s\n' '#123 fix the parser' >"$P_ROOT/msg.txt"; hash_commit "$1" -F "$P_ROOT/msg.txt"; }
with_editor() { k=$1; shift; GIT_EDITOR=$(text_editor) hash_commit "$k" "$@"; }
with_config() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" config commit.cleanup "$2"; GIT_EDITOR=$(text_editor) hash_commit "$1"; }

Describe 'a real commit whose every line starts with the comment character'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]' 'Hooks-Config'
    "$SKIPPED_SCRIPT" '["a"]' 'Hooks-Skipped'
  End

  It "gets $3 with git commit -m"
    prepare "$1" "$2"
    When call hash_commit "$3" -m '#123 fix the parser'
    The output should equal 'rc_zero=yes subject=#123 fix the parser parsed=1'
  End

  It "gets $3 with git commit -F"
    prepare "$1" "$2"
    When call with_file "$3"
    The output should equal 'rc_zero=yes subject=#123 fix the parser parsed=1'
  End

  It "gets $3 with --cleanup=whitespace and an editor"
    prepare "$1" "$2"
    When call with_editor "$3" --cleanup=whitespace
    The output should equal 'rc_zero=yes subject=#123 fix the parser parsed=1'
  End

  It "gets $3 with --cleanup=verbatim and an editor"
    prepare "$1" "$2"
    When call with_editor "$3" --cleanup=verbatim
    The output should equal 'rc_zero=yes subject=#123 fix the parser parsed=1'
  End

  It "gets $3 with commit.cleanup=whitespace in the git configuration"
    prepare "$1" "$2"
    When call with_config "$3" whitespace
    The output should equal 'rc_zero=yes subject=#123 fix the parser parsed=1'
  End

  It "gets $3 with -m and the comment character changed to ;"
    prepare "$1" "$2"
    git -C "$P_REPO" config core.commentChar ';'
    When call hash_commit "$3" -m ';123 fix the parser'
    The output should equal 'rc_zero=yes subject=;123 fix the parser parsed=1'
  End

  It "gets $3 through an alias, which git 2.43 runs as a child git commit"
    prepare "$1" "$2"
    alias_commit() {
      git -C "$P_REPO" config alias.ci commit
      echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
      PATH="$P_PATH" git -C "$P_REPO" ci --quiet -m '#123 fix the parser' >/dev/null 2>&1 || return 1
      echo "parsed=$(git -C "$P_REPO" log -1 --format=%B | git interpret-trailers --parse | grep -c "^$1: " || true)"
    }
    When call alias_commit "$3"
    The output should equal 'parsed=1'
  End

  It "is still aborted by git with the default cleanup and an editor, with $(basename "$1")"
    prepare "$1" "$2"
    When call with_editor "$3"
    The output should equal 'rc_zero=no commits=0'
  End

  It "is still aborted by git with --cleanup=strip and -e, with $(basename "$1")"
    prepare "$1" "$2"
    When call with_editor "$3" --cleanup=strip -e -m 'replaced by the editor'
    The output should equal 'rc_zero=no commits=0'
  End
End

# ---- the cleanup mode parser and git's own idea of an empty message -------

# editor <name> <sh body>: write an editor script and print its path. The
# body edits the file named by $1.
editor() {
  printf '#!/bin/sh\n%s\n' "$2" >"$P_ROOT/$1.sh"
  chmod +x "$P_ROOT/$1.sh"
  printf '%s\n' "$P_ROOT/$1.sh"
}

# The editor keeps only the lines that start with #, as a user who deletes
# the message text and leaves git's comments.
comments_only() { editor comments-only '{ grep "^#" "$1" || true; } >"$1.new" && mv "$1.new" "$1"'; }

# The editor deletes the lines that start with #, so only text remains.
no_comments() { editor no-comments '{ grep -v "^#" "$1" || true; } >"$1.new" && mv "$1.new" "$1"'; }

# outcome <git commit args>: commit a staged change with the editor in
# $ED (true when unset) and print aborted, or the number of each trailer.
outcome() {
  echo a >>"$P_REPO/a.txt"; g add a.txt hk.pkl
  before=$(git -C "$P_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
  PATH="$P_PATH" GIT_EDITOR="${ED:-true}" git -C "${WHERE:-$P_REPO}" commit --quiet "$@" >"$P_ROOT/out" 2>&1; rc=$?
  after=$(git -C "$P_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
  if [ "$rc" -ne 0 ] && [ "$after" -eq "$before" ]; then echo aborted; return 0; fi
  m=$(git -C "$P_REPO" log -1 --format=%B)
  echo "committed config=$(printf '%s\n' "$m" | git interpret-trailers --parse | grep -c '^Hooks-Config: ' || true) skipped=$(printf '%s\n' "$m" | git interpret-trailers --parse | grep -c '^Hooks-Skipped: ' || true)"
}

e_comments() { ED=$(comments_only) outcome "$@"; }
e_none() { ED=true outcome "$@"; }
e_no_comments() { ED=$(no_comments) outcome "$@"; }
# The editor deletes every line above the scissors line that git -v writes.
e_above_cut() { ED=$(editor above-cut 'sed -n "/ >8 /,\$p" "$1" >"$1.new" && mv "$1.new" "$1"') outcome "$@"; }

template_case() {
  printf 'Subject line\n\n# Write the body.\n' >"$P_ROOT/template.txt"
  git -C "$P_REPO" config commit.template "$P_ROOT/template.txt"
  ED=true outcome
}

# auto_case: a commit whose message starts with #, so that git picks another
# comment character for the amend, then an amend whose editor deletes the
# message lines and leaves only the comments, which start with the ; that
# git picks.
auto_case() {
  git -C "$P_REPO" config core.commentChar auto
  echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
  PATH="$P_PATH" git -C "$P_REPO" commit --quiet -m '#1 first' >/dev/null 2>&1 || return 1
  before=$(git -C "$P_REPO" rev-parse HEAD)
  PATH="$P_PATH" GIT_EDITOR=$(editor semicolons-only '{ grep "^;" "$1" || true; } >"$1.new" && mv "$1.new" "$1"') git -C "$P_REPO" commit --quiet --amend >"$P_ROOT/out" 2>&1; rc=$?
  if [ "$rc" -ne 0 ] && [ "$before" = "$(git -C "$P_REPO" rev-parse HEAD)" ]; then echo aborted; else echo "committed: $(git -C "$P_REPO" log -1 --format=%B | tr '\n' '|')"; fi
}

Describe 'the trailer steps never turn a message that git would abort into a commit'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]'
    "$SKIPPED_SCRIPT" '["a"]'
  End

  It "aborts -s -e -m WIP left with comments only, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_comments -s -e -m WIP
    The output should equal aborted
  End
  It "aborts -m WIP --ed left with comments only, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_comments -m WIP --ed
    The output should equal aborted
  End
  It "aborts -m WIP --edi left with comments only, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_comments -m WIP --edi
    The output should equal aborted
  End
  It "aborts --cl=strip -m '#123 fix the parser', with $(basename "$1")"
    prepare "$1" "$2"
    When call e_none --cl=strip -m '#123 fix the parser'
    The output should equal aborted
  End
  It "aborts git commit -s with the editor quit unchanged, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_none -s
    The output should equal aborted
  End
  It "aborts git commit -s -m '', whose message is only the sign-off, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_none -s -m ''
    The output should equal aborted
  End
  It "aborts -s with commit.cleanup=whitespace when only the sign-off is left, with $(basename "$1")"
    prepare "$1" "$2"
    git -C "$P_REPO" config commit.cleanup whitespace
    When call e_no_comments -s
    The output should equal aborted
  End
  It "aborts --cleanup=whitespace -v left with only the scissors line and the diff, with $(basename "$1")"
    prepare "$1" "$2"
    When call e_above_cut --cleanup=whitespace -v
    The output should equal aborted
  End
  It "aborts an unedited commit.template message, with $(basename "$1")"
    prepare "$1" "$2"
    When call template_case
    The output should equal aborted
  End
  It "aborts an amend left with comments only when core.commentChar is auto, with $(basename "$1")"
    prepare "$1" "$2"
    When call auto_case
    The output should equal aborted
  End
End

Describe 'messages that git commits'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  It 'adds the trailer to a message made only of another trailer, which git does not count as empty'
    When call e_none -m 'Co-authored-by: A <a@example.invalid>'
    The output should equal 'committed config=1 skipped=0'
  End
  It 'adds the trailer to -s -m WIP'
    When call e_none -s -m WIP
    The output should equal 'committed config=1 skipped=0'
  End
  It 'adds the trailer to an edited commit.template message'
    template_edit() {
      printf 'Subject line\n' >"$P_ROOT/template.txt"
      git -C "$P_REPO" config commit.template "$P_ROOT/template.txt"
      ED=$(editor add-body 'printf "\\nbody\\n" >>"$1"') outcome
    }
    When call template_edit
    The output should equal 'committed config=1 skipped=0'
  End
End

# mode_of <argv...>: the cleanup mode that git_message_cleanup prints for an
# owner with the given argument vector, with /proc in use.
mode_of() {
  (
    cd "$P_REPO" || exit 1
    . "$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/process-tree.sh"
    git_owner_pid() { echo $$; }
    pt_have_proc() { return 0; }
    # The argument vector is one string with blanks between the arguments.
    mo_argv=$(printf 'git %s\n' "$1" | tr ' ' '\n')
    pt_args() { printf '%s\n' "$mo_argv"; }
    git_message_cleanup | sed -n 1p
  ) 2>&1
}

Describe 'git_message_cleanup'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  Parameters
    'commit -m x' whitespace
    'commit -s -m x' whitespace
    'commit -s -e -m x' strip
    'commit -m x --ed' strip
    'commit -m x --edi' strip
    'commit -m x --no-e' whitespace
    'commit -e -m x --no-ed' whitespace
    'commit --cl=strip -m x' strip
    'commit --cle verbatim' verbatim
    'commit --mess x' whitespace
    'commit --fil f' whitespace
    'commit --reuse HEAD' whitespace
    'commit --reed HEAD' strip
    'commit -m x --frobnicate' strip
    'commit -m x --no-ve' strip
    'commit -m x -Z' strip
    'commit -m x --cleanup=bogus' strip
    'commit -t f -m x' whitespace
    'commit -am x' whitespace
    'commit' strip
    'merge -m x topic' whitespace
    'merge -s ours -m x topic' whitespace
    'merge -X theirs topic' strip
    'merge --no-ed topic' whitespace
    'merge --ed -m x topic' strip
    'rebase --continue' strip
  End

  It "reads $2 from git $1"
    When call mode_of "$1"
    The output should equal "$2"
  End
End

# fallback_case <git commit args>: as e_comments or e_none, with the ps
# fallback forced in the step command.
fallback_script() {
  sed '/^# git_message_cleanup:/i\
pt_have_proc() { return 1; }
' "$P_SCRIPT" >"$P_SCRIPT.fallback"
  {
    printf '%s\n' '#!/bin/sh'
    printf '"%s" "%s" "$1"\n' "$SHELLSPEC_SHELL" "$P_SCRIPT.fallback"
  } >"$P_REPO/.git/hooks/commit-msg"
}

Describe 'the ps fallback'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  It 'aborts -e -m "drop --no-edit" left with comments only'
    run() { fallback_script; e_comments -e -m 'drop --no-edit'; }
    When call run
    The output should equal aborted
  End
  It 'treats the message as edited, so -m "#123 fix the parser" gets no trailer there'
    run() { fallback_script; e_none -m '#123 fix the parser'; }
    When call run
    The output should equal 'committed config=0 skipped=0'
  End
End

# ---- commit templates given from a subdirectory ---------------------------

# in_sub <runner> <git commit args>: a template sub/tmpl.txt and a root
# template root-tmpl.txt, then the runner with git started in sub/.
in_sub() {
  mkdir -p "$P_REPO/sub"
  printf 'Subject line\n' >"$P_REPO/sub/tmpl.txt"
  printf 'Root subject\n' >"$P_REPO/root-tmpl.txt"
  r=$1; shift
  WHERE="$P_REPO/sub" "$r" "$@"
}

e_body() { ED=$(editor add-body 'printf "\\nbody\\n" >>"$1"') outcome "$@"; }

Describe 'a relative template given from a subdirectory'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]'
    "$SKIPPED_SCRIPT" '["a"]'
  End

  It "aborts -t tmpl.txt left unedited, with $(basename "$1")"
    prepare "$1" "$2"
    When call in_sub e_none -t tmpl.txt
    The output should equal aborted
  End
  It "aborts --template=tmpl.txt left unedited, with $(basename "$1")"
    prepare "$1" "$2"
    When call in_sub e_none --template=tmpl.txt
    The output should equal aborted
  End
  It "aborts -ttmpl.txt left unedited, with $(basename "$1")"
    prepare "$1" "$2"
    When call in_sub e_none -ttmpl.txt
    The output should equal aborted
  End
  It "aborts a relative commit.template, which git reads from the root, left unedited, with $(basename "$1")"
    prepare "$1" "$2"
    git -C "$P_REPO" config commit.template root-tmpl.txt
    When call in_sub e_none
    The output should equal aborted
  End
  It "aborts -t tmpl.txt left unedited under the ps fallback, with $(basename "$1")"
    prepare "$1" "$2"
    fallback_script
    When call in_sub e_none -t tmpl.txt
    The output should equal aborted
  End
  It "aborts a relative commit.template left unedited under the ps fallback, with $(basename "$1")"
    prepare "$1" "$2"
    fallback_script
    git -C "$P_REPO" config commit.template root-tmpl.txt
    When call in_sub e_none
    The output should equal aborted
  End
End

Describe 'an edited template given from a subdirectory'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  It 'gets the trailer with -t tmpl.txt'
    When call in_sub e_body -t tmpl.txt
    The output should equal 'committed config=1 skipped=0'
  End
End

# template_known <GIT_PREFIX or unset> <argv>: the third line that
# git_message_cleanup prints, yes when it knows the template file.
template_known() {
  (
    cd "$P_REPO" || exit 1
    . "$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/process-tree.sh"
    if [ "$1" = unset ]; then unset GIT_PREFIX; else GIT_PREFIX=$1; export GIT_PREFIX; fi
    mo_argv=$(printf 'git %s\n' "$2" | tr ' ' '\n')
    git_owner_pid() { echo $$; }
    pt_have_proc() { return 0; }
    pt_args() { printf '%s\n' "$mo_argv"; }
    git_message_cleanup | sed -n '2s|.*/||p;3p' | tr '\n' ' '
  ) 2>&1
}

Describe 'the template that git_message_cleanup reports'
  AfterEach 'cleanup'
  BeforeEach 'prepare "$CONFIG_SCRIPT" "[]"'

  It 'joins GIT_PREFIX to a relative -t path'
    When call template_known sub/ 'commit -t tmpl.txt'
    The output should equal 'tmpl.txt yes '
  End
  It 'reports an unknown template for a relative -t path when GIT_PREFIX is unset'
    When call template_known unset 'commit -t tmpl.txt'
    The output should equal 'tmpl.txt no '
  End
  It 'keeps an absolute -t path when GIT_PREFIX is unset'
    When call template_known unset 'commit -t /x/tmpl.txt'
    The output should equal 'tmpl.txt yes '
  End
End

Describe 'a hook with no git ancestor'
  AfterEach 'cleanup'

  Parameters
    "$CONFIG_SCRIPT" '[]'
    "$SKIPPED_SCRIPT" '["a"]'
  End

  It "assumes strip, so $(basename "$1") leaves a comment-only message such as #123 alone"
    prepare "$1" "$2"
    When call unchanged_on '#123 fix the parser\n'
    The output should equal unchanged
  End
End
