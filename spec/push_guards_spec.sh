# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks and the hostile test strings need literal single-quoted code.
# SC2034: the variables are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# Specs for block-protected-branch-push and block-fixup-push. The scripts
# under test are the generated step commands, as hk runs them. The ref lines
# arrive in REPO_POLICY_PACK_REFS and the settings in the other REPO_POLICY_PACK_* variables,
# as in the real step.
#
# Three layers:
#   1. The script run directly, with ref lines written by hand against a
#      throwaway repository. This covers every decision and message.
#   2. Real `git push` to a local bare repository, with git running a
#      pre-push hook that passes standard input to the script in the
#      environment variable, as hk does.
#   3. Real `git push` to a local bare repository through real hk, which
#      renders {{hook_stdin}} into the step environment.
# Pushes over SSH or HTTPS were not probed (docs/reference/hk-behaviour.md). Every push
# here goes to a bare repository under a temporary directory.

# pkl_expr <expression>: print the value of the expression in
# src/CommunityHealth.pkl. A CA bundle is used when REPO_POLICY_PACK_PKL_CA is set or
# the agent proxy bundle exists; TLS verification stays on.
pkl_expr() {
  pe_ca="${REPO_POLICY_PACK_PKL_CA:-}"
  if [ -z "$pe_ca" ] && [ -f /root/.ccr/ca-bundle.crt ]; then pe_ca=/root/.ccr/ca-bundle.crt; fi
  if [ -n "$pe_ca" ]; then
    pkl eval --ca-certificates "$pe_ca" -f plain -x "$1" "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl"
  else
    pkl eval -f plain -x "$1" "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl"
  fi
}

build_guards() {
  PG_DIR=$(mktemp -d)
  pkl_expr 'blockProtectedBranchPush(new Options.ProtectedBranchOptions {}).check' >"$PG_DIR/protected.sh" 2>"$PG_DIR/pkl.err" || true
  pkl_expr 'blockFixupPush.check' >"$PG_DIR/fixup.sh" 2>>"$PG_DIR/pkl.err" || true
  PROT="$PG_DIR/protected.sh"
  FIXUP="$PG_DIR/fixup.sh"
}
drop_guards() { rm -rf "$PG_DIR"; }

Z40=0000000000000000000000000000000000000000
Z64=0000000000000000000000000000000000000000000000000000000000000000
HOSTILE='x$(touch${IFS}PWNED)`touch${IFS}PWNED2`;a&b|c"d'"'"'e'

# g <git args>: git in the repository, with nothing waiting for an editor.
g() { require_scratch_repo "$P_REPO"; GIT_EDITOR=true git -C "$P_REPO" "$@"; }

prepare() {
  P_REPO=$(new_repo)
  P_BARE=$(mktemp -d)
  P_WORK=$(mktemp -d)
  git -C "$P_REPO" symbolic-ref HEAD refs/heads/main
}
cleanup() { rm -rf "$P_REPO" "$P_BARE" "$P_WORK"; }

# commit <subject>: an empty commit on the current branch.
commit() { g commit --quiet --allow-empty -m "$1"; }
sha() { require_scratch_repo "$P_REPO"; git -C "$P_REPO" rev-parse "$1"; }

# history: main holds C1 and C2, and side forks from C1 with SIDE, so that
# SIDE is not a descendant of C2.
history() {
  commit one; C1=$(sha HEAD)
  commit two; C2=$(sha HEAD)
  g branch side "$C1"
  g switch --quiet side
  commit diverged; SIDE=$(sha HEAD)
  g switch --quiet main
}

# ref_line <local ref> <local sha> <remote ref> <remote sha>
ref_line() { printf '%s %s %s %s\n' "$1" "$2" "$3" "$4"; }

# run_in_repo <script> with the settings in the environment: REPO_POLICY_PACK_REFS is
# $REFS, and the others default to the step defaults. Output and the status
# word follow: pass or block.
run_script() {
  rs_script=$1
  (
    cd "$P_REPO" || exit 9
    REPO_POLICY_PACK_REFS=$REFS \
      REPO_POLICY_PACK_PROTECTED="${PROTECTED-main master}" \
      REPO_POLICY_PACK_ALLOW_FORCE="${ALLOW_FORCE-false}" \
      REPO_POLICY_PACK_ALLOW_DELETE="${ALLOW_DELETE-false}" \
      "${SHELLSPEC_SHELL:?SHELLSPEC_SHELL is not set}" "$rs_script" </dev/null
  )
}

# verdict <script>: print pass or block from the exit status.
verdict() {
  run_script "$1" >"$P_WORK/out" 2>&1; rc=$?
  case $rc in
    0) echo pass ;;
    1) echo block ;;
    *) echo "unexpected rc=$rc $(cat "$P_WORK/out")" ;;
  esac
}

# said <script> <text>: print yes when the output of the script holds the text.
said() {
  run_script "$1" >"$P_WORK/out" 2>&1 || true
  if grep -F -q -e "$2" "$P_WORK/out"; then echo yes; else echo no; fi
}

# ---- block-protected-branch-push, script run directly ---------------------

