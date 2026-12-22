# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks and the generated hook scripts need literal single-quoted code.
# SC2034: the script paths are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# Specs for block-no-verify and block-skip-ci-push. Real git decides when each
# hook fires and which git process owns it, as recorded in
# docs/reference/hk-behaviour.md: a new commit and an amend fire prepare-commit-msg
# (owner git commit), a rebase pick fires it with owner git rebase, a rebase
# reword fires it through a child git commit --amend, and git push fires
# pre-push (owner git push). The scripts under test are the generated step
# commands, the process-tree library followed by the script, as hk runs them.

LIB="$SHELLSPEC_PROJECT_ROOT/src/scripts/lib/process-tree.sh"

# build_scripts: write the generated step commands to a temporary directory.
build_scripts() {
  CH_DIR=$(mktemp -d)
  pkl_step_check CommunityHealth.pkl block-no-verify >"$CH_DIR/no-verify.sh" 2>"$CH_DIR/pkl.err" || true
  pkl_step_check CommunityHealth.pkl block-skip-ci-push >"$CH_DIR/skip-ci.sh" 2>>"$CH_DIR/pkl.err" || true
  NV_SCRIPT="$CH_DIR/no-verify.sh"
  SC_SCRIPT="$CH_DIR/skip-ci.sh"
}
drop_scripts() { rm -rf "$CH_DIR"; }

# install_hook <name> <script>: a real git hook that runs the script with the
# shell that runs the spec.
install_hook() {
  {
    printf '%s\n' '#!/bin/sh'
    printf '"%s" "%s" "$@"\n' "$SHELLSPEC_SHELL" "$2"
  } >"$P_REPO/.git/hooks/$1"
  chmod +x "$P_REPO/.git/hooks/$1"
}

prepare() {
  P_REPO=$(new_repo)
  P_BARE=$(mktemp -d)
}
cleanup() { rm -rf "$P_REPO" "$P_BARE"; }

# g <git args>: git in the repository, with nothing waiting for an editor.
g() { require_scratch_repo "$P_REPO"; GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git -C "$P_REPO" "$@"; }

commits() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" rev-list --count HEAD 2>/dev/null || echo 0; }
head_sha() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" rev-parse --verify -q HEAD || echo none; }
stage() { echo "$1" >>"$P_REPO/a.txt"; g add a.txt; }

# ---- commit -------------------------------------------------------------

# commit_case <git commit args>: a staged change, then the commit. Prints
# blocked or allowed, derived from the exit status and the commit count.
commit_case() {
  install_hook prepare-commit-msg "$NV_SCRIPT"
  stage one
  g commit "$@" >"$P_REPO/.git/out" 2>&1; rc=$?
  n=$(commits)
  if [ "$rc" -ne 0 ] && [ "$n" -eq 0 ]; then echo blocked
  elif [ "$rc" -eq 0 ] && [ "$n" -eq 1 ]; then echo allowed
  else echo "unexpected rc=$rc commits=$n $(cat "$P_REPO/.git/out")"; fi
}

# amend_case <git commit args>: one plain commit, then an amend.
amend_case() {
  install_hook prepare-commit-msg "$NV_SCRIPT"
  stage one
  g commit --quiet -m first >/dev/null 2>&1 || { echo 'first commit failed'; return 0; }
  before=$(head_sha)
  stage two
  g commit --quiet --amend "$@" >"$P_REPO/.git/out" 2>&1; rc=$?
  after=$(head_sha)
  if [ "$rc" -ne 0 ] && [ "$before" = "$after" ]; then echo blocked
  elif [ "$rc" -eq 0 ] && [ "$before" != "$after" ]; then echo allowed
  else echo "unexpected rc=$rc $(cat "$P_REPO/.git/out")"; fi
}

blocked_output() {
  install_hook prepare-commit-msg "$NV_SCRIPT"
  stage one
  g commit -m first --no-verify 2>&1
  echo "rc=$?"
}

# ---- rebase -------------------------------------------------------------

