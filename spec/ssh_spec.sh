# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks and the generated hook scripts need literal single-quoted code.
# SC2034: the script paths are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# Specs for the ssh-agent signing key scripts. A fake ssh-add, first on PATH,
# keeps a list of loaded keys and records every call. HOME is a temporary
# directory whose name contains a space and holds a fake key pair. Real git
# decides when each hook fires, as recorded in docs/reference/hk-behaviour.md: a new
# commit and an amend fire both hooks, a rebase reword fires both, a rebase
# pick fires only post-commit, and an edit stop followed by an amend fires
# both.

ADD_SCRIPT="$SHELLSPEC_PROJECT_ROOT/src/scripts/add-ssh-signing-key.sh"
REMOVE_SCRIPT="$SHELLSPEC_PROJECT_ROOT/src/scripts/remove-ssh-signing-key.sh"

KEY_BLOB='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeKeyForHkHooksTestsOnly0000000000'

# install_hook <name> <script>: a real git hook that runs the script with the
# shell that runs the spec.
install_hook() {
  {
    printf '%s\n' '#!/bin/sh'
    printf '"%s" "%s" "$@"\n' "$SHELLSPEC_SHELL" "$2"
  } >"$P_REPO/.git/hooks/$1"
  chmod +x "$P_REPO/.git/hooks/$1"
}

# prepare: a throwaway repository, a HOME with a space and a fake key pair, a
# fake ssh-add, a fake uname, and real commit-msg and post-commit hooks.
prepare() {
  P_ROOT=$(mktemp -d)
  P_REPO=$(new_repo)
  P_HOME="$P_ROOT/home dir"
  mkdir -p "$P_HOME/.ssh" "$P_ROOT/bin"
  printf 'fake private key\n' >"$P_HOME/.ssh/id_ed25519"
  printf '%s test@example.invalid\n' "$KEY_BLOB" >"$P_HOME/.ssh/id_ed25519.pub"
  : >"$P_ROOT/loaded"
  : >"$P_ROOT/calls"
  printf 'Linux\n' >"$P_ROOT/uname"
  {
    printf '%s\n' '#!/bin/sh'
    printf 'cat "%s/uname"\n' "$P_ROOT"
  } >"$P_ROOT/bin/uname"
  {
    printf '%s\n' '#!/bin/sh'
    printf 'root="%s"\n' "$P_ROOT"
    cat <<'FAKE'
if [ "$1" = "-L" ]; then
  if [ -s "$root/loaded" ]; then cat "$root/loaded"; exit 0; fi
  echo "The agent has no identities." >&2
  exit 1
fi
line=ssh-add
for a in "$@"; do line="$line [$a]"; done
printf '%s\n' "$line" >>"$root/calls"
for a in "$@"; do last=$a; done
case $1 in
  -d) : >"$root/loaded" ;;
  *) cat "$last.pub" >>"$root/loaded" ;;
esac
FAKE
  } >"$P_ROOT/bin/ssh-add"
  chmod +x "$P_ROOT/bin/ssh-add" "$P_ROOT/bin/uname"
  P_PATH="$P_ROOT/bin:$PATH"
  install_hook commit-msg "$ADD_SCRIPT"
  install_hook post-commit "$REMOVE_SCRIPT"
}

cleanup() { rm -rf "$P_ROOT" "$P_REPO"; }

set_key() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" config user.signingKey "$1"; }
use_ssh_key() { set_key "$KEY_BLOB"; }
load_key() { cat "$P_HOME/.ssh/id_ed25519.pub" >"$P_ROOT/loaded"; }

# env_run <command...>: run in the repository with the fake HOME and PATH.
env_run() {
  (cd "$P_REPO" && HOME="$P_HOME" PATH="$P_PATH" "$@")
}

# g <git args>: git in the repository with the fake HOME and PATH, nothing waits.
g() {
  HOME="$P_HOME" PATH="$P_PATH" GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git -C "$P_REPO" "$@"
}

