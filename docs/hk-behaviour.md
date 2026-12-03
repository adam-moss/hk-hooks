---
title: hk behaviour record
subtitle: Verified behaviour of hk 2.15.0 and the pinned package URL
description: Reference record of the hk behaviour that the hk-hooks package depends on, with the command output that proves each answer.
owner: Adam Moss
diataxis_type: reference
---

# hk behaviour record

This document records what hk does, as shown by real command output. Tasks 4 to 7 of the hk-hooks plan rely on the answers here. Every answer carries the command and output that prove it. Where something is not proven, the text says "not proven" and gives the reason.

## Summary of answers

| Question | Answer | Proven |
|---|---|---|
| Pinned hk version and URL | hk 2.15.0, `HK_PKL_URL` below | Yes, the URL downloads and `hk validate` accepts it |
| Template variable for the commit message file | `{{commit_msg_file}}`, which renders as `.git/COMMIT_EDITMSG`, relative to the repository root, and in a linked worktree as an absolute path under `.git/worktrees/<name>/` | Yes |
| `post-commit` under `hooks` | Supported. `hk install` writes `.git/hooks/post-commit` | Yes |
| How a step learns which steps were skipped | Run `hk config get skip_steps` from inside the step. It prints a JSON list that merges the Pkl, git config, and environment sources. There is no template variable. `HK_SKIP_STEPS` reaches the step only when the user set it in the environment | Yes |
| Push options in a pre-push step | Not visible in the environment. The command line options are in the process tree, where `git push -o ...` is the grandparent of the step shell, and the configured ones are readable with `git config --get-all push.pushOption` | Yes |
| Hook firing on amend and rebase | See the matrix under Hooks on amend and rebase | Yes |

None of these answers contradicts the design at `docs/superpowers/specs/2026-12-02-hk-hooks-design.md`. Four points need a design adjustment or a note, and they are listed under Consequences for the design.

## Environment

All experiments ran on the following, installed through `mise.toml`:

- hk 2.15.0 (the installed version and the pinned version are the same, so every experiment ran on 2.15.0).
- pkl 0.33.1.
- git as installed in the workspace, with a throwaway global configuration (`GIT_CONFIG_GLOBAL`) that disables signing.
- A throwaway repository under a directory created with `mktemp -d`, outside `/home/claude/hk-hooks`. No hk hook was installed in `/home/claude/hk-hooks`.

## Step 1: the pinned release and URL

### Which release is latest

The GitHub release page and the GitHub API are blocked for this session. `https://github.com/jdx/hk/releases/latest` returned HTTP 403, and `gh api repos/jdx/hk/releases/latest` reported that GitHub access to the repository is not enabled. I did not work around either block.

The latest stable release was therefore derived, not read from the release page. Four sources agree on 2.15.0. Each command and its output follows, run on 2026-12-03:

- The release page and API are blocked (HTTP 403 and the `gh` refusal).
- The hk documentation site names `v2.15.0` (the other match, `v1.6.4`, is an old version string elsewhere on the page).
- The first entry of `CHANGELOG.md` on the main branch is 2.15.0, dated 2026-11-30.
- `Cargo.toml` on the main branch has `version = "2.15.0"`.
- A release asset exists for `v2.15.0` and not for the higher versions probed.

```text
$ curl -sS -o /dev/null -w '%{http_code}\n' https://github.com/jdx/hk/releases/latest
403
$ gh api repos/jdx/hk/releases/latest --jq .tag_name
{"message":"GitHub access to this repository is not enabled for this session. If this session has an add_repo tool (it may be a deferred tool that has to be loaded first), use it to request access to the repository you need, then retry. If add_repo answers that read access is already available and y
$ curl -sSL https://hk.jdx.dev/ | grep -o "v[0-9]*\.[0-9]*\.[0-9]*" | sort -u
v1.6.4
v2.15.0
$ curl -sSL https://raw.githubusercontent.com/jdx/hk/main/CHANGELOG.md | sed -n 1,4p
# Changelog

## [2.15.0](https://github.com/jdx/hk/compare/v2.14.0..v2.15.0) - 2026-11-30

$ curl -sSL https://raw.githubusercontent.com/jdx/hk/main/Cargo.toml | grep -m1 "^version"
version = "2.15.0"
$ for v in 2.15.0 2.15.1 2.15.2 2.16.0 2.16.1 2.17.0 3.0.0; do printf "%s " $v; curl -sS -o /dev/null -w '%{http_code}\n' -I https://github.com/jdx/hk/releases/download/v$v/hk@$v; done
2.15.0 302
2.15.1 404
2.15.2 404
2.16.0 404
2.16.1 404
2.17.0 404
3.0.0 404
```

Not proven: that 2.15.0 is flagged as a stable (not pre-release) release on GitHub, because the release page is blocked. The version number carries no pre-release suffix, and the documentation site presents it as current. Check the release page before publishing.

### The pinned URL

```text
HK_PKL_URL = package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl
```

The URL downloads and is accepted by hk. This is proven, not only derived:

```text
$ curl -sSL https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0
{
  "name": "hk",
  "packageUri": "package://pkg.pkl-lang.org/github.com/jdx/hk@2.15.0",
  "version": "2.15.0",
  "packageZipUrl": "https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip",
  "packageZipChecksums": {
    "sha256": "e5ebbe31bcd1704ffbb276b29a2ebfaccbbd2c17259559618b94fc8852a0dd04"
  },
  "dependencies": {},
  "sourceCodeUrlScheme": "https://github.com/jdx/hk/blob/2.15.0/pkl%{path}#%{line}-%{endLine}",
  "sourceCode": "https://github.com/jdx/hk",
  "license": "MIT",
  "authors": [
    "jdx <216188+jdx@users.noreply.github.com>"
  ],
  "description": "pkl code for hk"
}
$ curl -sSL -o hk@2.15.0.zip https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip && sha256sum hk@2.15.0.zip
e5ebbe31bcd1704ffbb276b29a2ebfaccbbd2c17259559618b94fc8852a0dd04  hk@2.15.0.zip
$ hk validate   # in the throwaway repository, hk.pkl amends the pinned URL
hk /tmp/tmp.1C2eGwt5Vj/repo/hk.pkl is valid
$ hk --version
hk 2.15.0
$ pkl --version
Pkl 0.33.1 (Linux 7.0.0-1019-azure, native)
```