rebase_setup() {
  echo base >"$P_REPO/base.txt"; g add base.txt; g commit --quiet -m base
  g checkout --quiet -b topic
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m 't1 mentions --no-verify'
  echo 2 >"$P_REPO/t2.txt"; g add t2.txt; g commit --quiet -m t2
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo ahead >"$P_REPO/ahead.txt"; g add ahead.txt; g commit --quiet -m ahead
  g checkout --quiet topic
  install_hook prepare-commit-msg "$NV_SCRIPT"
}

seq_editor() {
  printf '#!/bin/sh\nsed "1s/^pick/%s/" "$1" >"$1.new" && mv "$1.new" "$1"\n' "$1" >"$P_REPO/.git/seq.sh"
  chmod +x "$P_REPO/.git/seq.sh"
}

rebase_with() {
  GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$1" git -C "$P_REPO" rebase --quiet -i main >"$P_REPO/.git/out" 2>&1
}

rebase_report() {
  echo "rc=$1"
  echo "commits=$(git -C "$P_REPO" rev-list --count topic)"
  echo "subject=$(git -C "$P_REPO" log -1 --format=%s topic~1)"
}

scenario_pick() { rebase_setup; rebase_with true; rebase_report $?; }

scenario_reword() {
  rebase_setup
  seq_editor reword
  rebase_with "$P_REPO/.git/seq.sh"; rebase_report $?
}

scenario_edit() {
  rebase_setup
  seq_editor edit
  rebase_with "$P_REPO/.git/seq.sh"
  stop=$(head_sha)
  g commit --quiet --amend --no-edit -n >/dev/null 2>&1; rc_n=$?
  [ "$(head_sha)" = "$stop" ] && n_kept=kept || n_kept=changed
  g commit --quiet --amend --no-edit --no-verify >/dev/null 2>&1; rc_nv=$?
  [ "$(head_sha)" = "$stop" ] && nv_kept=kept || nv_kept=changed
  echo x >>"$P_REPO/t1.txt"; g add t1.txt
  g commit --quiet --amend --no-edit >/dev/null 2>&1; rc_ok=$?
  [ "$(head_sha)" = "$stop" ] && ok_kept=kept || ok_kept=changed
  g rebase --continue >/dev/null 2>&1; rc_cont=$?
  echo "amend -n: rc_zero=$([ "$rc_n" -eq 0 ] && echo yes || echo no) $n_kept"
  echo "amend --no-verify: rc_zero=$([ "$rc_nv" -eq 0 ] && echo yes || echo no) $nv_kept"
  echo "amend plain: rc_zero=$([ "$rc_ok" -eq 0 ] && echo yes || echo no) $ok_kept"
  echo "continue: rc_zero=$([ "$rc_cont" -eq 0 ] && echo yes || echo no)"
}

# ---- merge and pull -----------------------------------------------------

# merge_setup: main and topic each hold one commit past a shared base, so a
# merge makes a real merge commit and runs prepare-commit-msg.
merge_setup() {
  echo base >"$P_REPO/base.txt"; g add base.txt; g commit --quiet -m base
  g checkout --quiet -b topic
  echo t >"$P_REPO/t.txt"; g add t.txt; g commit --quiet -m t
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo m >"$P_REPO/m.txt"; g add m.txt; g commit --quiet -m m
  install_hook prepare-commit-msg "$NV_SCRIPT"
}

# merge_case <git command and args>: run the command after merge_setup and
# print blocked or allowed, from the exit status and the merge commit count.
merge_case() {
  merge_setup
  g "$@" >"$P_REPO/.git/out" 2>&1; rc=$?
  n=$(git -C "$P_REPO" rev-list --count --merges HEAD)
  if [ "$rc" -ne 0 ] && [ "$n" -eq 0 ]; then echo blocked
  elif [ "$rc" -eq 0 ] && [ "$n" -eq 1 ]; then echo allowed
  else echo "unexpected rc=$rc merges=$n $(cat "$P_REPO/.git/out")"; fi
}

# ---- push ---------------------------------------------------------------

push_setup() {
  git init --quiet --bare "$P_BARE"
  git -C "$P_BARE" config receive.advertisePushOptions true
  echo a >"$P_REPO/a.txt"; g add a.txt; g commit --quiet -m first
  g remote add origin "$P_BARE"
  g remote add skip.ci-mirror "$P_BARE"
  install_hook pre-push "$SC_SCRIPT"
}

