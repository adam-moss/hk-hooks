# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: the hk.pkl text is written literally.
# SC2034: variables are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# End-to-end spec: real git, real hk 2.15.0, and the packaged Hooks module.
#
# The package is built with `pkl project package --skip-publish-check` into a
# temporary directory. The placeholder host in PklProject is unreachable, so
# the spec places the built ZIP into throwaway caches under the host that the
# built metadata names, and no network request is made for the package under
# test. Two caches are needed, because two evaluators are involved:
#
# - hk 2.15.0 evaluates hk.pkl with its own embedded evaluator (pklr). It
#   ignores PKL_CACHE_DIR (pkl does too), fetches https://<host>/<path>.zip for a package://
#   import, and caches the ZIP at $XDG_CACHE_HOME/pklr/packages/<h>.zip with
#   the URL in <h>.url, where <h> is the 64-bit FNV-1a hash of the URL in
#   lower-case hexadecimal.
# - The pkl CLI reads the directory given by --cache-dir, with the layout
#   package-2/<host>/<path>/<name>@<version>/<name>@<version>.{json,zip}.
#
# The cached hk package is copied from the default caches when present, and is
# otherwise downloaded with TLS verification on.

E2E_ROOT=
E2E_URI=
E2E_ZIP_URL=

# fnv1a64 <string>: print the 64-bit FNV-1a hash as 16 lower-case hex digits.
# The arithmetic wraps at 64 bits, which is what the hash needs.
fnv1a64() {
  fh=-3750763034362895579
  for fc in $(printf %s "$1" | od -An -v -tu1); do
    fh=$(( (fh ^ fc) * 1099511628211 ))
  done
  printf '%016x\n' "$fh"
}

# cache_zip <url> <zip>: place a ZIP in hk's pklr cache.
cache_zip() {
  ck=$(fnv1a64 "$1")
  cp "$2" "$E2E_ROOT/xdg/pklr/packages/$ck.zip" || return 1
  printf %s "$1" >"$E2E_ROOT/xdg/pklr/packages/$ck.url"
}

# show_log <file> <title>: print a captured log to standard error, so a failed
# set-up step names its cause instead of failing silently.
show_log() {
  printf '%s\n' "--- $2 ---" >&2
  cat "$1" >&2
  printf '%s\n' "--- end of $2 ---" >&2
}