The package metadata names `https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip`, and the SHA-256 of the downloaded ZIP matches `packageZipChecksums`.

A direct `pkl eval` of the URL fails TLS verification in this workspace when Pkl has an empty package cache, unless it is given the proxy certificate bundle, as `~/.ccr/README.md` directs. Both commands below were re-run with an empty cache directory:

```text
$ pkl eval --cache-dir "$(mktemp -d)" hk.pkl   (empty cache, so the package must be downloaded)
–– Pkl Error ––
Exception when making request `GET https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0`:
Error during SSL handshake with host `github.com`:
unable to find valid certification path to requested target

1 | amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"
    ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
at hk (file:///tmp/tmp.1C2eGwt5Vj/repo/hk.pkl, line 1)

$ pkl eval --cache-dir "$(mktemp -d)" --ca-certificates /root/.ccr/ca-bundle.crt hk.pkl | head -6
min_hk_version = "{{version | truncate(length=1)}}.0.0"
default_branch = null
env {}
exclude = null
fail_fast = null
display_skip_reasons = null
```

The `hk validate` and `hk run` commands in this document succeeded without that option. This does not show that hk handles TLS differently from Pkl, because the Pkl cache was already warm from an earlier `pkl eval --ca-certificates` download when they ran. TLS verification was never disabled.

## Experiment set-up

The throwaway repository used this `hk.pkl`. Every experiment step runs a probe script that appends its arguments, selected environment, and ancestor processes (from `ps`) to a log.

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"

skip_steps = List("pkl-step")

hooks {
  ["prepare-commit-msg"] { steps { ["p-pcm"] { check = "sh $PROBE_SH prepare-commit-msg file={{commit_msg_file}} source={{source}} sha={{sha}} hook_args={{hook_args}}" } } }
  ["commit-msg"] {
    steps {
      ["p-cm"] { check = "sh $PROBE_SH commit-msg file={{commit_msg_file}}" }
      ["p-cfg"] { check = "echo \"SKIPCFG=$(hk config get skip_steps) HOOKS=$(hk config get skip_hooks)\" >> $PROBE_LOG" }
    }
  }
  ["post-commit"] { steps { ["p-pc"] { check = "sh $PROBE_SH post-commit hook_args={{hook_args}}" } } }
  ["pre-push"] { steps { ["p-pp"] { check = "sh $PROBE_SH pre-push hook_args={{hook_args}} stdin={{hook_stdin}}" } } }
}
```

The probe script, which is kept outside the repository:

```sh
#!/bin/sh
# usage: probe.sh LABEL [args...]
log="${PROBE_LOG:?}"
{
  echo "--- step=$1 argv_after_label=[$(shift; printf '%s|' "$@")]"
  echo "cwd=$(pwd)"
  echo "env HK_*/GIT_*:"
  env | grep -E '^(HK_|GIT_(EDITOR|SEQUENCE|REFLOG|INDEX|DIR|PUSH|AUTHOR_DATE))' | sort | sed 's/^/  /'
  echo "all GIT_/HK_/PUSH variable names: $(env | grep -E '^(GIT_|HK_)' | cut -d= -f1 | sort | tr '\n' ' ')"
  echo "ancestors:"
  p=$$
  n=0; while [ "$p" -gt 1 ] && [ $n -lt 7 ]; do n=$((n+1));
    ps -o pid=,ppid=,args= -p "$p" | cut -c1-140 | sed 's/^/  /'
    p=$(ps -o ppid= -p "$p" | tr -d ' ')
    [ -z "$p" ] && break
  done
} >> "$log"

exit 0
```

## Step 2, question 1: the commit message file variable

`{{commit_msg_file}}` carries the path. It renders as the relative path `.git/COMMIT_EDITMSG`, and the step runs with the repository root as its working directory, so the relative path resolves. The `prepare-commit-msg` hook additionally exposes `{{source}}` and `{{sha}}`.

```text
$ git commit -m q1   (hk output, progress lines removed)
❯ p-pcm
  p-pcm – 1 file –  – sh $PROBE_SH prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDITMSG message
✔ p-pcm
❯ p-cm
  p-cm – 1 file –  – sh $PROBE_SH commit-msg file=.git/COMMIT_EDITMSG
✔ p-cm
❯ p-pc
  p-pc – 0 files –  – sh $PROBE_SH post-commit hook_args=
✔ p-pc

$ cat $PROBE_LOG   (commit-msg step only)
--- step=commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|]
cwd=/tmp/tmp.1C2eGwt5Vj/repo
env HK_*/GIT_*:
  GIT_AUTHOR_DATE=@1796261717 +0000
  GIT_EDITOR=:
  GIT_INDEX_FILE=.git/index
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_AUTHOR_DATE GIT_AUTHOR_EMAIL GIT_AUTHOR_NAME GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CONFIG_NOSYSTEM
ancestors:
   6928  6926 sh /tmp/tmp.1C2eGwt5Vj/tools/probe.sh commit-msg file=.git/COMMIT_EDITMSG
SKIPCFG=["pkl-step"] HOOKS=[]
   6926  6919 sh -o errexit -c sh $PROBE_SH commit-msg file=.git/COMMIT_EDITMSG
   6919  6855 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
   6855  6851 git commit -m q1
   6851   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
    132   100 /opt/claude-code/bin/claude mcp serve --transport http --port 28471 --result-format rendered --session-tunnel
    100    96 /bin/sh -c unset _ccr_envelope _ccr_v _ccr_n _ccr_d; IFS= read -r _ccr_envelope || exit 1; exec 9</; flock -w 50 -E 75 9; _ccr_n