Describe 'block-protected-branch-push'
  BeforeAll 'build_guards'
  AfterAll 'drop_guards'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  Describe 'the generated command'
    It 'was built'
      When call test -s "$PROT"
      The status should be success
    End
  End

  Describe 'updates'
    It 'blocks an update of a protected branch'
      run() { history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'names the protected ref and the old and new tips'
      run() {
        history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        said "$PROT" 'refs/heads/main is protected'
      }
      When call run
      The output should equal yes
    End
    It 'allows an update of an unprotected branch'
      run() { history; REFS=$(ref_line refs/heads/feature "$C2" refs/heads/feature "$C1"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'blocks the second protected name'
      run() { history; REFS=$(ref_line refs/heads/master "$C2" refs/heads/master "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'matches the remote ref, not the local one, when the source is HEAD'
      run() { history; REFS=$(ref_line HEAD "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'allows a push of a feature branch from a local branch named main'
      run() { history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/feature "$C1"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'ignores a tag that has the name of a protected branch'
      run() { history; REFS=$(ref_line refs/tags/main "$C2" refs/tags/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows an update when allowForcePush is true, since the weaker action is part of the stronger'
      run() { history; ALLOW_FORCE=true; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
  End

  Describe 'force updates'
    It 'blocks a force update and says so'
      run() {
        history; REFS=$(ref_line refs/heads/main "$SIDE" refs/heads/main "$C2")
        echo "$(verdict "$PROT") $(said "$PROT" 'may not be force-updated')"
      }
      When call run
      The output should equal 'block yes'
    End
    It 'does not call a fast-forward a force update'
      run() {
        history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        said "$PROT" 'may not be force-updated'
      }
      When call run
      The output should equal no
    End
    It 'allows a force update when allowForcePush is true'
      run() { history; ALLOW_FORCE=true; REFS=$(ref_line refs/heads/main "$SIDE" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows a force update of an unprotected branch'
      run() { history; REFS=$(ref_line refs/heads/feature "$SIDE" refs/heads/feature "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'blocks when the old tip is not in this repository, and says that it cannot rule out a force update'
      run() {
        history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main 1111111111111111111111111111111111111111)
        echo "$(verdict "$PROT") $(said "$PROT" 'not in this repository')"
      }
      When call run
      The output should equal 'block yes'
    End
    It 'treats an old tip that is not an object name as unknown, not as an option'
      run() {
        history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main --upload-pack=touch-PWNED)
        echo "$(verdict "$PROT") $(said "$PROT" 'not in this repository')"
      }
      When call run
      The output should equal 'block yes'
    End
    It 'allows an unknown old tip when allowForcePush is true'
      run() {
        history; ALLOW_FORCE=true
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main 1111111111111111111111111111111111111111)
        verdict "$PROT"
      }
      When call run
      The output should equal pass
    End
    It 'ignores any value of allowForcePush but the exact word true'
      run() { history; ALLOW_FORCE=yes; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
  End

  Describe 'deletions'
    It 'blocks a deletion, with the 40 character all-zero name'
      run() { history; REFS=$(ref_line '(delete)' "$Z40" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'blocks a deletion, with the 64 character all-zero name of a SHA-256 repository'
      run() { history; REFS=$(ref_line '(delete)' "$Z64" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'says that the branch may not be deleted'
      run() { history; REFS=$(ref_line '(delete)' "$Z40" refs/heads/main "$C2"); said "$PROT" 'may not be deleted'; }
      When call run
      The output should equal yes
    End
    It 'blocks a deletion even when allowForcePush is true'
      run() { history; ALLOW_FORCE=true; REFS=$(ref_line '(delete)' "$Z40" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'allows a deletion when allowDelete is true'
      run() { history; ALLOW_DELETE=true; REFS=$(ref_line '(delete)' "$Z40" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows a deletion when allowDelete is true, with the 64 character name'
      run() { history; ALLOW_DELETE=true; REFS=$(ref_line '(delete)' "$Z64" refs/heads/main "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'does not let allowDelete allow an update'
      run() { history; ALLOW_DELETE=true; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
    It 'allows a deletion of an unprotected branch'
      run() { history; REFS=$(ref_line '(delete)' "$Z40" refs/heads/feature "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'does not read the word (delete) as a branch name'
      run() { history; PROTECTED='(delete)'; REFS=$(ref_line '(delete)' "$Z40" refs/heads/feature "$C2"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
  End

  Describe 'a new branch'
    It 'allows a new unprotected branch'
      run() { history; REFS=$(ref_line refs/heads/feature "$C2" refs/heads/feature "$Z40"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows the creation of a protected branch, which is the first push to an empty remote'
      run() { history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$Z40"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows the creation of a protected branch, with 64 character names'
      run() { history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$Z64"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'allows the creation of a protected branch when allowForcePush is true'
      run() { history; ALLOW_FORCE=true; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$Z40"); verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'still blocks an update of a protected branch after it was created'
      run() { history; REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"); verdict "$PROT"; }
      When call run
      The output should equal block
    End
  End

  Describe 'patterns'
    check_pattern() {
      history
      PROTECTED=$1
      REFS=$(ref_line "refs/heads/$2" "$C2" "refs/heads/$2" "$C1")
      verdict "$PROT"
    }
    It 'matches an exact name'
      When call check_pattern main main
      The output should equal block
    End
    It 'does not match a longer name for an exact pattern'
      When call check_pattern main mainline
      The output should equal pass
    End
    It 'does not match a name that only ends with the pattern'
      When call check_pattern main premain
      The output should equal pass
    End
    It 'matches release/* against release/1.0'
      When call check_pattern 'release/*' release/1.0
      The output should equal block
    End
    It 'lets * cross a slash, so release/* matches release/1.0/hotfix'
      When call check_pattern 'release/*' release/1.0/hotfix
      The output should equal block
    End
    It 'does not match release/* against release without the slash'
      When call check_pattern 'release/*' release
      The output should equal pass
    End
    It 'does not match release/* against a name with a prefix'
      When call check_pattern 'release/*' prerelease/1.0
      The output should equal pass
    End
    It 'matches * against every branch'
      When call check_pattern '*' anything/at/all
      The output should equal block
    End
    It 'matches a star in the middle'
      When call check_pattern 'v*.x' v1.x
      The output should equal block
    End
    It 'matches any pattern of a list'
      When call check_pattern 'main release/* v1.x' v1.x
      The output should equal block
    End
    It 'does not match when no pattern of a list matches'
      When call check_pattern 'main release/* v1.x' topic
      The output should equal pass
    End
    It 'treats a pattern as data, so command substitution in it does not run'
      run() {
        history
        PROTECTED='$(touch PWNED) main'
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        echo "$(verdict "$PROT") $([ -e "$P_REPO/PWNED" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'block clean'
    End
    It 'treats a backquote pattern as data'
      run() {
        history
        PROTECTED='`touch PWNED`'
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        echo "$(verdict "$PROT") $([ -e "$P_REPO/PWNED" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'pass clean'
    End
    It 'does not expand a pattern against the files of the working directory'
      run() {
        history
        : >"$P_REPO/main"
        PROTECTED='*'
        REFS=$(ref_line refs/heads/other "$C2" refs/heads/other "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'fails closed with a message when no pattern is given'
      run() {
        history; PROTECTED=
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        echo "$(verdict "$PROT") $(said "$PROT" 'REPO_POLICY_PACK_PROTECTED')"
      }
      When call run
      The output should equal 'block yes'
    End
  End

  Describe 'several refs'
    It 'blocks when only the second of two refs is protected'
      run() {
        history
        REFS=$(ref_line refs/heads/feature "$C2" refs/heads/feature "$C1"; ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'blocks when only the last of three refs is protected'
      run() {
        history
        REFS=$(ref_line refs/heads/a "$C2" refs/heads/a "$C1"; ref_line refs/heads/b "$C2" refs/heads/b "$C1"; ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'blocks when the first is protected and the second is not'
      run() {
        history
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"; ref_line refs/heads/feature "$C2" refs/heads/feature "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'keeps the block when an allowed ref follows the blocked one'
      run() {
        history
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"; ref_line refs/heads/feature "$C2" refs/heads/feature "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'names the protected ref only'
      run() {
        history
        REFS=$(ref_line refs/heads/feature "$C2" refs/heads/feature "$C1"; ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        echo "main=$(said "$PROT" refs/heads/main) feature=$(said "$PROT" refs/heads/feature)"
      }
      When call run
      The output should equal 'main=yes feature=no'
    End
    It 'names every protected ref when several are blocked'
      run() {
        history
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"; ref_line refs/heads/master "$C2" refs/heads/master "$C1")
        echo "main=$(said "$PROT" refs/heads/main) master=$(said "$PROT" refs/heads/master)"
      }
      When call run
      The output should equal 'main=yes master=yes'
    End
    It 'blocks a deletion that follows an allowed update'
      run() {
        history
        REFS=$(ref_line refs/heads/feature "$C2" refs/heads/feature "$C1"; ref_line '(delete)' "$Z40" refs/heads/main "$C2")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'allows several allowed refs'
      run() {
        history
        REFS=$(ref_line refs/heads/a "$C2" refs/heads/a "$C1"; ref_line refs/heads/b "$C2" refs/heads/b "$Z40")
        verdict "$PROT"
      }
      When call run
      The output should equal pass
    End
  End

  Describe 'input shapes'
    It 'passes on empty standard input, which an up-to-date push gives'
      run() { history; REFS=; verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'passes on blank lines'
      run() { history; REFS='

'; verdict "$PROT"; }
      When call run
      The output should equal pass
    End
    It 'passes when the variable is not set at all'
      run() {
        history
        ( cd "$P_REPO" && env -u REPO_POLICY_PACK_REFS REPO_POLICY_PACK_PROTECTED='main master' "$SHELLSPEC_SHELL" "$PROT" </dev/null ) >/dev/null 2>&1
        echo "rc=$?"
      }
      When call run
      The output should equal rc=0
    End
    It 'ignores a trailing newline in the value'
      run() {
        history
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1"; echo)
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'ignores a fifth field'
      run() {
        history
        REFS="refs/heads/main $C2 refs/heads/main $C1 extra"
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
    It 'reads standard input as nothing, not as the ref lines'
      run() {
        history
        ( cd "$P_REPO" && printf 'refs/heads/main %s refs/heads/main %s\n' "$C2" "$C1" | REPO_POLICY_PACK_PROTECTED=main "$SHELLSPEC_SHELL" "$PROT" ) >/dev/null 2>&1
        echo "rc=$?"
      }
      When call run
      The output should equal rc=0
    End
  End

  Describe 'hostile ref names'
    It 'does not run a name with command substitution and backquotes, and allows it when unprotected'
      run() {
        history
        REFS=$(ref_line "refs/heads/$HOSTILE" "$C2" "refs/heads/$HOSTILE" "$Z40")
        echo "$(verdict "$PROT") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/PWNED2" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'pass clean'
    End
    It 'blocks the name when a pattern matches it, prints it as text, and runs nothing'
      run() {
        history
        PROTECTED='x*'
        REFS=$(ref_line "refs/heads/$HOSTILE" "$C2" "refs/heads/$HOSTILE" "$C1")
        echo "$(verdict "$PROT") $(said "$PROT" "refs/heads/$HOSTILE") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/PWNED2" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'block yes clean'
    End
    It 'compares a name with a leading dash as text, not as an option'
      run() {
        history
        PROTECTED='-x'
        REFS=$(ref_line refs/heads/-x "$C2" refs/heads/-x "$C1")
        verdict "$PROT"
      }
      When call run
      The output should equal block
    End
  End

  Describe 'SHA-256 repository'
    sha256_repo() {
      rm -rf "$P_REPO"
      P_REPO=$(mktemp -d)
      git -C "$P_REPO" init --quiet --object-format=sha256 -b main
      git -C "$P_REPO" config user.name t
      git -C "$P_REPO" config user.email t@example.invalid
      git -C "$P_REPO" config commit.gpgsign false
      history
    }
    It 'tells a fast-forward from a force update with 64 character names'
      run() {
        sha256_repo
        REFS=$(ref_line refs/heads/main "$C2" refs/heads/main "$C1")
        a=$(said "$PROT" 'may not be force-updated')
        REFS=$(ref_line refs/heads/main "$SIDE" refs/heads/main "$C2")
        b=$(said "$PROT" 'may not be force-updated')
        echo "len=$(printf '%s' "$C1" | wc -c | tr -d ' ') fastforward=$a force=$b"
        rm -rf "$P_REPO"
      }
      When call run
      The output should equal 'len=64 fastforward=no force=yes'
    End
  End

  Describe 'HOOKS_DEBUG'
    It 'traces the script when set'
      run() {
        history; REFS=
        ( cd "$P_REPO" && HOOKS_DEBUG=1 REPO_POLICY_PACK_REFS='' REPO_POLICY_PACK_PROTECTED=main "$SHELLSPEC_SHELL" "$PROT" ) 2>&1
      }
      When call run
      The output should include 'pb_blocked'
    End
  End
End

# ---- block-fixup-push, script run directly --------------------------------

Describe 'block-fixup-push'
  BeforeAll 'build_guards'
  AfterAll 'drop_guards'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  # branch_with <subject>: base commit B on main, then a feature commit with
  # the subject. Sets B and F, and REFS to the push of feature over B.
  branch_with() {
    commit base; B=$(sha HEAD)
    g switch --quiet -c feature
    commit "$1"; F=$(sha HEAD)
    REFS=$(ref_line refs/heads/feature "$F" refs/heads/feature "$B")
  }
  subject_verdict() { branch_with "$1"; verdict "$FIXUP"; }

  Describe 'subjects'
    It 'blocks fixup!'
      When call subject_verdict 'fixup! earlier work'
      The output should equal block
    End
    It 'blocks squash!'
      When call subject_verdict 'squash! earlier work'
      The output should equal block
    End
    It 'blocks amend!'
      When call subject_verdict 'amend! earlier work'
      The output should equal block
    End
    It 'blocks WIP'
      When call subject_verdict 'WIP'
      The output should equal block
    End
    It 'blocks WIP: with a text'
      When call subject_verdict 'WIP: half done'
      The output should equal block
    End
    It 'blocks wip in lower case'
      When call subject_verdict 'wip parser'
      The output should equal block
    End
    It 'blocks [WIP]'
      When call subject_verdict '[WIP] parser'
      The output should equal block
    End
    It 'blocks (wip)'
      When call subject_verdict '(wip) parser'
      The output should equal block
    End
    It 'allows a normal subject'
      When call subject_verdict 'Add the parser'
      The output should equal pass
    End
    It 'allows a word that only starts with wip'
      When call subject_verdict 'wipe the cache'
      The output should equal pass
    End
    It 'allows a subject that mentions fixup! later'
      When call subject_verdict 'Explain the fixup! prefix'
      The output should equal pass
    End
    It 'allows the word fixup without the exclamation mark'
      When call subject_verdict 'fixup of the parser'
      The output should equal pass
    End
    It 'allows a subject that is a single glob character'
      When call subject_verdict '*'
      The output should equal pass
    End
    It 'allows a subject with brackets and a question mark'
      When call subject_verdict '[a-z]? fix'
      The output should equal pass
    End
    It 'blocks a subject that has a glob character after fixup!'
      When call subject_verdict 'fixup! *'
      The output should equal block
    End
    It 'allows a subject with a leading dash'
      When call subject_verdict '--help -n'
      The output should equal pass
    End
    It 'allows a subject with command substitution, and runs nothing'
      run() { branch_with '$(touch PWNED) `touch PWNED2`'; echo "$(verdict "$FIXUP") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/PWNED2" ] && echo ran || echo clean)"; }
      When call run
      The output should equal 'pass clean'
    End
    It 'blocks a fixup! subject with command substitution, prints it as text, and runs nothing'
      run() {
        branch_with 'fixup! $(touch PWNED)'
        echo "$(verdict "$FIXUP") $(said "$FIXUP" 'fixup! $(touch PWNED)') $([ -e "$P_REPO/PWNED" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'block yes clean'
    End
    It 'allows a fixup! line in the body when the subject is normal'
      run() {
        commit base; B=$(sha HEAD)
        g switch --quiet -c feature
        g commit --quiet --allow-empty -m 'A normal subject' -m 'fixup! in the body'
        F=$(sha HEAD)
        REFS=$(ref_line refs/heads/feature "$F" refs/heads/feature "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'reads the subject as the first paragraph, so a second line joins it'
      run() {
        commit base; B=$(sha HEAD)
        tree=$(git -C "$P_REPO" write-tree)
        F=$(printf 'fixup!\nsecond line\n\nbody\n' | git -C "$P_REPO" commit-tree "$tree" -p "$B")
        REFS=$(ref_line refs/heads/feature "$F" refs/heads/feature "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'does not see a fixup! on a second line of the first paragraph as a subject start'
      run() {
        commit base; B=$(sha HEAD)
        tree=$(git -C "$P_REPO" write-tree)
        F=$(printf 'Normal\nfixup! hidden\n\nbody\n' | git -C "$P_REPO" commit-tree "$tree" -p "$B")
        REFS=$(ref_line refs/heads/feature "$F" refs/heads/feature "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'blocks a fixup! subject after leading blank lines, which git skips'
      run() {
        commit base; B=$(sha HEAD)
        tree=$(git -C "$P_REPO" write-tree)
        F=$(printf '\n\nfixup! lead\n' | git -C "$P_REPO" commit-tree "$tree" -p "$B")
        REFS=$(ref_line refs/heads/feature "$F" refs/heads/feature "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'names the commit and the subject of the offender'
      run() {
        branch_with 'fixup! earlier work'
        short=$(git -C "$P_REPO" rev-parse --short "$F")
        said "$FIXUP" "$short fixup! earlier work"
      }
      When call run
      The output should equal yes
    End
  End

  Describe 'the range that is inspected'
    It 'inspects only the commits after the old tip'
      run() {
        commit 'fixup! already on the remote'; OLD=$(sha HEAD)
        commit 'fine'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$NEW" refs/heads/main "$OLD")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'blocks a fixup! commit between the old and the new tip'
      run() {
        commit 'fine'; OLD=$(sha HEAD)
        commit 'fixup! middle'
        commit 'last'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$NEW" refs/heads/main "$OLD")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'inspects the rewritten commits of a force push'
      run() {
        commit base; B=$(sha HEAD)
        commit 'old tip'; OLD=$(sha HEAD)
        g reset --quiet --hard "$B"
        commit 'fixup! new tip'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$NEW" refs/heads/main "$OLD")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'on a new branch inspects commits that no remote ref holds'
      run() {
        commit 'fixup! old, on the remote'; OLD=$(sha HEAD)
        g update-ref refs/remotes/origin/main "$OLD"
        commit 'new work'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/feature "$NEW" refs/heads/feature "$Z40")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'on a new branch blocks a fixup! commit that no remote ref holds'
      run() {
        commit 'base'; OLD=$(sha HEAD)
        g update-ref refs/remotes/origin/main "$OLD"
        commit 'fixup! new'
        commit 'new work'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/feature "$NEW" refs/heads/feature "$Z40")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'on a new branch with no remote ref inspects the whole history'
      run() {
        commit 'fixup! first'
        commit 'second'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/feature "$NEW" refs/heads/feature "$Z40")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'on a new branch works with 64 character names'
      run() {
        commit 'base'; OLD=$(sha HEAD)
        g update-ref refs/remotes/origin/main "$OLD"
        commit 'new work'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/feature "$NEW" refs/heads/feature "$Z64")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'inspects commits that the remote tip does not hold when the old tip is not in this repository'
      run() {
        commit 'fine'; OLD=$(sha HEAD)
        g update-ref refs/remotes/origin/main "$OLD"
        commit 'fixup! new'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$NEW" refs/heads/main 1111111111111111111111111111111111111111)
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'treats an old tip that is not an object name as unknown, not as an option'
      run() {
        commit 'fixup! earlier'
        commit 'fine'; NEW=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$NEW" refs/heads/main --upload-pack=touch-PWNED)
        echo "$(verdict "$FIXUP") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/touch-PWNED" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'block clean'
    End
  End

  Describe 'refs and input shapes'
    It 'ignores a deletion, even when the deleted commit is a fixup'
      run() {
        commit 'fixup! gone'; OLD=$(sha HEAD)
        REFS=$(ref_line '(delete)' "$Z40" refs/heads/feature "$OLD")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'ignores a deletion with a 64 character all-zero name'
      run() {
        commit 'fixup! gone'; OLD=$(sha HEAD)
        REFS=$(ref_line '(delete)' "$Z64" refs/heads/feature "$OLD")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'passes on empty standard input'
      run() { commit one; REFS=; verdict "$FIXUP"; }
      When call run
      The output should equal pass
    End
    It 'passes on blank lines'
      run() { commit one; REFS='

'; verdict "$FIXUP"; }
      When call run
      The output should equal pass
    End
    It 'blocks when only the second of two refs has a fixup! commit'
      run() {
        commit base; B=$(sha HEAD)
        g switch --quiet -c clean
        commit 'good'; GOOD=$(sha HEAD)
        g switch --quiet -c messy "$B"
        commit 'fixup! bad'; BAD=$(sha HEAD)
        REFS=$(ref_line refs/heads/clean "$GOOD" refs/heads/clean "$B"; ref_line refs/heads/messy "$BAD" refs/heads/messy "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'names only the offending ref and commit'
      run() {
        commit base; B=$(sha HEAD)
        g switch --quiet -c clean
        commit 'good'; GOOD=$(sha HEAD)
        g switch --quiet -c messy "$B"
        commit 'fixup! bad'; BAD=$(sha HEAD)
        REFS=$(ref_line refs/heads/clean "$GOOD" refs/heads/clean "$B"; ref_line refs/heads/messy "$BAD" refs/heads/messy "$B")
        echo "messy=$(said "$FIXUP" refs/heads/messy) clean=$(said "$FIXUP" refs/heads/clean) good=$(said "$FIXUP" good)"
      }
      When call run
      The output should equal 'messy=yes clean=no good=no'
    End
    It 'keeps the block when a clean ref follows the offending one'
      run() {
        commit base; B=$(sha HEAD)
        g switch --quiet -c clean
        commit 'good'; GOOD=$(sha HEAD)
        g switch --quiet -c messy "$B"
        commit 'fixup! bad'; BAD=$(sha HEAD)
        REFS=$(ref_line refs/heads/messy "$BAD" refs/heads/messy "$B"; ref_line refs/heads/clean "$GOOD" refs/heads/clean "$B")
        verdict "$FIXUP"
      }
      When call run
      The output should equal block
    End
    It 'passes a hostile branch name with a clean history, and runs nothing'
      run() {
        commit base; B=$(sha HEAD)
        commit fine; F=$(sha HEAD)
        REFS=$(ref_line "refs/heads/$HOSTILE" "$F" "refs/heads/$HOSTILE" "$B")
        echo "$(verdict "$FIXUP") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/PWNED2" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'pass clean'
    End
    It 'blocks a fixup! commit pushed to a hostile branch name, prints the name as text, and runs nothing'
      run() {
        commit base; B=$(sha HEAD)
        commit 'fixup! x'; F=$(sha HEAD)
        REFS=$(ref_line "refs/heads/$HOSTILE" "$F" "refs/heads/$HOSTILE" "$B")
        echo "$(verdict "$FIXUP") $(said "$FIXUP" "refs/heads/$HOSTILE") $([ -e "$P_REPO/PWNED" ] || [ -e "$P_REPO/PWNED2" ] && echo ran || echo clean)"
      }
      When call run
      The output should equal 'block yes clean'
    End
    It 'passes a tag that points at a tree, which holds no commit'
      run() {
        commit base
        tree=$(git -C "$P_REPO" write-tree)
        git -C "$P_REPO" tag -a -m t treetag "$tree"
        T=$(sha treetag)
        REFS=$(ref_line refs/tags/treetag "$T" refs/tags/treetag "$Z40")
        verdict "$FIXUP"
      }
      When call run
      The output should equal pass
    End
    It 'fails closed when the new tip is not in the repository'
      run() {
        commit base
        REFS=$(ref_line refs/heads/feature 2222222222222222222222222222222222222222 refs/heads/feature "$Z40")
        echo "$(verdict "$FIXUP") $(said "$FIXUP" 'not in this repository')"
      }
      When call run
      The output should equal 'block yes'
    End
    It 'tells a SHA-256 repository history apart with 64 character names'
      run() {
        rm -rf "$P_REPO"
        P_REPO=$(mktemp -d)
        git -C "$P_REPO" init --quiet --object-format=sha256 -b main
        git -C "$P_REPO" config user.name t
        git -C "$P_REPO" config user.email t@example.invalid
        git -C "$P_REPO" config commit.gpgsign false
        commit base; B=$(sha HEAD)
        commit 'fixup! x'; F=$(sha HEAD)
        REFS=$(ref_line refs/heads/main "$F" refs/heads/main "$B")
        echo "len=$(printf '%s' "$B" | wc -c | tr -d ' ') $(verdict "$FIXUP")"
        rm -rf "$P_REPO"
      }
      When call run
      The output should equal 'len=64 block'
    End
  End
End

# ---- real pushes through a hook that mimics hk ----------------------------
# The hook reads standard input into REPO_POLICY_PACK_REFS, as the hk step does, and
# runs the generated command with the shell that runs the spec.

Describe 'real git push through a hook that passes the ref lines in the environment'
  BeforeAll 'build_guards'
  AfterAll 'drop_guards'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  install_push_hook() {
    {
      printf '%s\n' '#!/bin/sh'
      printf '%s\n' 'REPO_POLICY_PACK_REFS=$(cat); export REPO_POLICY_PACK_REFS'
      printf '%s\n' 'REPO_POLICY_PACK_PROTECTED=${REPO_POLICY_PACK_PROTECTED-main master}; export REPO_POLICY_PACK_PROTECTED'
      printf '"%s" "%s" || exit 1\n' "$SHELLSPEC_SHELL" "$PROT"
      printf '"%s" "%s" || exit 1\n' "$SHELLSPEC_SHELL" "$FIXUP"
    } >"$P_REPO/.git/hooks/pre-push"
    chmod +x "$P_REPO/.git/hooks/pre-push"
  }

  seed() {
    git init --quiet --bare "$P_BARE"
    commit base
    g remote add origin "$P_BARE"
    g push --quiet origin main
    install_push_hook
  }

  remote_sha() { require_scratch_repo "$P_REPO"; git -C "$P_BARE" rev-parse --verify -q "$1" 2>/dev/null || echo none; }

  # outcome <remote ref> <git push args>: blocked when the push failed and the
  # remote ref did not change, allowed when it succeeded and the ref changed.
  outcome() {
    oc_ref=$1; shift
    oc_before=$(remote_sha "$oc_ref")
    g push --quiet "$@" >"$P_WORK/out" 2>&1; oc_rc=$?
    oc_after=$(remote_sha "$oc_ref")
    if [ "$oc_rc" -ne 0 ] && [ "$oc_before" = "$oc_after" ]; then echo blocked
    elif [ "$oc_rc" -eq 0 ] && [ "$oc_before" != "$oc_after" ]; then echo allowed
    else echo "unexpected rc=$oc_rc before=$oc_before after=$oc_after $(cat "$P_WORK/out")"; fi
  }

  It 'blocks a push to a protected branch'
    run() { seed; commit more; outcome refs/heads/main origin main; }
    When call run
    The output should equal blocked
  End
  It 'allows a push to an unprotected branch'
    run() { seed; g switch --quiet -c feature; commit more; outcome refs/heads/feature origin feature; }
    When call run
    The output should equal allowed
  End
  It 'blocks a force push to a protected branch'
    run() { seed; g commit --quiet --allow-empty --amend -m rewritten; outcome refs/heads/main --force origin main; }
    When call run
    The output should equal blocked
  End
  It 'blocks a deletion of a protected branch'
    run() { seed; outcome refs/heads/main origin :main; }
    When call run
    The output should equal blocked
  End
  It 'blocks a fixup! commit on a new branch'
    run() { seed; g switch --quiet -c feature; commit 'fixup! base'; outcome refs/heads/feature origin feature; }
    When call run
    The output should equal blocked
  End
  It 'allows a clean update of an existing unprotected branch'
    run() {
      seed; g switch --quiet -c feature; commit one
      g push --quiet origin feature >/dev/null 2>&1
      commit two
      outcome refs/heads/feature origin feature
    }
    When call run
    The output should equal allowed
  End
  It 'blocks the whole push when only the second ref is protected, and pushes nothing'
    run() {
      seed; g switch --quiet -c feature; commit one
      g switch --quiet main; commit more
      echo "$(outcome refs/heads/main origin feature main) feature=$(remote_sha refs/heads/feature)"
    }
    When call run
    The output should equal 'blocked feature=none'
  End
  It 'blocks the whole push when only the second ref has a fixup! commit'
    run() {
      seed; g switch --quiet -c a; commit one
      g switch --quiet -c b main; commit 'squash! two'
      echo "$(outcome refs/heads/b origin a b) a=$(remote_sha refs/heads/a)"
    }
    When call run
    The output should equal 'blocked a=none'
  End
  It 'allows a push that is already up to date, which runs the hook with empty input'
    run() { seed; g push --quiet origin main >/dev/null 2>&1; echo "rc=$?"; }
    When call run
    The output should equal rc=0
  End
  It 'allows a hostile branch name, and runs nothing'
    run() {
      seed; g switch --quiet -c "$HOSTILE"; commit one
      outcome "refs/heads/$HOSTILE" origin "$HOSTILE"
      find "$P_REPO" "$P_BARE" "$P_WORK" -name 'PWNED*' | wc -l | tr -d ' '
    }
    When call run
    The line 1 of output should equal allowed
    The line 2 of output should equal 0
  End
  It 'blocks a hostile branch name when a pattern matches it, and runs nothing'
    run() {
      seed; g switch --quiet -c "$HOSTILE"; commit one
      g push --quiet --no-verify origin "$HOSTILE"; commit two
      REPO_POLICY_PACK_PROTECTED='x*' outcome "refs/heads/$HOSTILE" origin "$HOSTILE"
      find "$P_REPO" "$P_BARE" "$P_WORK" -name 'PWNED*' | wc -l | tr -d ' '
    }
    When call run
    The line 1 of output should equal blocked
    The line 2 of output should equal 0
  End
  It 'blocks a deletion of a branch whose name matches release/*'
    run() {
      seed; g push --quiet origin main:refs/heads/release/1.0
      REPO_POLICY_PACK_PROTECTED='release/*' outcome refs/heads/release/1.0 origin :release/1.0
    }
    When call run
    The output should equal blocked
  End
End

# ---- real pushes through real hk -------------------------------------------

Describe 'real git push through real hk'
  BeforeEach 'prepare'
  AfterEach 'cleanup'

  # hk_seed <ProtectedBranchOptions body>: a repository with main pushed to the
  # bare remote, then both steps installed as the pre-push hook.
  hk_seed() {
    git init --quiet --bare "$P_BARE"
    commit base
    g remote add origin "$P_BARE"
    g push --quiet origin main
    cat >"$P_REPO/hk.pkl" <<HKPKL
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl"
import "$SHELLSPEC_PROJECT_ROOT/src/Options.pkl"
hooks {
  ["pre-push"] {
    steps {
      ["block-protected-branch-push"] = CommunityHealth.blockProtectedBranchPush(new Options.ProtectedBranchOptions { $1 })
      ["block-fixup-push"] = CommunityHealth.blockFixupPush
    }
  }
}
HKPKL
    ( cd "$P_REPO" && hk install >/dev/null 2>&1 ) || return 1
  }

  remote_sha() { require_scratch_repo "$P_REPO"; git -C "$P_BARE" rev-parse --verify -q "$1" 2>/dev/null || echo none; }

  outcome() {
    oc_ref=$1; shift
    oc_before=$(remote_sha "$oc_ref")
    g push --quiet "$@" >"$P_WORK/out" 2>&1; oc_rc=$?
    oc_after=$(remote_sha "$oc_ref")
    if [ "$oc_rc" -ne 0 ] && [ "$oc_before" = "$oc_after" ]; then echo blocked
    elif [ "$oc_rc" -eq 0 ] && [ "$oc_before" != "$oc_after" ]; then echo allowed
    else echo "unexpected rc=$oc_rc before=$oc_before after=$oc_after $(cat "$P_WORK/out")"; fi
  }

  It 'blocks a push to a protected branch'
    run() { hk_seed ''; commit more; outcome refs/heads/main origin main; }
    When call run
    The output should equal blocked
  End
  It 'allows a push of a new unprotected branch'
    run() { hk_seed ''; g switch --quiet -c feature; commit more; outcome refs/heads/feature origin feature; }
    When call run
    The output should equal allowed
  End
  It 'blocks a force push to a protected branch'
    run() { hk_seed ''; g commit --quiet --allow-empty --amend -m rewritten; outcome refs/heads/main --force origin main; }
    When call run
    The output should equal blocked
  End
  It 'allows a force push when allowForcePush is true'
    run() { hk_seed 'allowForcePush = true'; g commit --quiet --allow-empty --amend -m rewritten; outcome refs/heads/main --force origin main; }
    When call run
    The output should equal allowed
  End
  It 'blocks a deletion of a protected branch'
    run() { hk_seed ''; outcome refs/heads/main origin :main; }
    When call run
    The output should equal blocked
  End
  It 'blocks a deletion even when allowForcePush is true'
    run() { hk_seed 'allowForcePush = true'; outcome refs/heads/main origin :main; }
    When call run
    The output should equal blocked
  End
  It 'allows a deletion when allowDelete is true'
    run() { hk_seed 'allowDelete = true'; outcome refs/heads/main origin :main; }
    When call run
    The output should equal allowed
  End
  It 'blocks a fixup! commit and allows the push once it is a clean commit'
    run() {
      hk_seed ''; g switch --quiet -c feature; commit 'fixup! base'
      outcome refs/heads/feature origin feature
      g commit --quiet --allow-empty --amend -m 'A clean subject'
      outcome refs/heads/feature origin feature
    }
    When call run
    The line 1 of output should equal blocked
    The line 2 of output should equal allowed
  End
  It 'allows a clean update of an existing unprotected branch'
    run() {
      hk_seed ''; g switch --quiet -c feature; commit one
      g push --quiet origin feature >/dev/null 2>&1
      commit two
      outcome refs/heads/feature origin feature
    }
    When call run
    The output should equal allowed
  End
  It 'blocks the whole push when only the second of two refs is protected'
    run() {
      hk_seed ''; g switch --quiet -c feature; commit one
      g switch --quiet main; commit more
      echo "$(outcome refs/heads/main origin feature main) feature=$(remote_sha refs/heads/feature)"
    }
    When call run
    The output should equal 'blocked feature=none'
  End
  It 'blocks a deletion that matches release/*'
    run() {
      hk_seed '`protected` = List("release/*")'
      g push --quiet origin main:refs/heads/release/1.0 >/dev/null 2>&1
      outcome refs/heads/release/1.0 origin :release/1.0
    }
    When call run
    The output should equal blocked
  End
  It 'allows a hostile branch name, and runs nothing'
    run() {
      hk_seed ''; g switch --quiet -c "$HOSTILE"; commit one
      outcome "refs/heads/$HOSTILE" origin "$HOSTILE"
      find "$P_REPO" "$P_BARE" "$P_WORK" -name 'PWNED*' | wc -l | tr -d ' '
    }
    When call run
    The line 1 of output should equal allowed
    The line 2 of output should equal 0
  End
  It 'blocks a hostile branch name that a pattern matches, and runs nothing'
    run() {
      hk_seed '`protected` = List("x*")'; g switch --quiet -c "$HOSTILE"; commit one
      g push --quiet --no-verify origin "$HOSTILE"; commit two
      outcome "refs/heads/$HOSTILE" origin "$HOSTILE"
      find "$P_REPO" "$P_BARE" "$P_WORK" -name 'PWNED*' | wc -l | tr -d ' '
    }
    When call run
    The line 1 of output should equal blocked
    The line 2 of output should equal 0
  End
  It 'blocks a fixup! commit on a hostile branch name, and runs nothing'
    run() {
      hk_seed ''; g switch --quiet -c "$HOSTILE"; commit 'fixup! $(touch PWNED)'
      outcome "refs/heads/$HOSTILE" origin "$HOSTILE"
      find "$P_REPO" "$P_BARE" "$P_WORK" -name 'PWNED*' | wc -l | tr -d ' '
    }
    When call run
    The line 1 of output should equal blocked
    The line 2 of output should equal 0
  End
  It 'allows a branch name with template braces, which hk must not render'
    run() {
      hk_seed ''; g switch --quiet -c 'a{{b}}c'; commit one
      outcome 'refs/heads/a{{b}}c' origin 'a{{b}}c'
    }
    When call run
    The output should equal allowed
  End
End