# hash_selfcheck: the hash must reproduce the file name that hk itself wrote
# for the pinned hk package. If hk changes its cache naming, fail with the
# expected and found names instead of a generic hook failure later.
hash_selfcheck() {
  hs_url=https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip
  hs_expected=485cf212426096d5
  hs_found=$(fnv1a64 "$hs_url")
  if [ "$hs_found" != "$hs_expected" ]; then
    printf '%s\n' "hk cache file name mismatch: expected $hs_expected.zip, computed $hs_found.zip" >&2
    return 1
  fi
  hs_dir=${XDG_CACHE_HOME:-${HOME:-/nonexistent}/.cache}/pklr/packages
  for hs_file in "$hs_dir"/*.url; do
    [ -f "$hs_file" ] || continue
    [ "$(cat "$hs_file")" = "$hs_url" ] || continue
    hs_real=$(basename "$hs_file" .url)
    if [ "$hs_real" != "$hs_found" ]; then
      printf '%s\n' "hk cache file name mismatch: hk wrote $hs_real.zip, computed $hs_found.zip" >&2
      return 1
    fi
  done
}

# install_hooks <repo> <log>: run hk install, printing the log on failure.
install_hooks() {
  (cd "$1" && hk install) >"$2" 2>&1 || { show_log "$2" "hk install"; return 1; }
}

# build_package: build, place in both caches, and record the package URI.
build_package() {
  E2E_ROOT=$(mktemp -d) || return 1
  mkdir -p "$E2E_ROOT/out" "$E2E_ROOT/cache" "$E2E_ROOT/xdg/pklr/packages" || return 1
  (cd "$SHELLSPEC_PROJECT_ROOT" && pkl project package . --skip-publish-check \
    --output-path "$E2E_ROOT/out") >"$E2E_ROOT/package.log" 2>&1 \
    || { show_log "$E2E_ROOT/package.log" "pkl project package"; return 1; }
  meta=$(find "$E2E_ROOT/out" -name 'hk-hooks@*' ! -name '*.zip' ! -name '*.sha256' | head -n 1)
  [ -n "$meta" ] || return 1
  E2E_URI=$(sed -n 's/.*"packageUri": *"\([^"]*\)".*/\1/p' "$meta")
  [ -n "$E2E_URI" ] || return 1
  rel=${E2E_URI#package://}
  E2E_ZIP_URL="https://$rel.zip"
  dest="$E2E_ROOT/cache/package-2/$rel"
  mkdir -p "$dest" || return 1
  cp "$meta" "$dest/$(basename "$meta").json" || return 1
  cp "$meta.zip" "$dest/$(basename "$meta").zip" || return 1
  cache_zip "$E2E_ZIP_URL" "$meta.zip" || return 1
  # The pinned hk package, from the default caches when they hold it.
  hkdir=github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0
  hkurl=https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip
  home_cache=${XDG_CACHE_HOME:-${HOME:-/nonexistent}/.cache}
  for base in "$home_cache/pkl" "${HOME:-/nonexistent}/.pkl/cache"; do
    if [ -d "$base/package-2/$hkdir" ]; then
      mkdir -p "$E2E_ROOT/cache/package-2/$hkdir" || return 1
      cp "$base/package-2/$hkdir"/* "$E2E_ROOT/cache/package-2/$hkdir/" || return 1
      break
    fi
  done
  hk_cached="$home_cache/pklr/packages/$(fnv1a64 "$hkurl")"
  if [ -f "$hk_cached.zip" ]; then
    cp "$hk_cached.zip" "$hk_cached.url" "$E2E_ROOT/xdg/pklr/packages/" || return 1
  fi
}

# CA bundle for fetching the hk package when it is not in the default cache.
ca_bundle() {
  if [ -n "${HK_HOOKS_PKL_CA:-}" ]; then printf '%s\n' "$HK_HOOKS_PKL_CA"
  elif [ -f /root/.ccr/ca-bundle.crt ]; then printf '%s\n' /root/.ccr/ca-bundle.crt; fi
}

# make_repo: a repository whose hk.pkl wires the four hooks and installs them.
make_repo() {
  E2E_REPO="$E2E_ROOT/repo"
  E2E_BARE="$E2E_ROOT/remote.git"
  rm -rf "$E2E_REPO" "$E2E_BARE"
  mkdir -p "$E2E_REPO"
  git init --quiet --initial-branch=main "$E2E_REPO" || return 1
  git -C "$E2E_REPO" config user.name 'hk-hooks test'
  git -C "$E2E_REPO" config user.email 'hk-hooks-test@example.invalid'
  git -C "$E2E_REPO" config commit.gpgsign false
  cat >"$E2E_REPO/hk.pkl" <<PKL
amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"

import "$E2E_URI#/src/Hooks.pkl"

hooks {
  ["commit-msg"] { steps = Hooks.commitMsg }
  ["post-commit"] { steps = Hooks.postCommit }
  ["prepare-commit-msg"] { steps = Hooks.prepareCommitMsg }
  ["pre-push"] { steps = Hooks.prePush }
}
PKL
  install_hooks "$E2E_REPO" "$E2E_ROOT/install.log" || return 1
  git init --quiet --bare "$E2E_BARE" || return 1
  git -C "$E2E_BARE" config receive.advertisePushOptions true
  git -C "$E2E_REPO" remote add origin "$E2E_BARE"
}

# g <git args>: git in the repository, with nothing waiting for an editor.
g() { require_scratch_repo "$E2E_REPO"; git -C "$E2E_REPO" "$@"; }

# trailers <rev>: the number of Hooks-Config trailer lines in the commit.
trailers() {
  git -C "$E2E_REPO" log -1 --format=%B "$1" | grep -c '^Hooks-Config:' || true
}

# parsed <rev>: the number of Hooks-Config trailers that git itself finds in
# the trailer block of the commit message.
parsed() {
  git -C "$E2E_REPO" log -1 --format=%B "$1" | git interpret-trailers --parse | grep -c '^Hooks-Config:' || true
}

# rc_word <status>: 0 or nonzero, so that an example states the outcome only.
rc_word() { if [ "$1" -eq 0 ]; then echo 0; else echo nonzero; fi; }

# diverged: main and topic each hold one commit past a shared base that
# holds hk.pkl, so a merge makes a real merge commit.
diverged() {
  g add hk.pkl && g commit --quiet -m base >/dev/null 2>&1 || return 1
  g checkout --quiet -b topic
  echo t >"$E2E_REPO/t.txt"; g add t.txt; g commit --quiet -m t >/dev/null 2>&1 || return 1
  g checkout --quiet main
  echo m >"$E2E_REPO/m.txt"; g add m.txt; g commit --quiet -m m >/dev/null 2>&1 || return 1
}

# empty_editor: an editor that empties the message file.
empty_editor() {
  printf '#!/bin/sh\n: >"$1"\n' >"$E2E_ROOT/empty-editor.sh"
  chmod +x "$E2E_ROOT/empty-editor.sh"
  printf '%s\n' "$E2E_ROOT/empty-editor.sh"
}

setup_all() {
  hash_selfcheck || return 1
  build_package || return 1
  XDG_CACHE_HOME="$E2E_ROOT/xdg"
  export XDG_CACHE_HOME
  ca=$(ca_bundle)
  if [ -n "$ca" ]; then HK_PKL_CA_CERTIFICATES="$ca"; export HK_PKL_CA_CERTIFICATES; fi
  GIT_CONFIG_GLOBAL=/dev/null; export GIT_CONFIG_GLOBAL
}
cleanup_all() { rm -rf "$E2E_ROOT"; }

Describe 'end to end through real hk'
  BeforeAll 'setup_all'
  AfterAll 'cleanup_all'
  BeforeEach 'make_repo'

  It 'reads the packaged scripts through the pkl CLI from the package cache'
    expr='commitMsg["add-config-trailer"].check'
    packaged() { pkl eval --cache-dir "$E2E_ROOT/cache" --ca-certificates "${HK_PKL_CA_CERTIFICATES:-/dev/null}" -x "$expr" "$E2E_URI#/src/Hooks.pkl"; }
    local_check() { (cd "$SHELLSPEC_PROJECT_ROOT" && pkl eval --cache-dir "$E2E_ROOT/cache" --ca-certificates "${HK_PKL_CA_CERTIFICATES:-/dev/null}" -x "$expr" src/Hooks.pkl); }
    When call packaged
    The status should be success
    The output should eq "$(local_check)"
  End

  It 'prints the hk install log when the package is missing from the cache'
    missing_cache() {
      XDG_CACHE_HOME="$E2E_ROOT/empty-xdg" install_hooks "$E2E_REPO" "$E2E_ROOT/missing.log"
    }
    # make_repo already installed with the good cache, so rebuild the
    # repository without installing, then install against an empty cache.
    prepare_missing() { rm -rf "$E2E_ROOT/empty-xdg"; mkdir -p "$E2E_ROOT/empty-xdg/pklr/packages"; rm -rf "$E2E_REPO/.git/hooks/commit-msg"; }
    BeforeCall prepare_missing
    When call missing_cache
    The status should be failure
    The stderr should include '--- hk install ---'
    The stderr should include 'HTTP fetch failed'
  End

  It 'puts exactly one Hooks-Config trailer on a normal commit'
    stage_commit() { echo one >"$E2E_REPO/a.txt"; g add a.txt; g commit --quiet -m first >"$E2E_ROOT/commit.log" 2>&1; trailers HEAD; }
    When call stage_commit
    The output should eq 1
  End

  It 'keeps exactly one trailer on git commit --amend'
    amend() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt; g commit --quiet -m first >/dev/null 2>&1 || return 1
      echo two >>"$E2E_REPO/a.txt"; g add a.txt
      GIT_EDITOR=true g commit --quiet --amend >"$E2E_ROOT/amend.log" 2>&1 || return 1
      trailers HEAD
    }
    When call amend
    The output should eq 1
  End

  It 'keeps exactly one trailer when a rebase rewords a commit and leaves the others alone'
    reword() {
      echo base >"$E2E_REPO/base.txt"; g add base.txt; g commit --quiet -m base >/dev/null 2>&1 || return 1
      g checkout --quiet -b topic
      echo 1 >"$E2E_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1 >/dev/null 2>&1 || return 1
      echo 2 >"$E2E_REPO/t2.txt"; g add t2.txt; g commit --quiet -m t2 >/dev/null 2>&1 || return 1
      g checkout --quiet main
      echo ahead >"$E2E_REPO/ahead.txt"; g add ahead.txt; g commit --quiet -m ahead >/dev/null 2>&1 || return 1
      g checkout --quiet topic
      before_t2=$(git -C "$E2E_REPO" log -1 --format=%B HEAD)
      printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$E2E_ROOT/seq.sh"; chmod +x "$E2E_ROOT/seq.sh"
      GIT_SEQUENCE_EDITOR="$E2E_ROOT/seq.sh" GIT_EDITOR=true g rebase --quiet -i main >"$E2E_ROOT/rebase.log" 2>&1 || { cat "$E2E_ROOT/rebase.log"; return 1; }
      # HEAD is t2, HEAD~1 is the reworded t1, and the second pick is unchanged.
      after_t2=$(git -C "$E2E_REPO" log -1 --format=%B HEAD)
      echo "reworded=$(trailers HEAD~1) other_same=$([ "$before_t2" = "$after_t2" ] && echo yes || echo no) subject=$(git -C "$E2E_REPO" log -1 --format=%s HEAD~1)"
    }
    When call reword
    The output should eq 'reworded=1 other_same=yes subject=t1'
  End

  It 'rejects git commit --no-verify'
    no_verify() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt
      g commit --quiet --no-verify -m first >"$E2E_ROOT/nv.log" 2>&1; rc=$?
      echo "rc=$rc commits=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)"
    }
    When call no_verify
    The output should not eq 'rc=0 commits=1'
    The output should include 'commits=0'
  End

  It 'rejects a push with -o skip.ci and accepts a plain push'
    push() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt; g commit --quiet -m first >/dev/null 2>&1 || return 1
      g push --quiet -o skip.ci origin main >"$E2E_ROOT/push1.log" 2>&1; rc1=$?
      g push --quiet origin main >"$E2E_ROOT/push2.log" 2>&1; rc2=$?
      echo "skip=$([ "$rc1" -ne 0 ] && echo rejected || echo accepted) plain=$([ "$rc2" -eq 0 ] && echo accepted || echo rejected)"
    }
    When call push
    The output should eq 'skip=rejected plain=accepted'
  End
  It 'aborts a commit when the editor leaves only the template comments'
    abandon() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt
      GIT_EDITOR=true g commit --quiet >"$E2E_ROOT/abandon.log" 2>&1; rc=$?
      echo "rc=$(rc_word "$rc") commits=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)"
    }
    When call abandon
    The output should eq 'rc=nonzero commits=0'
  End

  It 'aborts an amend when the editor empties the message'
    abandon_amend() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt; g commit --quiet -m first >/dev/null 2>&1 || return 1
      before=$(git -C "$E2E_REPO" rev-parse HEAD)
      GIT_EDITOR=$(empty_editor) g commit --quiet --amend >"$E2E_ROOT/abandon.log" 2>&1; rc=$?
      echo "rc=$(rc_word "$rc") head=$([ "$before" = "$(git -C "$E2E_REPO" rev-parse HEAD)" ] && echo kept || echo changed)"
    }
    When call abandon_amend
    The output should eq 'rc=nonzero head=kept'
  End

  It 'stops a rebase reword when the editor empties the message'
    abandon_reword() {
      echo base >"$E2E_REPO/base.txt"; g add base.txt; g commit --quiet -m base >/dev/null 2>&1 || return 1
      echo 1 >"$E2E_REPO/t1.txt"; g add t1.txt; g commit --quiet -m t1 >/dev/null 2>&1 || return 1
      printf '#!/bin/sh\nsed "1s/^pick/reword/" "$1" >"$1.new" && mv "$1.new" "$1"\n' >"$E2E_ROOT/seq.sh"; chmod +x "$E2E_ROOT/seq.sh"
      GIT_SEQUENCE_EDITOR="$E2E_ROOT/seq.sh" GIT_EDITOR=$(empty_editor) g rebase --quiet -i HEAD~1 >"$E2E_ROOT/rebase.log" 2>&1; rc=$?
      echo "rc=$(rc_word "$rc") subject=$(git -C "$E2E_REPO" log -1 --format=%s HEAD)"
    }
    When call abandon_reword
    The output should eq 'rc=nonzero subject=t1'
  End

  It 'puts the trailer in its own block on git merge --no-ff -m'
    merge_m() {
      diverged || return 1
      g merge --quiet --no-ff -m mergemsg topic >"$E2E_ROOT/merge.log" 2>&1 || return 1
      echo "subject=$(git -C "$E2E_REPO" log -1 --format=%s) parsed=$(parsed HEAD) lines=$(trailers HEAD)"
    }
    When call merge_m
    The output should eq 'subject=mergemsg parsed=1 lines=1'
  End

  It 'puts the trailer in its own block on a merge with the default message'
    merge_default() {
      diverged || return 1
      GIT_EDITOR=true g merge --quiet --no-ff topic >"$E2E_ROOT/merge.log" 2>&1 || return 1
      echo "subject=$(git -C "$E2E_REPO" log -1 --format=%s) parsed=$(parsed HEAD) lines=$(trailers HEAD)"
    }
    When call merge_default
    The output should eq "subject=Merge branch 'topic' parsed=1 lines=1"
  End

  It 'puts the trailer in its own block on a merge made by git pull'
    pull_merge() {
      diverged || return 1
      g push --quiet origin topic >/dev/null 2>&1 || return 1
      GIT_EDITOR=true g -c pull.rebase=false pull --quiet --no-ff origin topic >"$E2E_ROOT/pull.log" 2>&1 || { cat "$E2E_ROOT/pull.log"; return 1; }
      echo "merge=$(git -C "$E2E_REPO" rev-list --count --merges -1 HEAD) parsed=$(parsed HEAD) lines=$(trailers HEAD)"
    }
    When call pull_merge
    The output should eq 'merge=1 parsed=1 lines=1'
  End

  It 'keeps exactly one trailer when a merge commit is amended'
    merge_amend() {
      diverged || return 1
      g merge --quiet --no-ff -m mergemsg topic >"$E2E_ROOT/merge.log" 2>&1 || return 1
      GIT_EDITOR=true g commit --quiet --amend >"$E2E_ROOT/amend.log" 2>&1 || return 1
      echo "subject=$(git -C "$E2E_REPO" log -1 --format=%s) parsed=$(parsed HEAD) lines=$(trailers HEAD)"
    }
    When call merge_amend
    The output should eq 'subject=mergemsg parsed=1 lines=1'
  End

  It 'adds the digest of the worktree hk.pkl to a commit in a linked worktree'
    worktree() {
      g add hk.pkl && g commit --quiet -m base >/dev/null 2>&1 || return 1
      g worktree add --quiet -b wt "$E2E_ROOT/linked wt" >/dev/null 2>&1 || return 1
      echo w >"$E2E_ROOT/linked wt/w.txt"
      git -C "$E2E_ROOT/linked wt" add w.txt
      git -C "$E2E_ROOT/linked wt" commit --quiet -m 'in worktree' >"$E2E_ROOT/wt.log" 2>&1 || { cat "$E2E_ROOT/wt.log"; return 1; }
      want=$(git -C "$E2E_ROOT/linked wt" hash-object hk.pkl >/dev/null && sha256sum <"$E2E_ROOT/linked wt/hk.pkl" | cut -d ' ' -f 1)
      got=$(git -C "$E2E_ROOT/linked wt" log -1 --format=%B | git interpret-trailers --parse | sed -n 's/^Hooks-Config: //p')
      echo "parsed=$(git -C "$E2E_ROOT/linked wt" log -1 --format=%B | git interpret-trailers --parse | grep -c '^Hooks-Config:') digest=$([ "$want" = "$got" ] && echo match || echo "differs: $got")"
      git -C "$E2E_REPO" worktree remove --force "$E2E_ROOT/linked wt"
    }
    When call worktree
    The output should eq 'parsed=1 digest=match'
  End

  It 'rejects git merge --no-verify and git pull --no-verify, and allows git merge -n'
    merges() {
      diverged || return 1
      g push --quiet origin topic >/dev/null 2>&1 || return 1
      g merge --quiet --no-ff --no-verify -m m1 topic >"$E2E_ROOT/m1.log" 2>&1; r1=$?
      merges1=$(git -C "$E2E_REPO" rev-list --count --merges HEAD)
      g merge --abort >/dev/null 2>&1
      g -c pull.rebase=false pull --quiet --no-ff --no-verify origin topic >"$E2E_ROOT/m2.log" 2>&1; r2=$?
      merges2=$(git -C "$E2E_REPO" rev-list --count --merges HEAD)
      g merge --abort >/dev/null 2>&1
      g merge --quiet --no-ff -n -m m3 topic >"$E2E_ROOT/m3.log" 2>&1; r3=$?
      echo "merge --no-verify rc=$(rc_word "$r1") merges=$merges1"
      echo "pull --no-verify rc=$(rc_word "$r2") merges=$merges2"
      echo "merge -n rc=$(rc_word "$r3") merges=$(git -C "$E2E_REPO" rev-list --count --merges HEAD)"
    }
    When call merges
    The line 1 of output should eq 'merge --no-verify rc=nonzero merges=0'
    The line 2 of output should eq 'pull --no-verify rc=nonzero merges=0'
    The line 3 of output should eq 'merge -n rc=0 merges=1'
  End

  It 'rejects a push whose skip option comes from git config or git -c'
    config_push() {
      echo one >"$E2E_REPO/a.txt"; g add a.txt; g commit --quiet -m first >/dev/null 2>&1 || return 1
      g -c push.pushOption=ci.skip push --quiet origin main >"$E2E_ROOT/p1.log" 2>&1; r1=$?
      g config push.pushOption skip.ci
      g push --quiet origin main >"$E2E_ROOT/p2.log" 2>&1; r2=$?
      g push --quiet -o other origin main >"$E2E_ROOT/p3.log" 2>&1; r3=$?
      echo "git -c rc=$(rc_word "$r1") config rc=$(rc_word "$r2") overridden rc=$(rc_word "$r3")"
      grep -m 1 'is not allowed' "$E2E_ROOT/p1.log"
      grep -m 1 'is not allowed' "$E2E_ROOT/p2.log"
    }
    When call config_push
    The line 1 of output should eq 'git -c rc=nonzero config rc=nonzero overridden rc=0'
    The line 2 of output should include 'ci.skip'
    The line 3 of output should include 'skip.ci'
  End
  It 'adds the trailer to a commit whose every line starts with the comment character'
    hash_lines() {
      printf '#!/bin/sh\nprintf "%%s\\n" "#123 fix the parser" >"$1"\n' >"$E2E_ROOT/text-editor.sh"; chmod +x "$E2E_ROOT/text-editor.sh"
      printf '%s\n' '#123 fix the parser' >"$E2E_ROOT/msg.txt"
      n=0
      for how in m F whitespace verbatim strip; do
        n=$((n + 1)); echo "$n" >"$E2E_REPO/f$n.txt"; g add "f$n.txt"
        before=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
        case $how in
          m) g commit --quiet -m '#123 fix the parser' >"$E2E_ROOT/h.log" 2>&1 ;;
          F) g commit --quiet -F "$E2E_ROOT/msg.txt" >"$E2E_ROOT/h.log" 2>&1 ;;
          strip) GIT_EDITOR="$E2E_ROOT/text-editor.sh" g commit --quiet >"$E2E_ROOT/h.log" 2>&1 ;;
          *) GIT_EDITOR="$E2E_ROOT/text-editor.sh" g commit --quiet "--cleanup=$how" >"$E2E_ROOT/h.log" 2>&1 ;;
        esac
        rc=$?
        after=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
        if [ "$after" -gt "$before" ]; then
          echo "$how: rc=$(rc_word "$rc") subject=$(git -C "$E2E_REPO" log -1 --format=%s) parsed=$(parsed HEAD)"
        else
          echo "$how: rc=$(rc_word "$rc") no commit"
        fi
      done
    }
    When call hash_lines
    The line 1 of output should eq 'm: rc=0 subject=#123 fix the parser parsed=1'
    The line 2 of output should eq 'F: rc=0 subject=#123 fix the parser parsed=1'
    The line 3 of output should eq 'whitespace: rc=0 subject=#123 fix the parser parsed=1'
    The line 4 of output should eq 'verbatim: rc=0 subject=#123 fix the parser parsed=1'
    The line 5 of output should eq 'strip: rc=nonzero no commit'
  End
  It 'aborts every message that git counts as empty, whatever the options'
    empties() {
      printf '#!/bin/sh\n{ grep "^#" "$1" || true; } >"$1.new" && mv "$1.new" "$1"\n' >"$E2E_ROOT/comments-only.sh"; chmod +x "$E2E_ROOT/comments-only.sh"
      printf 'Subject line\n' >"$E2E_ROOT/template.txt"
      n=0
      for how in s-e-m ed edi cl-strip signoff template; do
        n=$((n + 1)); echo "$n" >"$E2E_REPO/e$n.txt"; g add "e$n.txt"
        before=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
        case $how in
          s-e-m) GIT_EDITOR="$E2E_ROOT/comments-only.sh" g commit --quiet -s -e -m WIP ;;
          ed) GIT_EDITOR="$E2E_ROOT/comments-only.sh" g commit --quiet -m WIP --ed ;;
          edi) GIT_EDITOR="$E2E_ROOT/comments-only.sh" g commit --quiet -m WIP --edi ;;
          cl-strip) g commit --quiet --cl=strip -m '#123 fix the parser' ;;
          signoff) GIT_EDITOR=true g commit --quiet -s ;;
          template) GIT_EDITOR=true g -c commit.template="$E2E_ROOT/template.txt" commit --quiet ;;
        esac >"$E2E_ROOT/e.log" 2>&1
        rc=$?
        after=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)
        if [ "$after" -eq "$before" ]; then echo "$how: rc=$(rc_word "$rc") no commit"; else echo "$how: rc=$(rc_word "$rc") committed $(git -C "$E2E_REPO" log -1 --format=%s)"; fi
      done
    }
    When call empties
    The line 1 of output should eq 's-e-m: rc=nonzero no commit'
    The line 2 of output should eq 'ed: rc=nonzero no commit'
    The line 3 of output should eq 'edi: rc=nonzero no commit'
    The line 4 of output should eq 'cl-strip: rc=nonzero no commit'
    The line 5 of output should eq 'signoff: rc=nonzero no commit'
    The line 6 of output should eq 'template: rc=nonzero no commit'
  End
  It 'aborts an unedited relative -t template given from a subdirectory, and adds the trailer once it is edited'
    sub_template() {
      mkdir -p "$E2E_REPO/sub"; printf 'Subject line\n' >"$E2E_REPO/sub/tmpl.txt"
      printf '#!/bin/sh\nprintf "\\nbody\\n" >>"$1"\n' >"$E2E_ROOT/add-body.sh"; chmod +x "$E2E_ROOT/add-body.sh"
      echo 1 >"$E2E_REPO/s1.txt"; g add s1.txt
      (cd "$E2E_REPO/sub" && GIT_EDITOR=true git commit --quiet -t tmpl.txt) >"$E2E_ROOT/t1.log" 2>&1; rc=$?
      echo "unedited: rc=$(rc_word "$rc") commits=$(git -C "$E2E_REPO" rev-list --count HEAD 2>/dev/null || echo 0)"
      (cd "$E2E_REPO/sub" && GIT_EDITOR="$E2E_ROOT/add-body.sh" git commit --quiet -t tmpl.txt) >"$E2E_ROOT/t2.log" 2>&1; rc=$?
      echo "edited: rc=$(rc_word "$rc") subject=$(git -C "$E2E_REPO" log -1 --format=%s) parsed=$(parsed HEAD)"
    }
    When call sub_template
    The line 1 of output should eq 'unedited: rc=nonzero commits=0'
    The line 2 of output should eq 'edited: rc=0 subject=Subject line parsed=1'
  End
End