run_add() { env_run run_hook "$ADD_SCRIPT"; }
run_remove() { env_run run_hook "$REMOVE_SCRIPT"; }

# calls: every recorded ssh-add call with HOME shown as a tilde, one per line.
calls() {
  while IFS= read -r l; do
    case $l in *"$P_HOME"*) l="${l%%"$P_HOME"*}~${l#*"$P_HOME"}" ;; esac
    printf '%s\n' "$l"
  done <"$P_ROOT/calls"
  return 0
}

ncalls() { wc -l <"$P_ROOT/calls" | tr -d ' '; }

# empty_arg_calls: how many recorded calls carry an empty argument.
empty_arg_calls() { grep -c -F '[]' "$P_ROOT/calls" || true; }

ADD_CALL='ssh-add [-q] [~/.ssh/id_ed25519]'
DEL_CALL='ssh-add [-d] [~/.ssh/id_ed25519]'

# The scenarios print the recorded calls, then a count of calls with an empty
# argument, so every scenario also proves that none exists.
report() { calls; echo "empty=$(empty_arg_calls)"; }

# run_then_count <command...>: run, then print the number of calls recorded.
run_then_count() {
  "$@"; rc=$?
  echo "calls=$(ncalls)"
  return "$rc"
}

scenario_commit() {
  use_ssh_key
  echo a >"$P_REPO/a.txt"
  g add a.txt
  g commit --quiet -m first
  report
}

scenario_amend() {
  use_ssh_key
  echo a >"$P_REPO/a.txt"
  g add a.txt
  g commit --quiet -m first
  g commit --quiet --amend --no-edit
  report
}

rebase_setup() {
  echo base >"$P_REPO/base.txt"
  g add base.txt
  g commit --quiet --no-verify -m base
  g checkout --quiet -b topic
  echo 1 >"$P_REPO/t1.txt"; g add t1.txt; g commit --quiet --no-verify -m t1
  echo 2 >"$P_REPO/t2.txt"; g add t2.txt; g commit --quiet --no-verify -m t2
  g checkout --quiet -B main "$(git -C "$P_REPO" rev-list --max-parents=0 topic)"
  echo ahead >"$P_REPO/ahead.txt"; g add ahead.txt; g commit --quiet --no-verify -m ahead
  g checkout --quiet topic
  use_ssh_key
  : >"$P_ROOT/calls"
}

seq_editor() {
  printf '#!/bin/sh\nsed "1s/^pick/%s/" "$1" >"$1.new" && mv "$1.new" "$1"\n' "$1" >"$P_ROOT/seq.sh"
  chmod +x "$P_ROOT/seq.sh"
}

rebase_with() {
  HOME="$P_HOME" PATH="$P_PATH" GIT_EDITOR=true GIT_SEQUENCE_EDITOR="$1" git -C "$P_REPO" rebase --quiet -i main >/dev/null 2>&1
}

scenario_reword() {
  rebase_setup
  seq_editor reword
  rebase_with "$P_ROOT/seq.sh"
  report
}

scenario_pick() {
  rebase_setup
  rebase_with true
  report
}

scenario_edit() {
  rebase_setup
  seq_editor edit
  rebase_with "$P_ROOT/seq.sh"
  echo "calls after stop=$(ncalls)"
  g commit --quiet --amend --no-edit
  HOME="$P_HOME" PATH="$P_PATH" GIT_EDITOR=true git -C "$P_REPO" rebase --continue >/dev/null 2>&1
  report
}

# Unmatched key, shell metacharacters, and so on, shared by both scripts.
metachar_key() {
  set_key 'ssh-ed25519 $(touch PWNED) `touch PWNED2` ; touch PWNED3'
  "$1"; rc=$?
  for f in PWNED PWNED2 PWNED3; do
    if [ -e "$P_REPO/$f" ] || [ -e "$P_HOME/$f" ] || [ -e "$f" ]; then echo "injected $f"; fi
  done
  echo "calls=$(ncalls)"
  return "$rc"
}