```

The `SKIPCFG=` line inside that excerpt comes from the `p-cfg` step, which ran concurrently with `p-cm` and wrote to the same log. It is covered under question 3.

In a linked worktree, the value is an absolute path into the worktree's own git directory. This was captured on 2026-12-03 with a probe step that logs its arguments (`check = "/tmp/probe/probe-step.sh commit-msg {{commit_msg_file}}"`), in a linked worktree made with `git worktree add`:

```text
$ git commit -q --allow-empty -m 'in worktree'   (in the linked worktree /tmp/probe/wt)
$ cat $PROBE_LOG   (owner and last-byte lines removed)
--- step=prepare-commit-msg args=[/tmp/probe/r/.git/worktrees/wt/COMMIT_EDITMSG]
--- step=commit-msg args=[/tmp/probe/r/.git/worktrees/wt/COMMIT_EDITMSG]
$ git rev-parse --git-dir
/tmp/probe/r/.git/worktrees/wt
```

`spec/e2e_spec.sh`, example "adds the digest of the worktree hk.pkl to a commit in a linked worktree", runs a real commit in a linked worktree through the packaged steps and checks that it gets one `Hooks-Config` trailer that git parses, holding the digest of the worktree's `hk.pkl`.

## Step 2, question 2: `post-commit`

`post-commit` can be declared under `hooks`, `hk install` writes its launcher, and the step runs after each commit (see the matrix below). The launcher hands control to hk with `exec`, so the process that git started becomes `hk run post-commit --from-hook`.

```text
$ hk install
hk Installed hk hook: /tmp/tmp.1C2eGwt5Vj/repo/.git/hooks/prepare-commit-msg
hk Installed hk hook: /tmp/tmp.1C2eGwt5Vj/repo/.git/hooks/commit-msg
hk Installed hk hook: /tmp/tmp.1C2eGwt5Vj/repo/.git/hooks/post-commit
hk Installed hk hook: /tmp/tmp.1C2eGwt5Vj/repo/.git/hooks/pre-push
$ ls .git/hooks | grep -v sample
commit-msg
post-commit
pre-push
prepare-commit-msg
$ cat .git/hooks/post-commit
#!/bin/sh
test "${HK:-1}" = "0" || { PATH="$PATH":/root/.local/share/mise/shims; export PATH; exec hk run post-commit --from-hook "$@"; }
```

## Step 2, question 3: knowing which steps were skipped

There is no template variable. A step that uses `{{skip_steps}}` fails to render:

```text
$ # step added: check = "echo TV={{skip_steps}} >> $PROBE_LOG"
$ git commit -m s4
❯ p-tv
  p-tv – p-tv: failed to render command template
✗ p-tv
✗ p-tv – ERROR
hk ERROR commit-msg: hook finished with error: p-tv: failed to render command template
```

`HK_SKIP_STEPS` is inherited by a step only when the user set it in the environment of the git command:

```text
$ HK_SKIP_STEPS=p-pcm,p-pc git commit -m s1
❯ p-cm
❯ p-cfg
✔ p-cfg
✔ p-cm
hk no files to run
$ grep -E "^--- |HK_" $PROBE_LOG
--- step=commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|]
  HK_FROM_REF=
  HK_SKIP_STEPS=p-pcm,p-pc
  HK_TO_REF=
```

When the skip comes from git config, the step sees no `HK_SKIP_*` variable, but `hk config get skip_steps` reports it:

```text
$ git config --local hk.skipSteps gitcfgstep   # no HK_SKIP_STEPS in the environment
$ git commit -m s3
$ grep -E "^--- |  HK_" $PROBE_LOG   (commit-msg step)
--- step=commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|]
  HK_FROM_REF=
  HK_TO_REF=
$ hk config get skip_steps (with that git config set)
["pkl-step","gitcfgstep"]
```

`hk config get skip_steps`, run from inside a step, reports the union of the Pkl `skip_steps`, the git config `hk.skipSteps`, and the `HK_SKIP_STEPS` environment variable. The step for this test ran `hk config get skip_steps` and appended the result to the log:

```text
$ git config --local hk.skipSteps gitcfgstep
$ HK_SKIP_STEPS=envstep git commit -m s2   # hk.pkl also sets skip_steps = List("pkl-step")
$ grep SKIPCFG $PROBE_LOG
SKIPCFG=["pkl-step","gitcfgstep","envstep"] HOOKS=[]
```

Limits of this mechanism:

- It reports configured skips by step id. It does not report steps that hk skipped for other reasons, such as a missing profile, a condition, or no matching files. Not proven for those cases, because the design only needs configured skips.
- The step must be able to run `hk`. In every experiment `hk` was on the step's `PATH`. The installed launcher also appends the mise shims directory to `PATH`.
- `hk config get skip_hooks` reports skipped whole hooks, and prints `[]` when none are set. A skipped hook runs no steps, so a step never needs it.

## Step 2, question 4: push options in a pre-push step

A pre-push step cannot see push options. The environment holds no `GIT_PUSH_OPTION_*` variables, and the arguments are the remote name, the remote URL, and standard input with the ref lines. The push options appear only in the command line of the `git push` process, which is the parent of `hk run pre-push`, and the grandparent of the step shell.

```text
$ git -C remote.git config receive.advertisePushOptions true
$ git push -o skip.ci -o ci.skip origin master
❯ p-pp
  p-pp – 1 file –  – sh $PROBE_SH pre-push hook_args=origin /tmp/tmp.1C2eGwt5Vj/remote.git stdin=refs/heads/master 78571f110c009aeb0369e15f6914d4b7818580c6 refs/hea
✔ p-pp
To /tmp/tmp.1C2eGwt5Vj/remote.git
   21edbbb..78571f1  master -> master