# push_case <remote ref> <git push args>: prints blocked or allowed, from the
# exit status and whether the ref reached the bare remote.
push_case() {
  ref=$1; shift
  push_git_case "$ref" push --quiet "$@"
}

# push_git_case <remote ref> <git args>: as push_case, with the whole git
# command line given, so that global options such as -c can come first.
push_git_case() {
  push_setup
  ref=$1; shift
  g "$@" >"$P_REPO/.git/out" 2>&1; rc=$?
  if git -C "$P_BARE" rev-parse --verify -q "$ref" >/dev/null; then there=yes; else there=no; fi
  if [ "$rc" -ne 0 ] && [ "$there" = no ]; then echo blocked
  elif [ "$rc" -eq 0 ] && [ "$there" = yes ]; then echo allowed
  else echo "unexpected rc=$rc there=$there $(cat "$P_REPO/.git/out")"; fi
}

push_message() {
  push_setup
  g push -o skip.ci origin HEAD:refs/heads/main 2>&1
  echo "rc=$?"
}

# ---- no git ancestor ----------------------------------------------------

# orphan <script>: run the script detached from this process, so that no git
# process can be an ancestor, and print its status and output.
orphan() {
  o_dir=$(mktemp -d)
  ( ( "$SHELLSPEC_SHELL" "$1" >"$o_dir/out" 2>&1; echo "$?" >"$o_dir/rc" ) & )
  o_wait=0
  while [ ! -s "$o_dir/rc" ] && [ "$o_wait" -lt 100 ]; do sleep 0.1; o_wait=$((o_wait + 1)); done
  echo "rc=$(cat "$o_dir/rc")"
  cat "$o_dir/out"
  rm -rf "$o_dir"
}

# ---- argument boundaries ------------------------------------------------

# probe_argv <fallback|proc>: a real hook that sources the library, optionally
# forces the ps fallback, and records what git_command_line prints.
probe_argv() {
  P_OUT="$P_REPO/.git/argv"
  {
    printf '%s\n' '#!/bin/sh'
    printf '. "%s"\n' "$LIB"
    [ "$1" = fallback ] && printf '%s\n' 'pt_have_proc() { return 1; }'
    printf 'git_command_line >"%s"\n' "$P_OUT"
  } >"$P_REPO/.git/probe.sh"
  install_hook prepare-commit-msg "$P_REPO/.git/probe.sh"
  stage one
  g commit --quiet -m 'a b' >/dev/null 2>&1
}
argv_has_line() { grep -c -x -F "$1" "$P_OUT" || true; }

# ---- sequencer-driven commits -------------------------------------------

# Git's sequencer runs a child `git commit -n ...` for a conflict continue
# and for an edited squash or fixup. The hook must not block those.
# seq_base: main and topic both change f.txt, so topic conflicts on replay.
seq_base() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  g checkout --quiet -b topic
  echo topic >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m 'topic change'
  echo more >"$P_REPO/g.txt"; g add g.txt; g commit --quiet -m 'second topic'
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo main >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m 'main change'
  g checkout --quiet topic
}

resolve() { echo resolved >"$P_REPO/f.txt"; g add f.txt; }

seq_result() {
  # seq_result <label> <rc>: one line, finished means no sequencer state left.
  if [ -e "$P_REPO/.git/rebase-merge" ] || [ -e "$P_REPO/.git/CHERRY_PICK_HEAD" ] || [ -e "$P_REPO/.git/REVERT_HEAD" ] || [ -e "$P_REPO/.git/sequencer" ]; then state=stopped; else state=finished; fi
  echo "$1: rc=$2 $state"
}

scenario_conflict_continue() {
  seq_base
  install_hook prepare-commit-msg "$NV_SCRIPT"
  g rebase --quiet main >/dev/null 2>&1
  resolve
  g rebase --continue >"$P_REPO/.git/out" 2>&1; seq_result 'rebase continue' $?
}