Describe 'add-ssh-signing-key.sh'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'exits 0 with a message and no ssh-add call when user.signingKey is unset'
    When call run_then_count run_add
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'user.signingKey is not set'
  End

  It 'exits 0 with a message and no ssh-add call for a GPG key id'
    run() { set_key 0123456789ABCDEF; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'not an SSH public key'
  End

  It 'exits 0 with a message and no ssh-add call for an SSH key with no file'
    run() { set_key 'ssh-ed25519 AAAAnotonthisdisk'; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'no public key file'
  End

  It 'exits 0 with a message when ~/.ssh does not exist'
    run() { use_ssh_key; rm -rf "$P_HOME/.ssh"; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'no public key file'
  End

  It 'adds a matching key once with ssh-add -q and the private file, HOME holding a space'
    run() { use_ssh_key; run_add; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal 'empty=0'
  End

  It 'matches a key given with its comment as well as one given without it'
    run() { set_key "$(cat "$P_HOME/.ssh/id_ed25519.pub")"; run_add; report; }
    When call run
    The line 1 of output should equal "$ADD_CALL"
  End

  It 'does nothing when the key is already loaded'
    run() { use_ssh_key; load_key; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
  End

  It 'does not add a key twice across two runs'
    run() { use_ssh_key; run_add; run_add; report; }
    When call run
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal 'empty=0'
  End

  It 'refuses with a message and no call when two files match the key'
    run() {
      use_ssh_key
      cp "$P_HOME/.ssh/id_ed25519.pub" "$P_HOME/.ssh/copy.pub"
      run_then_count run_add
    }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'more than one'
  End

  It 'ignores files that are not public key files, such as known_hosts'
    run() {
      use_ssh_key
      printf 'example.invalid %s\n' "$KEY_BLOB" >"$P_HOME/.ssh/known_hosts"
      run_add; report
    }
    When call run
    The line 1 of output should equal "$ADD_CALL"
  End

  It 'exits 0 with a message and no call when the private key file is missing'
    run() { use_ssh_key; rm "$P_HOME/.ssh/id_ed25519"; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'private key file'
  End

  It 'adds --apple-use-keychain on Darwin only'
    run() {
      use_ssh_key
      printf 'Darwin\n' >"$P_ROOT/uname"
      run_add
      first=$(calls)
      : >"$P_ROOT/calls"; : >"$P_ROOT/loaded"
      printf 'Linux\n' >"$P_ROOT/uname"
      run_add
      printf 'darwin: %s\nlinux: %s\n' "$first" "$(calls)"
    }
    When call run
    The line 1 of output should equal 'darwin: ssh-add [-q] [--apple-use-keychain] [~/.ssh/id_ed25519]'
    The line 2 of output should equal "linux: $ADD_CALL"
  End

  It 'treats a key with shell metacharacters as data'
    When call metachar_key run_add
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'no public key file'
  End

  It 'makes one call on a new commit, followed by one delete from post-commit'
    When call scenario_commit
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal "$DEL_CALL"
    The line 3 of output should equal 'empty=0'
    The lines of output should equal 3
  End

  It 'adds once per amend, each time followed by one delete'
    When call scenario_amend
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal "$DEL_CALL"
    The line 3 of output should equal "$ADD_CALL"
    The line 4 of output should equal "$DEL_CALL"
    The line 5 of output should equal 'empty=0'
    The lines of output should equal 5
  End

  It 'adds and deletes once for a reworded commit'
    When call scenario_reword
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal "$DEL_CALL"
    The line 3 of output should equal 'empty=0'
    The lines of output should equal 3
  End

  It 'makes no ssh-add call at all on a plain pick, since the key is not loaded'
    When call scenario_pick
    The line 1 of output should equal 'empty=0'
    The lines of output should equal 1
  End

  It 'makes no call at an edit stop, then adds and deletes on the amend'
    When call scenario_edit
    The line 1 of output should equal 'calls after stop=0'
    The line 2 of output should equal "$ADD_CALL"
    The line 3 of output should equal "$DEL_CALL"
    The line 4 of output should equal 'empty=0'
    The lines of output should equal 4
  End
End

# A second key pair outside ~/.ssh, in a directory whose name holds a space.
other_pair() {
  mkdir -p "$P_ROOT/other keys"
  printf 'fake private key\n' >"$P_ROOT/other keys/work"
  printf '%s work@example.invalid\n' "$OTHER_BLOB" >"$P_ROOT/other keys/work.pub"
}
OTHER_BLOB='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOtherKeyForHkHooksTestsOnly00000000000'

Describe 'user.signingKey forms other than the key text'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'adds the key named by a path to a .pub file under ~/.ssh'
    run() { set_key "$P_HOME/.ssh/id_ed25519.pub"; run_add; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal 'empty=0'
  End

  It 'adds the key named by a path to a .pub file outside ~/.ssh, the path holding a space'
    run() { other_pair; set_key "$P_ROOT/other keys/work.pub"; run_add; cat "$P_ROOT/calls"; }
    When call run
    The status should be success
    The output should equal "ssh-add [-q] [$P_ROOT/other keys/work]"
  End

  It 'expands a leading ~/ in a .pub path to $HOME'
    # shellcheck disable=SC2088 # the tilde is the literal value under test
    run() { set_key '~/.ssh/id_ed25519.pub'; run_add; report; }
    When call run
    The line 1 of output should equal "$ADD_CALL"
  End

  It 'adds the key given as key::<key>'
    run() { set_key "key::$KEY_BLOB test@example.invalid"; run_add; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal 'empty=0'
  End

  It 'reports a key:: value that is not an SSH public key and makes no call'
    run() { set_key 'key::not-a-key'; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'not an SSH public key'
  End

  It 'reports a .pub path that does not exist and makes no call'
    run() { set_key "$P_ROOT/missing.pub"; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'does not exist'
  End

  It 'reports a .pub path whose private key file is missing and makes no call'
    run() { other_pair; rm "$P_ROOT/other keys/work"; set_key "$P_ROOT/other keys/work.pub"; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'private key file'
  End

  It 'does nothing when the key of a .pub path is already loaded'
    run() { set_key "$P_HOME/.ssh/id_ed25519.pub"; load_key; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should be blank
  End

  It 'removes the loaded key named by a .pub path'
    run() { set_key "$P_HOME/.ssh/id_ed25519.pub"; load_key; run_remove; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$DEL_CALL"
  End

  It 'removes the loaded key given as key::<key>'
    run() { set_key "key::$KEY_BLOB"; load_key; run_remove; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$DEL_CALL"
  End

  It 'treats the key as loaded when only its comment differs from the loaded one'
    run() { set_key "$KEY_BLOB a-different-comment"; load_key; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should be blank
  End

  It 'removes the loaded key when only its comment differs from user.signingKey'
    run() { set_key "$KEY_BLOB a-different-comment"; load_key; run_remove; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$DEL_CALL"
  End

  It 'refuses a key type with no key data, so that it cannot match every key of that type'
    run() { set_key 'ssh-ed25519'; run_then_count run_add; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'not an SSH public key'
  End
End

Describe 'remove-ssh-signing-key.sh'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  It 'deletes the loaded key with ssh-add -d and the private file'
    run() { use_ssh_key; load_key; run_remove; report; }
    When call run
    The status should be success
    The line 1 of output should equal "$DEL_CALL"
    The line 2 of output should equal 'empty=0'
  End

  It 'does nothing when the key is not loaded'
    run() { use_ssh_key; run_then_count run_remove; }
    When call run
    The status should be success
    The output should equal 'calls=0'
  End

  It 'does nothing when the agent holds other keys only'
    run() {
      use_ssh_key
      echo 'ssh-ed25519 AAAAsomeotherkey other' >"$P_ROOT/loaded"
      run_then_count run_remove
    }
    When call run
    The status should be success
    The output should equal 'calls=0'
  End

  It 'does nothing when user.signingKey is unset'
    run() { load_key; run_then_count run_remove; }
    When call run
    The status should be success
    The output should equal 'calls=0'
  End

  It 'does nothing for a GPG key id'
    run() { set_key 0123456789ABCDEF; load_key; run_then_count run_remove; }
    When call run
    The status should be success
    The output should equal 'calls=0'
  End

  It 'exits 0 with a message and no call when the key is loaded but no file matches'
    run() {
      set_key 'ssh-ed25519 AAAAnotonthisdisk'
      echo 'ssh-ed25519 AAAAnotonthisdisk' >"$P_ROOT/loaded"
      run_then_count run_remove
    }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'no public key file'
  End

  It 'refuses with a message and no call when two files match the key'
    run() {
      use_ssh_key; load_key
      cp "$P_HOME/.ssh/id_ed25519.pub" "$P_HOME/.ssh/copy.pub"
      run_then_count run_remove
    }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'more than one'
  End

  It 'exits 0 with a message and no call when the private key file is missing'
    run() { use_ssh_key; load_key; rm "$P_HOME/.ssh/id_ed25519"; run_then_count run_remove; }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'private key file'
  End

  It 'treats a loaded key with shell metacharacters as data'
    run() {
      set_key 'ssh-ed25519 $(touch PWNED) `touch PWNED2` ; touch PWNED3'
      printf '%s\n' "$(git -C "$P_REPO" config user.signingKey)" >"$P_ROOT/loaded"
      metachar_key run_remove
    }
    When call run
    The status should be success
    The output should equal 'calls=0'
    The stderr should include 'no public key file'
  End
End

Describe 'generated step commands'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  pkl_check() { pkl_step_check SshSigningKey.pkl "$1"; }

  # Runs the command the way hk does: sh -o errexit -c in the repository root.
  run_check() {
    chk=$(pkl_check "$1") || return 1
    env_run run_hook -o errexit -c "$chk"
  }

  It 'add runs under -o errexit and calls ssh-add once, then remove deletes the key'
    run() {
      use_ssh_key
      run_check add-ssh-signing-key || return 1
      run_check remove-ssh-signing-key || return 1
      report
    }
    When call run
    The status should be success
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal "$DEL_CALL"
    The line 3 of output should equal 'empty=0'
  End

  It 'holds no template marker in either command'
    marker() {
      for id in add-ssh-signing-key remove-ssh-signing-key; do
        chk=$(pkl_check "$id") || return 1
        case $chk in *'{{'* | *'{%'*) echo "$id: marker" ;; *) echo "$id: clean" ;; esac
      done
    }
    When call marker
    The line 1 of output should equal 'add-ssh-signing-key: clean'
    The line 2 of output should equal 'remove-ssh-signing-key: clean'
  End
End

Describe 'both steps through real hk'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  real_hk() {
    command -v hk >/dev/null 2>&1 || { echo no-hk; return 0; }
    cat >"$P_REPO/hk.pkl" <<HKPKL
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/SshSigningKey.pkl"
hooks {
  ["commit-msg"] { steps { ["add-ssh-signing-key"] = SshSigningKey.steps["add-ssh-signing-key"] } }
  ["post-commit"] { steps { ["remove-ssh-signing-key"] = SshSigningKey.steps["remove-ssh-signing-key"] } }
}
HKPKL
    rm -f "$P_REPO/.git/hooks/commit-msg" "$P_REPO/.git/hooks/post-commit"
    use_ssh_key
    ( cd "$P_REPO" && HOME="$P_HOME" PATH="$P_PATH" hk install >/dev/null 2>&1 ) || return 1
    echo a >"$P_REPO/a.txt"; g add a.txt hk.pkl
    g commit --quiet -m first >/dev/null 2>&1 || return 1
    g commit --quiet --amend --no-edit >/dev/null 2>&1 || return 1
    report
  }
  It 'adds then deletes the key around each commit and amend'
    When call real_hk
    The line 1 of output should equal "$ADD_CALL"
    The line 2 of output should equal "$DEL_CALL"
    The line 3 of output should equal "$ADD_CALL"
    The line 4 of output should equal "$DEL_CALL"
    The line 5 of output should equal 'empty=0'
  End
End