$ cat $PROBE_LOG   (pre-push step; ancestors trimmed to the hk tree)
--- step=pre-push argv_after_label=[hook_args=origin|/tmp/tmp.1C2eGwt5Vj/remote.git|stdin=refs/heads/master|78571f110c009aeb0369e15f6914d4b7818580c6|refs/heads/master|21edbbbf608c6a9f0edbe17
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CONFIG_NOSYSTEM GIT_CONFIG_VALUE_0 GIT_CONFIG_VALUE_1 GIT_CONFIG_VALUE_2 GIT_EDITOR GIT_EXEC_PATH GIT_PREFIX GIT_SSL_CAINFO GIT_TERMINAL_PROMPT HK_FROM_REF HK_TO_REF 
   8165  8162 hk run pre-push --from-hook origin /tmp/tmp.1C2eGwt5Vj/remote.git
   8162  8157 git push -o skip.ci -o ci.skip origin master

$ grep -c PUSH_OPTION $PROBE_LOG
0
```

Push options can also come from the git configuration, as `push.pushOption`, including a value given with `git -c`. The step reads them with `git config --get-all push.pushOption`, because `git -c` values reach child processes through the environment. git sends the configured values only when the command line gives no push option, an empty value clears the values before it, and `--no-push-option` clears the command line options before it. Captured on 2026-12-03 with git 2.43.0: a probe pre-push step that runs `git config --get-all push.pushOption`, and a `pre-receive` hook in the remote that logs what it received:

```text
$ git -c push.pushOption=ci.skip push -q origin HEAD:refs/heads/x   (probe log, trailing blanks removed)
--- step=pre-push args=[]
owner: git -c push.pushOption=ci.skip push -q origin HEAD:refs/heads/x
push.pushOption: [ci.skip,]
$ git -c push.pushOption=ci.skip push -q origin HEAD:refs/heads/a
$ git -c push.pushOption=ci.skip push -q -o other origin HEAD:refs/heads/b
$ git -c push.pushOption=ci.skip -c push.pushOption= push -q origin HEAD:refs/heads/c
$ git -c push.pushOption=ci.skip push -q -o other --no-push-option origin HEAD:refs/heads/d
$ cat /tmp/probe/recv   (one line for each push above, from pre-receive)
received count=1 0=ci.skip 1=
received count=1 0=other 1=
received count=0 0= 1=
received count=1 0=ci.skip 1=
```

A push to a bare remote without `receive.advertisePushOptions` fails after the pre-push step has already run. The pre-push step is the `p-pp` line. The output below was produced by a re-run:

```text
$ git init --bare nopo.git   # receive.advertisePushOptions not set
$ git push -o skip.ci -o ci.skip nopo master
git fatal: ref refs/remotes/origin/HEAD is not a symbolic ref
❯ p-pp
  p-pp – 6 files –  – sh $PROBE_SH pre-push hook_args=nopo /tmp/tmp.fE0lqyAPBv/nopo.git stdin=refs/heads/master 59a4b3bbc28e8ab53b010bb16c46455a63236778 refs/heads/master 00000000000000000000000
✔ p-pp
fatal: the receiving end does not support push options
fatal: the remote end hung up unexpectedly
exit=128
```

Setting `receive.advertisePushOptions true` on the remote, as in the successful push above, lets the push succeed. The option does not affect what the hook sees.

## Step 2, question 5: hooks on a new commit, amend, and rebase

The matrix lists, for every hook that fired, the arguments the step received, the `hk run` process, and the owner. The owner is the parent of the `hk run` process, which is the process that git started to run the hook. Each `hk:` and `owner:` line shows `pid ppid args`, copied from `ps` output in the step.

Setup: `GIT_EDITOR=true` so no editor waits. The history, the `GIT_SEQUENCE_EDITOR` scripts, and every scenario come from the driver script below. The rebase replays two commits (`t1`, `t2`) onto a `main` that has moved ahead of their base, so git performs real cherry-picks rather than a fast-forward. The matrix was produced by running this driver in a fresh throwaway directory (with `tools/probe.sh` and `repo/hk.pkl` as documented above, and hk and pkl on `PATH`), then reducing the log with the extraction script.

Driver script (`sh driver.sh WORKDIR`):

```sh
#!/bin/sh
# Driver for the hook matrix. Usage: driver.sh WORKDIR   (WORKDIR must exist and be empty)
# Requires hk and pkl on PATH, and probe.sh and hk.pkl (as documented) in WORKDIR/tools and WORKDIR/repo.
set -u
W=$1
export PROBE_SH=$W/tools/probe.sh PROBE_LOG=$W/probe.log
export GIT_CONFIG_GLOBAL=$W/gitconfig GIT_CONFIG_NOSYSTEM=1 GIT_EDITOR=true
printf '[user]\n name = T\n email = t@example.invalid\n[commit]\n gpgsign = false\n[init]\n defaultBranch = main\n' > "$W/gitconfig"
cat > "$W/tools/seq-reword.sh" <<'E2'
#!/bin/sh
sed -i '1s/^pick/reword/' "$1"
E2
cat > "$W/tools/seq-edit.sh" <<'E2'
#!/bin/sh
sed -i '1s/^pick/edit/' "$1"
E2
chmod +x "$W"/tools/*.sh
cd "$W/repo" || exit 1
git init -q .
# History: base commit, then main moves ahead (diverged base), topic holds two commits on the base.
echo base > base.txt; git add base.txt hk.pkl; git commit -q --no-verify -m base
git checkout -q -b topic
echo t1 > t1.txt; git add t1.txt; git commit -q --no-verify -m t1
echo t2 > t2.txt; git add t2.txt; git commit -q --no-verify -m t2
TOPIC=$(git rev-parse topic)
git checkout -q -B main "$(git rev-list --max-parents=0 HEAD)"
echo ahead > ahead.txt; git add ahead.txt; git commit -q --no-verify -m ahead
hk install >/dev/null 2>&1
run() { echo "##### SCENARIO: $1" >> "$PROBE_LOG"; shift; "$@" > "$W/last.out" 2>&1; echo "exit=$?" >> "$PROBE_LOG"; }
reset() { git rebase --abort >/dev/null 2>&1; git checkout -q -B topic "$TOPIC"; }
: > "$PROBE_LOG"
git checkout -q main
echo n > n.txt; git add n.txt
run "1 new commit: git commit -m new" git commit -m new
echo n2 >> n.txt; git add n.txt
run "2a amend: git commit --amend (editor)" git commit --amend
run "2b amend: git commit --amend --no-edit" git commit --amend --no-edit
reset; GIT_SEQUENCE_EDITOR=true run "3 rebase pick: git rebase -i main (both picks)" git rebase -i main
reset; GIT_SEQUENCE_EDITOR="$W/tools/seq-reword.sh" run "4 rebase reword (first commit reworded, second picked)" git rebase -i main
reset; GIT_SEQUENCE_EDITOR="$W/tools/seq-edit.sh" run "5a rebase edit (first commit; stops)" git rebase -i main
run "5b git commit --amend (during edit stop)" git commit --amend
GIT_SEQUENCE_EDITOR=true run "5c git rebase --continue" git rebase --continue
```

Extraction script (`sh extract.sh WORKDIR/probe.log`):

```sh
#!/bin/sh
# Reduce probe.log to the matrix: per hook, the arguments, the hk process, and its parent (the owner).
awk '/^#####/{print ""; print $0; next}
/^--- /{split($0,a," argv_after_label="); print a[1] "  args=" a[2]; next}
/^ +[0-9]+ +[0-9]+ +hk run/{print "    hk:    " substr($0,1,130); getline; print "    owner: " substr($0,1,130)}' "$1"
```

Raw log for one scenario (scenario 4, rebase reword), exactly as the probe wrote it, with each line cut to 160 columns. The matrix lines for this scenario are derived from it: each `--- step=` line gives the step and arguments, and the `hk run` line and the line after it give the `hk:` and `owner:` lines.

```text
##### SCENARIO: 4 rebase reword (first commit reworded, second picked)
--- step=prepare-commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_EDITOR=:
  GIT_INDEX_FILE=.git/index
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CON
ancestors:
   9828  9827 sh /tmp/tmp.py94H34DQ6/tools/probe.sh prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDIT
   9827  9820 sh -o errexit -c sh $PROBE_SH prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDITMSG mess
   9820  9817 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
    132   100 /opt/claude-code/bin/claude mcp serve --transport http --port 28471 --result-format rendered --session-tunnel
--- step=post-commit argv_after_label=[hook_args=|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_EDITOR=:
  GIT_INDEX_FILE=.git/index
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CON
ancestors:
   9891  9890 sh /tmp/tmp.py94H34DQ6/tools/probe.sh post-commit hook_args=
   9890  9883 sh -o errexit -c sh $PROBE_SH post-commit hook_args=
   9883  9817 hk run post-commit --from-hook
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
    132   100 /opt/claude-code/bin/claude mcp serve --transport http --port 28471 --result-format rendered --session-tunnel
--- step=prepare-commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_AUTHOR_DATE=@1796261936 +0000
  GIT_EDITOR=true
  GIT_INDEX_FILE=.git/index
  GIT_REFLOG_ACTION=rebase (reword)
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_AUTHOR_DATE GIT_AUTHOR_EMAIL GIT_AUTHOR_NAME GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFI
ancestors:
   9955  9954 sh /tmp/tmp.py94H34DQ6/tools/probe.sh prepare-commit-msg file=.git/COMMIT_EDITMSG source=commit sha=HEAD hook_args=.git/COMMIT_E
   9954  9947 sh -o errexit -c sh $PROBE_SH prepare-commit-msg file=.git/COMMIT_EDITMSG source=commit sha=HEAD hook_args=.git/COMMIT_EDITMSG c
   9947  9946 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
   9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
--- step=commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_AUTHOR_DATE=@1796261936 +0000
  GIT_EDITOR=true
  GIT_INDEX_FILE=.git/index
  GIT_REFLOG_ACTION=rebase (reword)
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_AUTHOR_DATE GIT_AUTHOR_EMAIL GIT_AUTHOR_NAME GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFI
ancestors:
  10020 10018 sh /tmp/tmp.py94H34DQ6/tools/probe.sh commit-msg file=.git/COMMIT_EDITMSG
SKIPCFG=["pkl-step"] HOOKS=[]
  10018 10011 sh -o errexit -c sh $PROBE_SH commit-msg file=.git/COMMIT_EDITMSG
  10011  9946 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
   9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
--- step=post-commit argv_after_label=[hook_args=|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_AUTHOR_DATE=@1796261936 +0000
  GIT_EDITOR=true
  GIT_INDEX_FILE=.git/index
  GIT_REFLOG_ACTION=rebase (reword)
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_AUTHOR_DATE GIT_AUTHOR_EMAIL GIT_AUTHOR_NAME GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFI
ancestors:
  10090 10089 sh /tmp/tmp.py94H34DQ6/tools/probe.sh post-commit hook_args=
  10089 10082 sh -o errexit -c sh $PROBE_SH post-commit hook_args=
  10082  9946 hk run post-commit --from-hook
   9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
--- step=prepare-commit-msg argv_after_label=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_EDITOR=:
  GIT_INDEX_FILE=.git/index
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CON
ancestors:
  10153 10152 sh /tmp/tmp.py94H34DQ6/tools/probe.sh prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDIT
  10152 10145 sh -o errexit -c sh $PROBE_SH prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDITMSG mess
  10145  9817 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
    132   100 /opt/claude-code/bin/claude mcp serve --transport http --port 28471 --result-format rendered --session-tunnel
--- step=post-commit argv_after_label=[hook_args=|]
cwd=/tmp/tmp.py94H34DQ6/repo
env HK_*/GIT_*:
  GIT_EDITOR=:
  GIT_INDEX_FILE=.git/index
  GIT_SEQUENCE_EDITOR=/tmp/tmp.py94H34DQ6/tools/seq-reword.sh
  HK_FROM_REF=
  HK_TO_REF=
all GIT_/HK_/PUSH variable names: GIT_ASKPASS GIT_CHERRY_PICK_HELP GIT_CONFIG_COUNT GIT_CONFIG_GLOBAL GIT_CONFIG_KEY_0 GIT_CONFIG_KEY_1 GIT_CONFIG_KEY_2 GIT_CON
ancestors:
  10216 10215 sh /tmp/tmp.py94H34DQ6/tools/probe.sh post-commit hook_args=
  10215 10208 sh -o errexit -c sh $PROBE_SH post-commit hook_args=
  10208  9817 hk run post-commit --from-hook
   9817  8926 git rebase -i main
   8926  8916 sh /tmp/hkdocs/driver.sh /tmp/tmp.py94H34DQ6
   8916   132 /usr/bin/zsh -c source /root/.claude/shell-snapshots/snapshot-zsh-1796261272185-rblfb2.sh 2>/dev/null || true && \builtin export
    132   100 /opt/claude-code/bin/claude mcp serve --transport http --port 28471 --result-format rendered --session-tunnel
exit=0
```

The reduced matrix for all scenarios. Each `hk:` and `owner:` line shows `pid ppid args`. The owner is the parent of the `hk run` process, which is the process that git started to run the hook.

```text
 
##### SCENARIO: 1 new commit: git commit -m new
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:       8963  8962 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    8962  8926 git commit -m new
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:       9026  8962 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner:    8962  8926 git commit -m new
--- step=post-commit  args=[hook_args=|]
    hk:       9097  8962 hk run post-commit --from-hook
    owner:    8962  8926 git commit -m new
 
##### SCENARIO: 2a amend: git commit --amend (editor)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:       9162  9161 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner:    9161  8926 git commit --amend
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:       9226  9161 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner:    9161  8926 git commit --amend
--- step=post-commit  args=[hook_args=|]
    hk:       9297  9161 hk run post-commit --from-hook
    owner:    9161  8926 git commit --amend
 
##### SCENARIO: 2b amend: git commit --amend --no-edit
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:       9361  9360 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner:    9360  8926 git commit --amend --no-edit
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:       9424  9360 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner:    9360  8926 git commit --amend --no-edit
--- step=post-commit  args=[hook_args=|]
    hk:       9495  9360 hk run post-commit --from-hook
    owner:    9360  8926 git commit --amend --no-edit
 
##### SCENARIO: 3 rebase pick: git rebase -i main (both picks)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:       9562  9560 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    9560  8926 git rebase -i main
--- step=post-commit  args=[hook_args=|]
    hk:       9625  9560 hk run post-commit --from-hook
    owner:    9560  8926 git rebase -i main
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:       9688  9560 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    9560  8926 git rebase -i main
--- step=post-commit  args=[hook_args=|]
    hk:       9751  9560 hk run post-commit --from-hook
    owner:    9560  8926 git rebase -i main
 
##### SCENARIO: 4 rebase reword (first commit reworded, second picked)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:       9820  9817 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    9817  8926 git rebase -i main
--- step=post-commit  args=[hook_args=|]
    hk:       9883  9817 hk run post-commit --from-hook
    owner:    9817  8926 git rebase -i main
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:       9947  9946 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner:    9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:      10011  9946 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner:    9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=post-commit  args=[hook_args=|]
    hk:      10082  9946 hk run post-commit --from-hook
    owner:    9946  9817 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:      10145  9817 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    9817  8926 git rebase -i main
--- step=post-commit  args=[hook_args=|]
    hk:      10208  9817 hk run post-commit --from-hook
    owner:    9817  8926 git rebase -i main
 
##### SCENARIO: 5a rebase edit (first commit; stops)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:      10277 10274 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:   10274  8926 git rebase -i main
--- step=post-commit  args=[hook_args=|]
    hk:      10340 10274 hk run post-commit --from-hook
    owner:   10274  8926 git rebase -i main
 
##### SCENARIO: 5b git commit --amend (during edit stop)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:      10404 10403 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner:   10403  8926 git commit --amend
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:      10468 10403 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner:   10403  8926 git commit --amend
--- step=post-commit  args=[hook_args=|]
    hk:      10539 10403 hk run post-commit --from-hook
    owner:   10403  8926 git commit --amend
 
##### SCENARIO: 5c git rebase --continue
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:      10603 10602 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:   10602  8926 git rebase --continue
--- step=post-commit  args=[hook_args=|]
    hk:      10666 10602 hk run post-commit --from-hook
    owner:   10602  8926 git rebase --continue
```

Reading the matrix:

| Case | prepare-commit-msg | commit-msg | post-commit | Owner of the hook |
|---|---|---|---|---|
| New commit with `-m` | fires, `source=message`, no sha | fires | fires | `git commit -m ...` |
| `git commit --amend`, with or without `--no-edit` | fires, `source=commit`, `sha=HEAD` | fires | fires | `git commit --amend` (plus `--no-edit` when given) |
| Rebase, pick | fires, `source=message` | does not fire | fires | `git rebase -i main` itself, not a `git commit` child |
| Rebase, reword | fires with `source=message` on the replay, then with `source=commit` and `sha=HEAD` on the reword | fires on the reword only | fires on the replay and again on the reword | replay: `git rebase -i main`; reword: a child `/usr/lib/git-core/git commit --amend --no-gpg-sign -e` |
| Rebase, edit, then `git commit --amend` | the edit stop fires with `source=message`; the amend fires with `source=commit`, `sha=HEAD` | amend only | edit stop and amend | edit stop: `git rebase -i main`; amend: the user's `git commit --amend`; `git rebase --continue` owns the later pick |

For `prepare-commit-msg`, hk passes the message file, then the source (`message` or `commit`), then the commit when the source is `commit`. For `commit-msg` it passes only the file. For `post-commit` it passes nothing.

### `--no-verify`

`git commit --no-verify` and `git commit -n` skip `commit-msg` but still run `prepare-commit-msg` and `post-commit`. This is why a check for `--no-verify` belongs in `prepare-commit-msg`. The process that owns the hook has the flag in its command line:

```text
$ git commit --no-verify -m nv   (hooks that fired, with hk and owner process)
--- step=prepare-commit-msg
    hk:       8021  8020 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    8020  7675 git commit --no-verify -m nv
--- step=post-commit
    hk:       8085  8020 hk run post-commit --from-hook
    owner:    8020  7675 git commit --no-verify -m nv
```

The same holds for `-n`. A probe repository with one step for each of `prepare-commit-msg` and `commit-msg`, on 2026-12-03 (only `prepare-commit-msg` fired):

```text
$ git commit --allow-empty -n -m nflag   (probe log, trailing blanks removed)
--- step=prepare-commit-msg args=[.git/COMMIT_EDITMSG]
owner: git commit -q --allow-empty -n -m nflag
owner parent: /bin/sh
```

### Merges and pulls

A merge that makes a merge commit runs `prepare-commit-msg` and `commit-msg` with the message file `.git/MERGE_MSG`. With `--no-verify`, `commit-msg` is skipped and `prepare-commit-msg` still runs, owned by `git merge`. `git pull` runs a child `git merge`, passes `--no-verify` on to it, and that child owns the hook, with `git` as its parent. git writes `MERGE_MSG` without a final newline: the probe printed the last byte of the message file, and for the merge it is the closing quote of `Merge branch 'topic'`. Captured on 2026-12-03 with the same probe steps:

```text
$ git merge --no-ff --no-verify -m mergemsg topic   (probe log, trailing blanks removed)
--- step=prepare-commit-msg args=[.git/MERGE_MSG]
owner: git merge -q --no-ff --no-verify -m mergemsg topic
owner parent: /bin/sh
$ git merge --no-ff topic (default message)
--- step=prepare-commit-msg args=[.git/MERGE_MSG]
owner: git merge -q --no-ff topic
owner parent: /bin/sh
--- step=commit-msg args=[.git/MERGE_MSG]
owner: git merge -q --no-ff topic
owner parent: /bin/sh
file=.git/MERGE_MSG lastbyte=[']
$ git pull --no-ff --no-verify origin topic
--- step=prepare-commit-msg args=[.git/MERGE_MSG]
owner: /usr/lib/git-core/git merge -q --no-ff --no-verify FETCH_HEAD
owner parent: git
```

Before the fix, a trailer step on a message with no final newline joined the trailer to the subject paragraph, and an abandoned message (comments only) became a commit whose whole message was the trailer. The failing `spec/e2e_spec.sh` run before the fix showed, for example:

```text
expected: "subject=mergemsg parsed=1 lines=1"
     got: "subject=mergemsg Hooks-Config: d0a0eaed210758b774093daec0ef46cffabb8d613b0d6b416051ed7322c9466f parsed=0 lines=1"
expected: "rc=nonzero commits=0"
     got: "rc=0 commits=1"
```

### How hk labels step output

hk prints the start of a step command next to each line of the step's output. A blocking step command used to start with the process-tree library, whose first line is a shellcheck directive, so that directive labelled the output. The command now starts with a title comment. Before and after, from `git commit --allow-empty -n -m x` in a repository that runs only `block-no-verify` (first label line of each run):

```text
  block-no-verify – 1 file –  – # shellcheck shell=sh
  block-no-verify – 1 file –  – # block-no-verify: rejects a commit, merge, or pull made with --no-verify
```

hk prints more of the command after that first line, so the library text still follows the title in the hk output.

## Passing the message file path to a step safely

Task 4 verified how a step can receive `{{commit_msg_file}}` without the rendered path becoming shell code. The command template has no shell quoting filter in hk 2.15.0. Each of `shell_quote`, `shell_escape`, `shell_join`, and `quote` was tried in a step command:

```text
$ # step check = "set -- {{ commit_msg_file | shell_quote }}" (the same error for shell_escape and shell_join)
✗ add-config-trailer – ERROR
hk ERROR commit-msg: hook finished with error: add-config-trailer: failed to render command template

Caused by:
    error: Unknown filter `shell_quote`
     --> __tera_one_off:1:29
```

Interpolating the path inside single quotes is unsafe, because a path holding a single quote ends the quotation. The step `env` mapping is templated and reaches the process as an environment variable, so the path never passes through the shell parser. The step sets `env { ["HK_HOOKS_MESSAGE_FILE"] = "{{commit_msg_file}}" }` and the command begins with `set -- "$HK_HOOKS_MESSAGE_FILE"`. Real hk, given a message file named `it's $(touch PWNED) file`:

```text
$ hk run commit-msg --from-hook "it's \$(touch PWNED) file"
✔ add-config-trailer
✔ add-skipped-trailer
$ cat "it's \$(touch PWNED) file"
subj

Hooks-Config: 99149e287035225b22a80e50431e1166d7b6b6a021f4e3dee9bdb245c0f2bd3c
Hooks-Skipped: a
Hooks-Skipped: b
$ ls
hk.pkl
it's $(touch PWNED) file
```

No file named `PWNED` exists afterwards. The scripts also refuse a message file that is not a regular file.

### Serialising steps that edit the same file

hk runs the steps of a hook in parallel unless told otherwise. The step field `exclusive = true` ("blocks other steps from starting until this one finishes", from the `Config.pkl` doc comment) is set on both trailer steps, because both rewrite the message file in place. The `depends` field would also serialise them but names another step, which breaks a user who enables only one of the two. With both steps exclusive and a non-empty skip list (`git config hk.skipSteps b,a`), real hk output was the run above: one `Hooks-Config` and one each of `Hooks-Skipped: a` and `Hooks-Skipped: b`. A race cannot be proven absent by output alone, so the guarantee rests on the documented meaning of `exclusive`.

## Resolving a package:// import from a local build

Task 7 built the package locally and consumed it through real hk. The findings below decide how any test (and the Task 8 publication) must treat package URLs. Outputs were captured on 2026-12-03 with hk 2.15.0 and pkl 0.33.1.

### hk does not use pkl for hk.pkl, and it ignores `packageZipUrl`

hk evaluates `hk.pkl` with an embedded evaluator (pklr), not with the `pkl` CLI. For a `package://host/path@version` import it requests `https://host/path@version.zip`, derived from the package URI. It does not read the metadata JSON, so the `packageZipUrl` in the package metadata is ignored. With no cached ZIP, `hk install` failed on the placeholder host:

```text
$ XDG_CACHE_HOME=$(mktemp -d) hk install   (hk.pkl imports package://example.invalid/hk-hooks@0.1.0#/src/Hooks.pkl)
      Error output:
      Eval error: HTTP fetch failed for https://example.invalid/hk-hooks@0.1.0.zip: error sending request for url (https://example.invalid/hk-hooks@0.1.0.zip)
```

Consequence for Task 8: the real `baseUri` must serve the ZIP at exactly `https://<host>/<path>@<version>.zip`, because hk ignores `packageZipUrl`. A `packageZipUrl` that differs from that URL (as the placeholder one does) works for the `pkl` CLI and fails for hk.

### hk's package cache layout

hk caches each downloaded ZIP under `$XDG_CACHE_HOME/pklr/packages` (default `~/.cache/pklr/packages`), named by the 64-bit FNV-1a hash of the ZIP URL as 16 lower-case hexadecimal digits. A `.url` file with the same stem holds the URL. The hash was derived, then checked against the file hk wrote:

```text
$ ls -l /root/.cache/pklr/packages
-rw-r--r-- 1 root root     65 Dec  3 01:32 485cf212426096d5.url
-rw-r--r-- 1 root root 181778 Dec  3 01:32 485cf212426096d5.zip
$ cat /root/.cache/pklr/packages/485cf212426096d5.url
https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip
$ fnv1a64 https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip   (the function in spec/e2e_spec.sh)
485cf212426096d5
```

hk reads a ZIP placed there without any network request. Whether hk verifies a ZIP against the published metadata checksum is not proven: a ZIP built locally was accepted, but no published metadata existed for it, so there was nothing to check against. `spec/e2e_spec.sh` computes the hash in POSIX shell arithmetic, checks it against the real file name (`hash_selfcheck`), and fails with the expected and found names if hk changes its naming.

### The pkl CLI uses a different cache, set with `--cache-dir`

The `pkl` CLI keeps packages under `<cache-dir>/package-2/<host>/<path>/<name>@<version>/<name>@<version>.{json,zip}`, with the metadata JSON and the ZIP side by side:

```text
$ find /root/.cache/pkl/package-2 -type f
/root/.cache/pkl/package-2/github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0/hk@2.15.0.zip
/root/.cache/pkl/package-2/github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0/hk@2.15.0.json
```

The `PKL_CACHE_DIR` variable is not honoured by pkl 0.33.1. With that variable set to a pre-seeded cache and no `--cache-dir`, pkl went to the network for the package metadata:

```text
Exception when making request `GET https://example.invalid/hk-hooks@0.1.0`:
Tunnel failed, got: 502
```

Passing `--cache-dir <dir>` made the same evaluation succeed from the cache. The string `PKL_CACHE_DIR` does appear in the hk binary, but it did not make hk's evaluator read a pkl-layout cache.

### The packaged relative read works

With the built ZIP in both caches, `hk install` accepted `hk.pkl` importing `package://example.invalid/hk-hooks@0.1.0#/src/Hooks.pkl`, and real commits ran the packaged scripts (one `Hooks-Config` trailer per commit). So a relative `read()` inside a package ZIP resolves correctly in pkl and in hk's evaluator.

### The ZIP contents

The `exclude` list in `PklProject` leaves out `docs/**`, `spec/**`, `tests/**`, `mise.toml`, and hidden files and directories (`.*/**`). The ZIP holds `src/`, the licence files, and the README, 15 entries in all:

```text
$ pkl project package . --skip-publish-check --output-path "$out"
$ unzip -Z1 "$out/hk-hooks@0.1.0.zip" | cut -d/ -f1 | sort | uniq -c
      1 LICENSE
      1 NOTICE
      1 README.md
     12 src
$ unzip -Z1 "$out/hk-hooks@0.1.0.zip" | wc -l
15
```

The scripts are read with relative `read()` calls, so all of `src/`, including `src/scripts/lib/`, stays in the ZIP. The end-to-end spec needs only `src/`.

## Consequences for the design

None of the answers contradicts the design. These points need attention in the later tasks:

1. **Skipped steps.** `add-skipped-trailer` cannot read a template variable or rely on `HK_SKIP_STEPS`, which is empty when the skip comes from git config or Pkl. It should run `hk config get skip_steps` and parse the JSON list. The design assumption "hk exposes the set of skipped steps to a running step in some form" holds, but in this form. The script needs `hk` on `PATH`, and the parser must cope with the JSON list format shown above (`[]` when empty).
2. **Rebase and amend.** `commit-msg` does not fire for a rebase pick, so the trailer steps leave replayed commits untouched. `commit-msg` and `post-commit` fire again on `git commit --amend`, so the trailer scripts must be idempotent. `post-commit` fires after every replayed pick, so `remove-ssh-signing-key` runs many times in a rebase, and `add-ssh-signing-key` (a `commit-msg` step) does not run for picks.
3. **Process tree.** The hook owner is the git process that is the direct parent of `hk run`. Under `git commit` it carries `--no-verify`, `-n`, and `--amend`. Under `git push` it carries the `-o` push options. For a rebase reword, the owner is a child `git commit --amend --no-gpg-sign -e` of `git rebase`. A step shell adds two levels between the script and `hk run` (`sh -o errexit -c ...`, then the script), so a walk from a script starts two parents below `hk run`, and `hk run`'s parent is the git process.
4. **Relative path.** `{{commit_msg_file}}` is relative to the repository root in the main worktree, and absolute in a linked worktree. The scripts should not change directory before reading it.

## Not proven

- That GitHub flags 2.15.0 as a stable release, because the release page is blocked.
- Skip reporting for steps skipped by profile, condition, or file selection.
- Whether hk verifies a downloaded package ZIP against the published metadata checksum.
- The comment character that the trailer steps use when `core.commentChar` is `auto`.
- Behaviour of `hk config get skip_steps` when `hk.local.pkl` or the user configuration also sets skips. The command help states that all sources are merged, and the union of Pkl, git config, and environment is proven above.