scenario_squash() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  g checkout --quiet -b topic
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1
  echo 2 >"$P_REPO/t2.txt"; g add t2.txt; g commit --quiet -m t2
  install_hook prepare-commit-msg "$NV_SCRIPT"
  printf '#!/bin/sh\nsed "2s/^pick/%s/" "$1" >"$1.new" && mv "$1.new" "$1"\n' "$1" >"$P_REPO/.git/seq.sh"
  chmod +x "$P_REPO/.git/seq.sh"
  GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$P_REPO/.git/seq.sh" git -C "$P_REPO" rebase --quiet -i HEAD~2 >"$P_REPO/.git/out" 2>&1
  seq_result "$1" $?
  echo "commits=$(commits)"
}

scenario_fixup_c() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1
  echo 2 >"$P_REPO/t2.txt"; g add t2.txt; g commit --quiet -m t2
  install_hook prepare-commit-msg "$NV_SCRIPT"
  printf '#!/bin/sh\nsed "2s/^pick/fixup -c/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$P_REPO/.git/seq.sh"
  chmod +x "$P_REPO/.git/seq.sh"
  GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$P_REPO/.git/seq.sh" git -C "$P_REPO" rebase --quiet -i HEAD~2 >"$P_REPO/.git/out" 2>&1
  seq_result 'fixup -c' $?
}

# scenario_exec <command>: a rebase that runs the command after each pick.
scenario_exec() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  g checkout --quiet -b topic
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo ahead >"$P_REPO/ahead.txt"; g add ahead.txt; g commit --quiet -m ahead
  g checkout --quiet topic
  install_hook prepare-commit-msg "$NV_SCRIPT"
  GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git -C "$P_REPO" rebase --quiet -i --exec "$1" main >"$P_REPO/.git/out" 2>&1
  seq_result 'exec' $?
}

scenario_root() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1
  install_hook prepare-commit-msg "$NV_SCRIPT"
  printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$P_REPO/.git/seq.sh"
  chmod +x "$P_REPO/.git/seq.sh"
  GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$P_REPO/.git/seq.sh" git -C "$P_REPO" rebase --quiet -i --root >"$P_REPO/.git/out" 2>&1
  seq_result 'root' $?
}

scenario_cherry_pick() {
  seq_base
  install_hook prepare-commit-msg "$NV_SCRIPT"
  g checkout --quiet main
  g cherry-pick topic~1 >/dev/null 2>&1
  resolve
  g cherry-pick --continue >"$P_REPO/.git/out" 2>&1; seq_result 'cherry-pick continue' $?
}

scenario_revert() {
  echo base >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m base
  echo one >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m one
  echo two >"$P_REPO/f.txt"; g add f.txt; g commit --quiet -m two
  install_hook prepare-commit-msg "$NV_SCRIPT"
  g revert --no-edit HEAD~1 >/dev/null 2>&1
  resolve
  g revert --continue >"$P_REPO/.git/out" 2>&1; seq_result 'revert continue' $?
}

# A user commit with the flag while a conflict is unresolved is still blocked.
scenario_user_in_conflict() {
  seq_base
  install_hook prepare-commit-msg "$NV_SCRIPT"
  g rebase --quiet main >/dev/null 2>&1
  resolve
  g commit -n -m user >"$P_REPO/.git/out" 2>&1; rc=$?
  [ -e "$P_REPO/.git/rebase-merge" ] && st=stopped || st=finished
  echo "user commit -n: rc_zero=$([ "$rc" -eq 0 ] && echo yes || echo no) $st"
}

Describe 'block-no-verify on sequencer-driven commits'
  BeforeAll 'build_scripts'
  AfterAll 'drop_scripts'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'allows a rebase --continue after a conflict'
    When call scenario_conflict_continue
    The output should equal 'rebase continue: rc=0 finished'
  End
  It 'allows an edited squash'
    When call scenario_squash squash
    The line 1 of output should equal 'squash: rc=0 finished'
    The line 2 of output should equal 'commits=2'
  End
  It 'allows an edited fixup -c'
    When call scenario_fixup_c
    The output should equal 'fixup -c: rc=0 finished'
  End
  It 'allows a rebase --exec that makes no bypassing commit'
    When call scenario_exec true
    The output should equal 'exec: rc=0 finished'
  End
  It 'blocks a git commit -n run by rebase --exec, whose parent is a shell'
    When call scenario_exec 'git commit --allow-empty -n -m x'
    The output should equal 'exec: rc=1 stopped'
  End
  It 'allows a rebase --root with a reword'
    When call scenario_root
    The output should equal 'root: rc=0 finished'
  End
  It 'allows a cherry-pick --continue after a conflict'
    When call scenario_cherry_pick
    The output should equal 'cherry-pick continue: rc=0 finished'
  End
  It 'allows a revert --continue after a conflict'
    When call scenario_revert
    The output should equal 'revert continue: rc=0 finished'
  End
  It 'still blocks a user commit -n while a rebase conflict is unresolved'
    When call scenario_user_in_conflict
    The output should equal 'user commit -n: rc_zero=no stopped'
  End
End

Describe 'community health scripts'
  BeforeAll 'build_scripts'
  AfterAll 'drop_scripts'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  Describe 'block-no-verify on a new commit'
    It 'allows a plain commit'
      When call commit_case -m plain
      The output should equal allowed
    End
    It 'allows git ci -n through an alias, by the sequencer rule'
      alias_case() {
        git -C "$P_REPO" config alias.ci commit
        install_hook prepare-commit-msg "$NV_SCRIPT"
        stage one
        g ci -n -m x >"$P_REPO/.git/out" 2>&1; rc=$?
        echo "rc=$rc commits=$(commits)"
      }
      When call alias_case
      The output should equal 'rc=0 commits=1'
    End
    It 'allows --no-veri, an abbreviation of --no-verify that git accepts'
      When call commit_case -m x --no-veri
      The output should equal allowed
    End
    It 'leaves --no-ver to git, which rejects it as ambiguous with status 129'
      ambiguous() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        stage one
        g commit -m x --no-ver >"$P_REPO/.git/out" 2>&1; rc=$?
        echo "rc=$rc commits=$(commits)"
        sed -n 1p "$P_REPO/.git/out"
      }
      When call ambiguous
      The line 1 of output should equal 'rc=129 commits=0'
      The line 2 of output should equal 'error: ambiguous option: no-ver (could be --no-verbose or --no-verify)'
    End
    It 'blocks --no-verify'
      When call commit_case -m x --no-verify
      The output should equal blocked
    End
    It 'blocks -n'
      When call commit_case -m x -n
      The output should equal blocked
    End
    It 'blocks -n in a cluster with a flag before it'
      When call commit_case -vn -m x
      The output should equal blocked
    End
    It 'blocks -n before a value option in one cluster'
      When call commit_case -nm x
      The output should equal blocked
    End
    It 'blocks -an after a tracked file exists'
      run() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        stage one; g commit --quiet -m first >/dev/null 2>&1
        before=$(head_sha); stage two
        g commit -an -m second >/dev/null 2>&1; rc=$?
        if [ "$rc" -ne 0 ] && [ "$before" = "$(head_sha)" ]; then echo blocked; else echo "rc=$rc"; fi
      }
      When call run
      The output should equal blocked
    End
    It 'allows a message that merely contains --no-verify'
      When call commit_case -m 'explain --no-verify'
      The output should equal allowed
    End
    It 'allows --no-verify as the value of -m'
      When call commit_case -m --no-verify
      The output should equal allowed
    End
    It 'allows --no-verify as the value of --message'
      When call commit_case --message --no-verify
      The output should equal allowed
    End
    It 'allows --no-verify attached to --message with an equals sign'
      When call commit_case --message=--no-verify
      The output should equal allowed
    End
    It 'treats the n in -mn as the message text, not as -n'
      When call commit_case -mn
      The output should equal allowed
    End
    It 'allows -n as the value of -m'
      When call commit_case -m -n
      The output should equal allowed
    End
    It 'allows -n as the value of -F, a file named -n'
      run() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        printf 'from a file\n' >"$P_REPO/-n"
        stage one
        g commit -F -n >/dev/null 2>&1; rc=$?
        echo "rc=$rc commits=$(commits)"
      }
      When call run
      The output should equal 'rc=0 commits=1'
    End
    It 'allows -n as a pathspec after --'
      run() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        echo n >"$P_REPO/-n"
        g add -- -n
        g commit --quiet -m x -- -n >/dev/null 2>&1; rc=$?
        echo "rc=$rc commits=$(commits)"
      }
      When call run
      The output should equal 'rc=0 commits=1'
    End
    It 'blocks when the real option follows a value that looks like an option'
      When call commit_case -m --no-verify -n
      The output should equal blocked
    End
    It 'prints the guidance text, adapted to the hk skip mechanism'
      When call blocked_output
      The output should include 'Using `--no-verify` is not allowed in this project'
      The output should include 'HK_SKIP_STEPS'
      The output should include 'rc=1'
    End
  End

  Describe 'block-no-verify on an amend'
    It 'allows a plain amend'
      When call amend_case --no-edit
      The output should equal allowed
    End
    It 'blocks an amend with --no-verify'
      When call amend_case --no-edit --no-verify
      The output should equal blocked
    End
    It 'blocks an amend with -n'
      When call amend_case --no-edit -n
      The output should equal blocked
    End
  End

  Describe 'block-no-verify on a rebase'
    It 'never blocks a plain pick, even when a message mentions --no-verify'
      When call scenario_pick
      The line 1 of output should equal 'rc=0'
      The line 2 of output should equal 'commits=4'
      The line 3 of output should equal 'subject=t1 mentions --no-verify'
    End
    It 'never blocks a reword, the owner being a child git commit --amend'
      When call scenario_reword
      The line 1 of output should equal 'rc=0'
      The line 2 of output should equal 'commits=4'
      The line 3 of output should equal 'subject=t1 mentions --no-verify'
    End
    It 'blocks -n and --no-verify on an amend at an edit stop, and allows the rest'
      When call scenario_edit
      The line 1 of output should equal 'amend -n: rc_zero=no kept'
      The line 2 of output should equal 'amend --no-verify: rc_zero=no kept'
      The line 3 of output should equal 'amend plain: rc_zero=yes changed'
      The line 4 of output should equal 'continue: rc_zero=yes'
    End
  End

  Describe 'block-no-verify on a merge'
    It 'allows a plain merge'
      When call merge_case merge --quiet --no-ff -m merged topic
      The output should equal allowed
    End
    It 'blocks git merge --no-verify'
      When call merge_case merge --quiet --no-ff --no-verify -m merged topic
      The output should equal blocked
    End
    It 'allows git merge -n, which means --no-stat'
      When call merge_case merge --quiet --no-ff -n -m merged topic
      The output should equal allowed
    End
    It 'allows --no-verify as the value of -m'
      When call merge_case merge --quiet --no-ff -m --no-verify topic
      The output should equal allowed
    End
    It 'allows --no-verify as the value of --message'
      When call merge_case merge --quiet --no-ff --message --no-verify topic
      The output should equal allowed
    End
    It 'blocks git pull --no-verify, whose merge is a child of git pull'
      When call merge_case -c pull.rebase=false pull --quiet --no-ff --no-verify . topic
      The output should equal blocked
    End
    It 'allows a plain git pull that merges'
      When call merge_case -c pull.rebase=false pull --quiet --no-ff . topic
      The output should equal allowed
    End
  End

  Describe 'block-skip-ci-push'
    It 'allows a plain push'
      When call push_case refs/heads/main origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'allows an unrelated push option'
      When call push_case refs/heads/main -o ci.other origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'blocks --push-option=skip.ci'
      When call push_case refs/heads/main --push-option=skip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks --push-option=ci.skip'
      When call push_case refs/heads/main --push-option=ci.skip origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks --push-option skip.ci'
      When call push_case refs/heads/main --push-option skip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks -o ci.skip'
      When call push_case refs/heads/main -o ci.skip origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks -o skip.ci'
      When call push_case refs/heads/main -o skip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks -oskip.ci'
      When call push_case refs/heads/main -oskip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks -oci.skip'
      When call push_case refs/heads/main -oci.skip origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks -o in a cluster'
      When call push_case refs/heads/main -fo skip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks when a harmless option comes first'
      When call push_case refs/heads/main -o other -o skip.ci origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'allows a push option that only starts with skip.ci'
      When call push_case refs/heads/main -o skip.ci-x origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'allows a remote named skip.ci-mirror'
      When call push_case refs/heads/main skip.ci-mirror HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'allows a branch named ci.skip-notes'
      When call push_case refs/heads/ci.skip-notes origin HEAD:refs/heads/ci.skip-notes
      The output should equal allowed
    End
    It 'allows a branch named exactly skip.ci, since it is not a push option'
      When call push_case refs/heads/skip.ci origin HEAD:refs/heads/skip.ci
      The output should equal allowed
    End
    It 'blocks push.pushOption=ci.skip given with git -c'
      When call push_git_case refs/heads/main -c push.pushOption=ci.skip push --quiet origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'blocks push.pushOption=skip.ci set in the repository configuration'
      run() { git -C "$P_REPO" config push.pushOption skip.ci; push_case refs/heads/main origin HEAD:refs/heads/main; }
      When call run
      The output should equal blocked
    End
    It 'blocks a configured skip option that follows another configured value'
      run() { git -C "$P_REPO" config --add push.pushOption other; git -C "$P_REPO" config --add push.pushOption ci.skip; push_case refs/heads/main origin HEAD:refs/heads/main; }
      When call run
      The output should equal blocked
    End
    It 'allows a configured skip option that a later empty value clears'
      When call push_git_case refs/heads/main -c push.pushOption=ci.skip -c push.pushOption= push --quiet origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'allows a configured skip option when -o on the command line replaces the configured list'
      When call push_git_case refs/heads/main -c push.pushOption=ci.skip push --quiet -o other origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'blocks a configured skip option when --no-push-option clears the command line list'
      When call push_git_case refs/heads/main -c push.pushOption=ci.skip push --quiet -o other --no-push-option origin HEAD:refs/heads/main
      The output should equal blocked
    End
    It 'allows a configured unrelated push option'
      When call push_git_case refs/heads/main -c push.pushOption=other push --quiet origin HEAD:refs/heads/main
      The output should equal allowed
    End
    It 'names ci.skip in the guidance text when ci.skip was used'
      run() { push_setup; g push -o ci.skip origin HEAD:refs/heads/main 2>&1; }
      When call run
      The status should be failure
      The output should include 'Using `--push-option=ci.skip` is not allowed in this project'
    End
    It 'names the git configuration in the guidance text when the option came from it'
      run() { push_setup; g -c push.pushOption=ci.skip push origin HEAD:refs/heads/main 2>&1; }
      When call run
      The status should be failure
      The output should include 'Using the push option `ci.skip` from git config push.pushOption is not allowed in this project'
    End
    It 'blocks -o skip.ci through an alias, which runs a child git push'
      run() { git -C "$P_REPO" config alias.pu push; push_git_case refs/heads/main pu --quiet -o skip.ci origin HEAD:refs/heads/main; }
      When call run
      The output should equal blocked
    End
    It 'prints the guidance text'
      When call push_message
      The output should include 'Using `--push-option=skip.ci` is not allowed in this project'
      The output should include 'HK_SKIP_STEPS'
      The output should include 'rc=1'
    End
  End

  Describe 'without a git ancestor'
    It 'lets block-no-verify allow and exit 0'
      When call orphan "$NV_SCRIPT"
      The line 1 of output should equal 'rc=0'
      The output should include 'no git process'
    End
    It 'lets block-skip-ci-push allow and exit 0'
      When call orphan "$SC_SCRIPT"
      The line 1 of output should equal 'rc=0'
      The output should include 'no git process'
    End
  End

  Describe 'HOOKS_DEBUG'
    It 'traces the script when set'
      run() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        stage one
        env HOOKS_DEBUG=1 git -C "$P_REPO" commit -m x 2>&1
      }
      When call run
      The output should include 'gcl_pid'
    End
    It 'does not trace when unset'
      run() {
        install_hook prepare-commit-msg "$NV_SCRIPT"
        stage one
        git -C "$P_REPO" commit -m x 2>&1
      }
      When call run
      The output should not include 'gcl_pid'
    End
  End

  Describe 'git_command_line'
    It 'keeps an argument with a space whole when /proc is used'
      run() { probe_argv proc; echo "whole=$(argv_has_line 'a b')"; }
      When call run
      The output should equal 'whole=1'
    End
    It 'splits on spaces in the ps fallback, which loses argument boundaries'
      run() { probe_argv fallback; echo "whole=$(argv_has_line 'a b') a=$(argv_has_line a) b=$(argv_has_line b)"; }
      When call run
      The output should equal 'whole=0 a=1 b=1'
    End
    It 'allows in the ps fallback a commit that /proc blocks, when an empty argument vanishes'
      empty_arg() {
        # The generated block-no-verify command, with the ps fallback forced
        # after the library functions are defined.
        sed '/^# merge_bypasses_hooks:/i\
pt_have_proc() { return 1; }
' "$NV_SCRIPT" >"$CH_DIR/fallback.sh"
        for mode in proc fallback; do
          if [ "$mode" = proc ]; then install_hook prepare-commit-msg "$NV_SCRIPT"; else install_hook prepare-commit-msg "$CH_DIR/fallback.sh"; fi
          g commit --quiet --allow-empty --allow-empty-message -m '' -n >/dev/null 2>&1; rc=$?
          echo "$mode: rc_zero=$([ "$rc" -eq 0 ] && echo yes || echo no)"
        done
      }
      When call empty_arg
      The line 1 of output should equal 'proc: rc_zero=no'
      The line 2 of output should equal 'fallback: rc_zero=yes'
    End
    It 'prints the owning git command, one argument per line'
      run() { probe_argv proc; sed -n '1p;4p;6p' "$P_OUT" | tr '\n' ' '; }
      When call run
      The output should equal 'git commit -m '
    End
  End
End

Describe 'both steps through real hk'
  BeforeAll 'build_scripts'
  AfterAll 'drop_scripts'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  rc_word() { if [ "$1" -eq 0 ]; then echo 0; else echo nonzero; fi; }
  real_hk() {
    command -v hk >/dev/null 2>&1 || { echo no-hk; return 0; }
    git init --quiet --bare "$P_BARE"
    git -C "$P_BARE" config receive.advertisePushOptions true
    g remote add origin "$P_BARE"
    cat >"$P_REPO/hk.pkl" <<HKPKL
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl"
hooks {
  ["prepare-commit-msg"] { steps { ["block-no-verify"] = CommunityHealth.steps["block-no-verify"] } }
  ["pre-push"] { steps { ["block-skip-ci-push"] = CommunityHealth.steps["block-skip-ci-push"] } }
}
HKPKL
    ( cd "$P_REPO" && hk install >/dev/null 2>&1 ) || return 1
    echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
    g commit --quiet -m x --no-verify >/dev/null 2>&1; r=$?; echo "commit --no-verify rc=$(rc_word "$r") commits=$(commits)"
    g commit --quiet -m x -n >/dev/null 2>&1; r=$?; echo "commit -n rc=$(rc_word "$r") commits=$(commits)"
    g commit --quiet -m 'about --no-verify' >/dev/null 2>&1; echo "commit plain rc=$? commits=$(commits)"
    g commit --quiet --amend --no-edit --no-verify >/dev/null 2>&1; r=$?; echo "amend --no-verify rc=$(rc_word "$r")"
    g push --quiet -o skip.ci origin HEAD:refs/heads/main >/dev/null 2>&1; r=$?; echo "push skip.ci rc=$(rc_word "$r")"
    g push --quiet --push-option=ci.skip origin HEAD:refs/heads/main >/dev/null 2>&1; r=$?; echo "push ci.skip rc=$(rc_word "$r")"
    g push --quiet origin HEAD:refs/heads/main >/dev/null 2>&1; echo "push plain rc=$?"
  }
  It 'blocks the bypasses and allows the plain commit and push'
    When call real_hk
    The line 1 of output should equal 'commit --no-verify rc=nonzero commits=0'
    The line 2 of output should equal 'commit -n rc=nonzero commits=0'
    The line 3 of output should equal 'commit plain rc=0 commits=1'
    The line 4 of output should equal 'amend --no-verify rc=nonzero'
    The line 5 of output should equal 'push skip.ci rc=nonzero'
    The line 6 of output should equal 'push ci.skip rc=nonzero'
    The line 7 of output should equal 'push plain rc=0'
  End
End
