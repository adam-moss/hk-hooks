---
title: hk behaviour record
subtitle: Verified behaviour of hk 2.15.0 and 2.18.0 and the pinned package URL
description: Reference record of the hk behaviour that the repo-policy-pack package depends on, with the command output that proves each answer.
owner: Adam Moss
diataxis_type: reference
icon: lucide/microscope
---

# Hk behaviour record

This document records what hk does, as shown by real command output. Tasks 4 to
7 of the repo-policy-pack plan rely on the answers here. Every answer carries
the command and output that prove it. Where something is not proven, the text
says "not proven" and gives the reason.

The package was named hk-hooks when these experiments ran, so the original
commands, URLs, and variables used that name and the `HK_HOOKS_` prefix. They
are quoted here with the current name, repo-policy-pack, and the
`REPO_POLICY_PACK_` prefix, so that they match the repository. A path that
names the directory the experiments ran in keeps its original name, because
that directory still exists.

hk prints an en-dash between the fields of its progress lines. The output is
quoted here with each en-dash replaced by a hyphen, because the repository
allows no Unicode punctuation (`mise run lint:punctuation`). Apart from those
hyphens and the package name, nothing in the quoted output was changed.

## Summary of answers

| Question                                      | Answer                                                                                                                                                                                                                                            | Proven                                              |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| Pinned hk version and URL                     | hk 2.15.0, `HK_PKL_URL` below                                                                                                                                                                                                                     | Yes, the URL downloads and `hk validate` accepts it |
| Template variable for the commit message file | `{{commit_msg_file}}`, which renders as `.git/COMMIT_EDITMSG`, relative to the repository root, and in a linked worktree as an absolute path under `.git/worktrees/<name>/`                                                                       | Yes                                                 |
| `post-commit` under `hooks`                   | Supported. `hk install` writes `.git/hooks/post-commit`                                                                                                                                                                                           | Yes                                                 |
| How a step learns which steps were skipped    | Run `hk config get skip_steps` from inside the step. It prints a JSON list that merges the Pkl, git config, and environment sources. There is no template variable. `HK_SKIP_STEPS` reaches the step only when the user set it in the environment | Yes                                                 |
| Push options in a pre-push step               | Not visible in the environment. The command line options are in the process tree, where `git push -o ...` is the grandparent of the step shell, and the configured ones are readable with `git config --get-all push.pushOption`                  | Yes                                                 |
| Hook firing on amend and rebase               | See the matrix under Hooks on amend and rebase                                                                                                                                                                                                    | Yes                                                 |

None of these answers contradicts the design at
`docs/explanation/design/2026-12-02-repo-policy-pack-design.md`. Four points
need a design adjustment or a note, and they are listed under Consequences for
the design.

## Environment

All experiments ran on the following, installed through `mise.toml`:

- hk 2.15.0 (the installed version and the pinned version are the same, so every
  experiment ran on 2.15.0).
- pkl 0.33.1.
- git as installed in the workspace, with a throwaway global configuration
  (`GIT_CONFIG_GLOBAL`) that disables signing.
- A throwaway repository under a directory created with `mktemp -d`, outside
  `/home/claude/hk-hooks`. No hk hook was installed in `/home/claude/hk-hooks`.

## Step 1: the pinned release and URL

### Which release is latest

The GitHub release page and the GitHub API are blocked for this session.
`https://github.com/jdx/hk/releases/latest` returned HTTP 403, and
`gh api repos/jdx/hk/releases/latest` reported that GitHub access to the
repository is not enabled. I did not work around either block.

The latest stable release was therefore derived, not read from the release page.
Four sources agree on 2.15.0. Each command and its output follows, run on
2026-12-03:

- The release page and API are blocked (HTTP 403 and the `gh` refusal).
- The hk documentation site names `v2.15.0` (the other match, `v1.6.4`, is an
  old version string elsewhere on the page).
- The first entry of `CHANGELOG.md` on the main branch is 2.15.0, dated
  2026-11-30.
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

Not proven: that 2.15.0 is flagged as a stable (not pre-release) release on
GitHub, because the release page is blocked. The version number carries no
pre-release suffix, and the documentation site presents it as current. Check the
release page before publishing.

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

The package metadata names
`https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip`, and the
SHA-256 of the downloaded ZIP matches `packageZipChecksums`.

A direct `pkl eval` of the URL fails TLS verification in this workspace when Pkl
has an empty package cache, unless it is given the proxy certificate bundle, as
`~/.ccr/README.md` directs. Both commands below were re-run with an empty cache
directory:

```text
$ pkl eval --cache-dir "$(mktemp -d)" hk.pkl   (empty cache, so the package must be downloaded)
-- Pkl Error --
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

The `hk validate` and `hk run` commands in this document succeeded without that
option. This does not show that hk handles TLS differently from Pkl, because the
Pkl cache was already warm from an earlier `pkl eval --ca-certificates` download
when they ran. TLS verification was never disabled.

## Experiment set-up

The throwaway repository used this `hk.pkl`. Every experiment step runs a probe
script that appends its arguments, selected environment, and ancestor processes
(from `ps`) to a log.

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

`{{commit_msg_file}}` carries the path. It renders as the relative path
`.git/COMMIT_EDITMSG`, and the step runs with the repository root as its working
directory, so the relative path resolves. The `prepare-commit-msg` hook
additionally exposes `{{source}}` and `{{sha}}`.

```text
$ git commit -m q1   (hk output, progress lines removed)
❯ p-pcm
  p-pcm - 1 file -  - sh $PROBE_SH prepare-commit-msg file=.git/COMMIT_EDITMSG source=message sha= hook_args=.git/COMMIT_EDITMSG message
✔ p-pcm
❯ p-cm
  p-cm - 1 file -  - sh $PROBE_SH commit-msg file=.git/COMMIT_EDITMSG
✔ p-cm
❯ p-pc
  p-pc - 0 files -  - sh $PROBE_SH post-commit hook_args=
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

The `SKIPCFG=` line inside that excerpt comes from the `p-cfg` step, which ran
concurrently with `p-cm` and wrote to the same log. It is covered under question
3.

In a linked worktree, the value is an absolute path into the worktree's own git
directory. This was captured on 2026-12-03 with a probe step that logs its
arguments (`check = "/tmp/probe/probe-step.sh commit-msg {{commit_msg_file}}"`),
in a linked worktree made with `git worktree add`:

```text
$ git commit -q --allow-empty -m 'in worktree'   (in the linked worktree /tmp/probe/wt)
$ cat $PROBE_LOG   (owner and last-byte lines removed)
--- step=prepare-commit-msg args=[/tmp/probe/r/.git/worktrees/wt/COMMIT_EDITMSG]
--- step=commit-msg args=[/tmp/probe/r/.git/worktrees/wt/COMMIT_EDITMSG]
$ git rev-parse --git-dir
/tmp/probe/r/.git/worktrees/wt
```

`spec/e2e_spec.sh`, example "adds the digest of the worktree hk.pkl to a commit
in a linked worktree", runs a real commit in a linked worktree through the
packaged steps and checks that it gets one `Hooks-Config` trailer that git
parses, holding the digest of the worktree's `hk.pkl`.

## Step 2, question 2: `post-commit`

`post-commit` can be declared under `hooks`, `hk install` writes its launcher,
and the step runs after each commit (see the matrix below). The launcher hands
control to hk with `exec`, so the process that git started becomes
`hk run post-commit --from-hook`.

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

There is no template variable. A step that uses `{{skip_steps}}` fails to
render:

```text
$ # step added: check = "echo TV={{skip_steps}} >> $PROBE_LOG"
$ git commit -m s4
❯ p-tv
  p-tv - p-tv: failed to render command template
✗ p-tv
✗ p-tv - ERROR
hk ERROR commit-msg: hook finished with error: p-tv: failed to render command template
```

`HK_SKIP_STEPS` is inherited by a step only when the user set it in the
environment of the git command:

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

When the skip comes from git config, the step sees no `HK_SKIP_*` variable, but
`hk config get skip_steps` reports it:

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

`hk config get skip_steps`, run from inside a step, reports the union of the Pkl
`skip_steps`, the git config `hk.skipSteps`, and the `HK_SKIP_STEPS` environment
variable. The step for this test ran `hk config get skip_steps` and appended the
result to the log:

```text
$ git config --local hk.skipSteps gitcfgstep
$ HK_SKIP_STEPS=envstep git commit -m s2   # hk.pkl also sets skip_steps = List("pkl-step")
$ grep SKIPCFG $PROBE_LOG
SKIPCFG=["pkl-step","gitcfgstep","envstep"] HOOKS=[]
```

Limits of this mechanism:

- It reports configured skips by step id. It does not report steps that hk
  skipped for other reasons, such as a missing profile, a condition, or no
  matching files. Not proven for those cases, because the design only needs
  configured skips.
- The step must be able to run `hk`. In every experiment `hk` was on the step's
  `PATH`. The installed launcher also appends the mise shims directory to
  `PATH`.
- `hk config get skip_hooks` reports skipped whole hooks, and prints `[]` when
  none are set. A skipped hook runs no steps, so a step never needs it.

## Step 2, question 4: push options in a pre-push step

A pre-push step cannot see push options. The environment holds no
`GIT_PUSH_OPTION_*` variables, and the arguments are the remote name, the remote
URL, and standard input with the ref lines. The push options appear only in the
command line of the `git push` process, which is the parent of
`hk run pre-push`, and the grandparent of the step shell.

```text
$ git -C remote.git config receive.advertisePushOptions true
$ git push -o skip.ci -o ci.skip origin master
❯ p-pp
  p-pp - 1 file -  - sh $PROBE_SH pre-push hook_args=origin /tmp/tmp.1C2eGwt5Vj/remote.git stdin=refs/heads/master 78571f110c009aeb0369e15f6914d4b7818580c6 refs/hea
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

Push options can also come from the git configuration, as `push.pushOption`,
including a value given with `git -c`. The step reads them with
`git config --get-all push.pushOption`, because `git -c` values reach child
processes through the environment. git sends the configured values only when the
command line gives no push option, an empty value clears the values before it,
and `--no-push-option` clears the command line options before it. Captured on
2026-12-03 with git 2.43.0: a probe pre-push step that runs
`git config --get-all push.pushOption`, and a `pre-receive` hook in the remote
that logs what it received:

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

A push to a bare remote without `receive.advertisePushOptions` fails after the
pre-push step has already run. The pre-push step is the `p-pp` line. The output
below was produced by a re-run:

```text
$ git init --bare nopo.git   # receive.advertisePushOptions not set
$ git push -o skip.ci -o ci.skip nopo master
git fatal: ref refs/remotes/origin/HEAD is not a symbolic ref
❯ p-pp
  p-pp - 6 files -  - sh $PROBE_SH pre-push hook_args=nopo /tmp/tmp.fE0lqyAPBv/nopo.git stdin=refs/heads/master 59a4b3bbc28e8ab53b010bb16c46455a63236778 refs/heads/master 00000000000000000000000
✔ p-pp
fatal: the receiving end does not support push options
fatal: the remote end hung up unexpectedly
exit=128
```

Setting `receive.advertisePushOptions true` on the remote, as in the successful
push above, lets the push succeed. The option does not affect what the hook
sees.

## Step 2, question 5: hooks on a new commit, amend, and rebase

The matrix lists, for every hook that fired, the arguments the step received,
the `hk run` process, and the owner. The owner is the parent of the `hk run`
process, which is the process that git started to run the hook. Each `hk:` and
`owner:` line shows `pid ppid args`, copied from `ps` output in the step.

Setup: `GIT_EDITOR=true` so no editor waits. The history, the
`GIT_SEQUENCE_EDITOR` scripts, and every scenario come from the driver script
below. The rebase replays two commits (`t1`, `t2`) onto a `main` that has moved
ahead of their base, so git performs real cherry-picks rather than a
fast-forward. The matrix was produced by running this driver in a fresh
throwaway directory (with `tools/probe.sh` and `repo/hk.pkl` as documented
above, and hk and pkl on `PATH`), then reducing the log with the extraction
script.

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

Raw log for one scenario (scenario 4, rebase reword), exactly as the probe wrote
it, with each line cut to 160 columns. The matrix lines for this scenario are
derived from it: each `--- step=` line gives the step and arguments, and the
`hk run` line and the line after it give the `hk:` and `owner:` lines.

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

The reduced matrix for all scenarios. Each `hk:` and `owner:` line shows
`pid ppid args`. The owner is the parent of the `hk run` process, which is the
process that git started to run the hook.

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

| Case                                              | prepare-commit-msg                                                                                | commit-msg               | post-commit                                 | Owner of the hook                                                                                                    |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------------- | ------------------------ | ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| New commit with `-m`                              | fires, `source=message`, no sha                                                                   | fires                    | fires                                       | `git commit -m ...`                                                                                                  |
| `git commit --amend`, with or without `--no-edit` | fires, `source=commit`, `sha=HEAD`                                                                | fires                    | fires                                       | `git commit --amend` (plus `--no-edit` when given)                                                                   |
| Rebase, pick                                      | fires, `source=message`                                                                           | does not fire            | fires                                       | `git rebase -i main` itself, not a `git commit` child                                                                |
| Rebase, reword                                    | fires with `source=message` on the replay, then with `source=commit` and `sha=HEAD` on the reword | fires on the reword only | fires on the replay and again on the reword | replay: `git rebase -i main`; reword: a child `/usr/lib/git-core/git commit --amend --no-gpg-sign -e`                |
| Rebase, edit, then `git commit --amend`           | the edit stop fires with `source=message`; the amend fires with `source=commit`, `sha=HEAD`       | amend only               | edit stop and amend                         | edit stop: `git rebase -i main`; amend: the user's `git commit --amend`; `git rebase --continue` owns the later pick |

For `prepare-commit-msg`, hk passes the message file, then the source (`message`
or `commit`), then the commit when the source is `commit`. For `commit-msg` it
passes only the file. For `post-commit` it passes nothing.

### `--no-verify`

`git commit --no-verify` and `git commit -n` skip `commit-msg` but still run
`prepare-commit-msg` and `post-commit`. This is why a check for `--no-verify`
belongs in `prepare-commit-msg`. The process that owns the hook has the flag in
its command line:

```text
$ git commit --no-verify -m nv   (hooks that fired, with hk and owner process)
--- step=prepare-commit-msg
    hk:       8021  8020 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    8020  7675 git commit --no-verify -m nv
--- step=post-commit
    hk:       8085  8020 hk run post-commit --from-hook
    owner:    8020  7675 git commit --no-verify -m nv
```

The same holds for `-n`. A probe repository with one step for each of
`prepare-commit-msg` and `commit-msg`, on 2026-12-03 (only `prepare-commit-msg`
fired):

```text
$ git commit --allow-empty -n -m nflag   (probe log, trailing blanks removed)
--- step=prepare-commit-msg args=[.git/COMMIT_EDITMSG]
owner: git commit -q --allow-empty -n -m nflag
owner parent: /bin/sh
```

### Merges and pulls

A merge that makes a merge commit runs `prepare-commit-msg` and `commit-msg`
with the message file `.git/MERGE_MSG`. With `--no-verify`, `commit-msg` is
skipped and `prepare-commit-msg` still runs, owned by `git merge`. `git pull`
runs a child `git merge`, passes `--no-verify` on to it, and that child owns the
hook, with `git` as its parent. git writes `MERGE_MSG` without a final newline:
the probe printed the last byte of the message file, and for the merge it is the
closing quote of `Merge branch 'topic'`. Captured on 2026-12-03 with the same
probe steps:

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

Before the fix, a trailer step on a message with no final newline joined the
trailer to the subject paragraph, and an abandoned message (comments only)
became a commit whose whole message was the trailer. The failing
`spec/e2e_spec.sh` run before the fix showed, for example:

```text
expected: "subject=mergemsg parsed=1 lines=1"
     got: "subject=mergemsg Hooks-Config: d0a0eaed210758b774093daec0ef46cffabb8d613b0d6b416051ed7322c9466f parsed=0 lines=1"
expected: "rc=nonzero commits=0"
     got: "rc=0 commits=1"
```

### How hk labels step output

hk prints the start of a step command next to each line of the step's output. A
blocking step command used to start with the process-tree library, whose first
line is a shellcheck directive, so that directive labelled the output. The
command now starts with a title comment. Before and after, from
`git commit --allow-empty -n -m x` in a repository that runs only
`block-no-verify` (first label line of each run):

```text
  block-no-verify - 1 file -  - # shellcheck shell=sh
  block-no-verify - 1 file -  - # block-no-verify: rejects a commit, merge, or pull made with --no-verify
```

hk prints more of the command after that first line, so the library text still
follows the title in the hk output.

## Passing the message file path to a step safely

Task 4 verified how a step can receive `{{commit_msg_file}}` without the
rendered path becoming shell code. The command template has no shell quoting
filter in hk 2.15.0. Each of `shell_quote`, `shell_escape`, `shell_join`, and
`quote` was tried in a step command:

```text
$ # step check = "set -- {{ commit_msg_file | shell_quote }}" (the same error for shell_escape and shell_join)
✗ add-config-trailer - ERROR
hk ERROR commit-msg: hook finished with error: add-config-trailer: failed to render command template

Caused by:
    error: Unknown filter `shell_quote`
     --> __tera_one_off:1:29
```

Interpolating the path inside single quotes is unsafe, because a path holding a
single quote ends the quotation. The step `env` mapping is templated and reaches
the process as an environment variable, so the path never passes through the
shell parser. The step sets
`env { ["REPO_POLICY_PACK_MESSAGE_FILE"] = "{{commit_msg_file}}" }` and the
command begins with `set -- "$REPO_POLICY_PACK_MESSAGE_FILE"`. Real hk, given a
message file named `it's $(touch PWNED) file`:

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

No file named `PWNED` exists afterwards. The scripts also refuse a message file
that is not a regular file.

### Serialising steps that edit the same file

hk runs the steps of a hook in parallel unless told otherwise. The step field
`exclusive = true` ("blocks other steps from starting until this one finishes",
from the `Config.pkl` doc comment) is set on both trailer steps, because both
rewrite the message file in place. The `depends` field would also serialise them
but names another step, which breaks a user who enables only one of the two.
With both steps exclusive and a non-empty skip list
(`git config hk.skipSteps b,a`), real hk output was the run above: one
`Hooks-Config` and one each of `Hooks-Skipped: a` and `Hooks-Skipped: b`. A race
cannot be proven absent by output alone, so the guarantee rests on the
documented meaning of `exclusive`.

## Resolving a package:// import from a local build

Task 7 built the package locally and consumed it through real hk. The findings
below decide how any test (and the Task 8 publication) must treat package URLs.
Outputs were captured on 2026-12-03 with hk 2.15.0 and pkl 0.33.1.

### Hk does not use pkl for hk.pkl, and it ignores `packageZipUrl`

hk evaluates `hk.pkl` with an embedded evaluator (pklr), not with the `pkl` CLI.
For a `package://host/path@version` import it requests
`https://host/path@version.zip`, derived from the package URI. It does not read
the metadata JSON, so the `packageZipUrl` in the package metadata is ignored.
With no cached ZIP, `hk install` failed on the placeholder host:

```text
$ XDG_CACHE_HOME=$(mktemp -d) hk install   (hk.pkl imports package://example.invalid/repo-policy-pack@0.1.0#/src/Hooks.pkl)
      Error output:
      Eval error: HTTP fetch failed for https://example.invalid/repo-policy-pack@0.1.0.zip: error sending request for url (https://example.invalid/repo-policy-pack@0.1.0.zip)
```

Consequence for Task 8: the real `baseUri` must serve the ZIP at exactly
`https://<host>/<path>@<version>.zip`, because hk ignores `packageZipUrl`. A
`packageZipUrl` that differs from that URL (as the placeholder one does) works
for the `pkl` CLI and fails for hk.

### Hk's package cache layout

hk caches each downloaded ZIP under `$XDG_CACHE_HOME/pklr/packages` (default
`~/.cache/pklr/packages`), named by the 64-bit FNV-1a hash of the ZIP URL as 16
lower-case hexadecimal digits. A `.url` file with the same stem holds the URL.
The hash was derived, then checked against the file hk wrote:

```text
$ ls -l /root/.cache/pklr/packages
-rw-r--r-- 1 root root     65 Dec  3 01:32 485cf212426096d5.url
-rw-r--r-- 1 root root 181778 Dec  3 01:32 485cf212426096d5.zip
$ cat /root/.cache/pklr/packages/485cf212426096d5.url
https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip
$ fnv1a64 https://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0.zip   (the function in spec/e2e_spec.sh)
485cf212426096d5
```

hk reads a ZIP placed there without any network request. Whether hk verifies a
ZIP against the published metadata checksum is not proven: a ZIP built locally
was accepted, but no published metadata existed for it, so there was nothing to
check against. `spec/e2e_spec.sh` computes the hash in POSIX shell arithmetic,
checks it against the real file name (`hash_selfcheck`), and fails with the
expected and found names if hk changes its naming.

### The pkl CLI uses a different cache, set with `--cache-dir`

The `pkl` CLI keeps packages under
`<cache-dir>/package-2/<host>/<path>/<name>@<version>/<name>@<version>.{json,zip}`,
with the metadata JSON and the ZIP side by side:

```text
$ find /root/.cache/pkl/package-2 -type f
/root/.cache/pkl/package-2/github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0/hk@2.15.0.zip
/root/.cache/pkl/package-2/github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0/hk@2.15.0.json
```

The `PKL_CACHE_DIR` variable is not honoured by pkl 0.33.1. With that variable
set to a pre-seeded cache and no `--cache-dir`, pkl went to the network for the
package metadata:

```text
Exception when making request `GET https://example.invalid/repo-policy-pack@0.1.0`:
Tunnel failed, got: 502
```

Passing `--cache-dir <dir>` made the same evaluation succeed from the cache. The
string `PKL_CACHE_DIR` does appear in the hk binary, but it did not make hk's
evaluator read a pkl-layout cache.

### The packaged relative read works

With the built ZIP in both caches, `hk install` accepted `hk.pkl` importing
`package://example.invalid/repo-policy-pack@0.1.0#/src/Hooks.pkl`, and real
commits ran the packaged scripts (one `Hooks-Config` trailer per commit). So a
relative `read()` inside a package ZIP resolves correctly in pkl and in hk's
evaluator.

### The ZIP contents

The `exclude` list in `PklProject` leaves out `docs/**`, `spec/**`, `tests/**`,
`mise.toml`, and hidden files and directories (`.*/**`). The ZIP holds `src/`,
the licence files, and the README, 15 entries in all:

```text
$ pkl project package . --skip-publish-check --output-path "$out"
$ unzip -Z1 "$out/repo-policy-pack@0.1.0.zip" | cut -d/ -f1 | sort | uniq -c
      1 LICENSE
      1 NOTICE
      1 README.md
     12 src
$ unzip -Z1 "$out/repo-policy-pack@0.1.0.zip" | wc -l
15
```

The scripts are read with relative `read()` calls, so all of `src/`, including
`src/scripts/lib/`, stays in the ZIP. The end-to-end spec needs only `src/`.

## Consequences for the design

None of the answers contradicts the design. These points need attention in the
later tasks:

1. **Skipped steps.** `add-skipped-trailer` cannot read a template variable or
   rely on `HK_SKIP_STEPS`, which is empty when the skip comes from git config
   or Pkl. It should run `hk config get skip_steps` and parse the JSON list. The
   design assumption "hk exposes the set of skipped steps to a running step in
   some form" holds, but in this form. The script needs `hk` on `PATH`, and the
   parser must cope with the JSON list format shown above (`[]` when empty).
2. **Rebase and amend.** `commit-msg` does not fire for a rebase pick, so the
   trailer steps leave replayed commits untouched. `commit-msg` and
   `post-commit` fire again on `git commit --amend`, so the trailer scripts must
   be idempotent. `post-commit` fires after every replayed pick, so
   `remove-ssh-signing-key` runs many times in a rebase, and
   `add-ssh-signing-key` (a `commit-msg` step) does not run for picks.
3. **Process tree.** The hook owner is the git process that is the direct parent
   of `hk run`. Under `git commit` it carries `--no-verify`, `-n`, and
   `--amend`. Under `git push` it carries the `-o` push options. For a rebase
   reword, the owner is a child `git commit --amend --no-gpg-sign -e` of
   `git rebase`. A step shell adds two levels between the script and `hk run`
   (`sh -o errexit -c ...`, then the script), so a walk from a script starts two
   parents below `hk run`, and `hk run`'s parent is the git process.
4. **Relative path.** `{{commit_msg_file}}` is relative to the repository root
   in the main worktree, and absolute in a linked worktree. The scripts should
   not change directory before reading it.

## Not proven

- That GitHub flags 2.15.0 as a stable release, because the release page is
  blocked.
- Skip reporting for steps skipped by profile, condition, or file selection.
- Whether hk verifies a downloaded package ZIP against the published metadata
  checksum.
- The comment character that the trailer steps use when `core.commentChar` is
  `auto`.
- Behaviour of `hk config get skip_steps` when `hk.local.pkl` or the user
  configuration also sets skips. The command help states that all sources are
  merged, and the union of Pkl, git config, and environment is proven above.

## Further hooks: forge, environment, pre-push, and agent evidence

This part records the evidence that the 2026-12-21 additional hooks plan
(`plans/2026-12-21-more-hooks.md`, Task 1) requires before any script depends on
it. It was captured on 2026-12-21 with hk 2.15.0, pkl 0.33.1, and git 2.43.0,
installed through `mise.toml`. The pinned package from the earlier sections was
reused through the default hk cache. Pkl needed
`REPO_POLICY_PACK_PKL_CA=/root/.ccr/ca-bundle.crt`, and TLS verification stayed
on.

### Summary of the further answers

| Question                                         | Answer                                                                                                                                                                                                                                                                 | Proven                                                                                                                    |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| (a) Forge file locations                         | See the three tables under Forge file locations. GitLab documents no location for CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, GOVERNANCE, or FUNDING. Forgejo documents none for CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, or GOVERNANCE                 | Yes, from official documentation read on 2026-12-21. Absence from the pages read is not proof that a forge ignores a file |
| (b) Environment visible in an hk commit-msg step | Yes. `CLAUDECODE=1` and a second variable set before `git commit` reached the step, for a new commit, an amend, a git alias, a shell alias, and a rebase reword. With the variables removed, the step saw both as unset                                                | Yes, see the environment probe                                                                                            |
| (c) Agent table                                  | Only `CLAUDECODE=1` is vendor documented. Every other entry is community listed. No source read lists executable names for most agents                                                                                                                                 | Partly, see the agent table                                                                                               |
| (d) Pre-push input                               | `{{hook_stdin}}` reaches a step intact through a step `env` entry, including several lines, a deletion, a new branch, and a ref name full of shell metacharacters. `{{hook_args}}` arrives as one space-joined string, so a remote URL containing a space is ambiguous | Yes, see the pre-push probe                                                                                               |

Gate result: both (b) and (d) passed, so the plan may continue. The limits are
listed under Not proven in this part.

### Forge file locations

Every page named below was read on 2026-12-21 through the session fetch tool,
and the column "Read on" repeats that date for each row. That tool answers from
the page text and, for some pages, reported that the text came from a stored
copy dated earlier. The column "Stored copy date reported" gives that earlier
date, or "none reported" when the tool gave none. A row whose source was a web
search records the search date as its read date. Where a page does not state a
location, the table says "not documented" and the script table must not include
the entry. Descriptions are paraphrased.

#### GitHub

| Item                                                            | Location and file names                                                                                                                                                                               | Source                                                                                                                                                               | Stored copy date reported | Read on    |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ---------- |
| CODE_OF_CONDUCT, CONTRIBUTING, SECURITY, SUPPORT, ACCESSIBILITY | `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, `SUPPORT.md`, `ACCESSIBILITY.md` in the repository root, `.github`, or `docs`. When several exist, `.github` wins, then the root, then `docs` | <https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/creating-a-default-community-health-file>                                  | 2026-11-24                | 2026-12-21 |
| GOVERNANCE                                                      | not documented on that page                                                                                                                                                                           | same page                                                                                                                                                            | 2026-11-24                | 2026-12-21 |
| LICENSE                                                         | The same page says a default licence file is not supported as a community health file. A repository `LICENSE` location is not stated on that page                                                     | same page                                                                                                                                                            | 2026-11-24                | 2026-12-21 |
| FUNDING                                                         | `.github/FUNDING.yml` on the default branch. An account can supply a default through a `.github` repository                                                                                           | <https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/displaying-a-sponsor-button-in-your-repository> | 2026-12-13                | 2026-12-21 |
| Issue templates                                                 | `.github/ISSUE_TEMPLATE`, with a `config.yml` in the same directory                                                                                                                                   | the community health file page above                                                                                                                                 | 2026-11-24                | 2026-12-21 |
| Pull request template, single                                   | `pull_request_template.md` in the root, `docs/`, or `.github/`. The page uses lower case and `.md` only, and does not say whether other capitalisation or extensions work                             | <https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/creating-a-pull-request-template-for-your-repository>           | 2026-11-23                | 2026-12-21 |
| Pull request template, several                                  | A `PULL_REQUEST_TEMPLATE/` directory in `.github`, the root, or `docs`, with one file for each template, selected by a `template` query parameter                                                     | same page                                                                                                                                                            | 2026-11-23                | 2026-12-21 |
| CODEOWNERS                                                      | `.github/`, the root, or `docs/`. The first found wins, in that order                                                                                                                                 | <https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners>                              | 2026-11-25                | 2026-12-21 |
| README                                                          | not asked of GitHub in this task                                                                                                                                                                      | not read                                                                                                                                                             | not applicable            | not read   |

#### GitLab

| Item                                                         | Location and file names                                                                                                                                                                                                                     | Source                                                        | Stored copy date reported | Read on    |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- | ------------------------- | ---------- |
| README                                                       | A file named `README`, `index`, or `_index` is rendered. A supported markup extension beats plain text, and ties go to the first in alphabetical order                                                                                      | <https://docs.gitlab.com/user/project/repository/files/>      | 2026-12-10                | 2026-12-21 |
| LICENSE                                                      | GitLab detects the licence from a file such as `LICENSE` or `COPYING` in the root of the default branch. It prefers `LICENSE`, `COPYING`, and their `.md` or `.txt` forms over names such as `LICENSE-3RD-PARTY.md`                         | <https://docs.gitlab.com/user/project/repository/>            | none reported             | 2026-12-21 |
| CODEOWNERS                                                   | One file, checked in this order, first match used: `CODEOWNERS` in the root, `docs/CODEOWNERS`, then `.gitlab/CODEOWNERS`. The page does not state case sensitivity                                                                         | <https://docs.gitlab.com/user/project/codeowners/>            | 2026-12-20                | 2026-12-21 |
| Issue templates                                              | `.gitlab/issue_templates/*.md`. Only `.md` is documented. A `Default.md` (name matched without regard to case) in that directory is the default template                                                                                    | <https://docs.gitlab.com/user/project/description_templates/> | none reported             | 2026-12-21 |
| Merge request templates                                      | `.gitlab/merge_request_templates/*.md`, with the same `Default.md` rule                                                                                                                                                                     | same page                                                     | none reported             | 2026-12-21 |
| Inherited templates                                          | A project inherits from its group and from the instance. The group and instance template repositories are Premium or Ultimate features                                                                                                      | same page                                                     | none reported             | 2026-12-21 |
| CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, GOVERNANCE | not documented. The files page, the repository page, and the templates page do not mention them. A search of `docs.gitlab.com` for a security policy file returned only pages about security policy projects, which are a different feature | pages above, plus a web search on 2026-12-21                  | not applicable            | 2026-12-21 |
| FUNDING                                                      | not documented. A web search found a GitLab issue titled "Add support for Sponsor button" (<https://gitlab.com/gitlab-org/gitlab/-/work_items/378701>). The issue was not read, so no status is claimed                                     | web search on 2026-12-21                                      | not applicable            | 2026-12-21 |

#### Forgejo

| Item                                                         | Location and file names                                                                                                                                                                                                                                                                                | Source                                                                                                                 | Stored copy date reported | Read on    |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- | ------------------------- | ---------- |
| Issue templates                                              | In one of the directories `.forgejo`, `.gitea`, `.github`, or `docs`, inside a subdirectory named `issue_template` or `ISSUE_TEMPLATE`, as `.md`, `.yaml`, or `.yml`. The configuration file is `config.yaml` or `config.yml` in the same subdirectory                                                 | <https://forgejo.org/docs/latest/user/issue-pull-request-templates/>                                                   | none reported             | 2026-12-21 |
| Pull request template                                        | One file named `PULL_REQUEST_TEMPLATE` or `pull_request_template`, with an `.md`, `.yaml`, or `.yml` extension, placed directly in one of the four directories above                                                                                                                                   | same page                                                                                                              | none reported             | 2026-12-21 |
| CODEOWNERS                                                   | `CODEOWNERS` in the root, `docs`, or `.forgejo`. Rules are regular expressions. The documented order of precedence between the locations is not stated in the text read                                                                                                                                | <https://forgejo.org/docs/latest/user/collaboration/pull-requests-and-git-flow/> (the `v15.0` copy of the page agreed) | none reported             | 2026-12-21 |
| FUNDING                                                      | A file with stem `FUNDING`, ending in `.yml` or `.yaml`, matched without regard to case, in `.forgejo`, then `.github`, then the root. The first match wins. No organisation-wide default is described                                                                                                 | <https://forgejo.org/docs/latest/user/repository/funding/>                                                             | 2026-12-18                | 2026-12-21 |
| README, LICENSE                                              | The first-repository page shows `README.md` and a `LICENSE` file at the root as examples. It does not state a rule for other names or places                                                                                                                                                           | <https://forgejo.org/docs/latest/user/first-repository/>                                                               | none reported             | 2026-12-21 |
| CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, GOVERNANCE | not documented in the pages read (the first-repository page, the pull request and Git flow page, and the template page). A search of `forgejo.org` for these names returned only Forgejo project governance and code of conduct pages, which describe the Forgejo project and not a repository feature | pages above, plus a web search on 2026-12-21                                                                           | not applicable            | 2026-12-21 |

#### Differences from the design table

The design table in `docs/explanation/design/2026-12-21-more-hooks-design.md`
says GitLab CODEOWNERS is `.gitlab/CODEOWNERS`. GitLab documents three locations
(the root, `docs/`, and `.gitlab/`), so that single entry is incomplete. The
design table also says Forgejo issue templates may be `.md`, `.yaml`, or `.yml`
and that its pull request template is one file in the same four directories.
Both statements agree with the fetch above. The Forgejo CODEOWNERS and FUNDING
cells, which the design marked "not confirmed" and "location not read", are
filled in by this section.

Consequence for the file check: the superset rule in the design (accept the
root, `docs`, `.github`, `.gitlab`, `.forgejo`, and `.gitea`) stays valid, but
the set of directories proven for each forge is smaller. Only the entries in the
tables above are documented. Extending the superset beyond them for
CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, and GOVERNANCE on GitLab and
Forgejo is an assumption, because those two forges document no place for them.
The check can still accept those files in the GitHub locations, since many
repositories on every forge keep them there.

### Environment visibility in a commit-msg step

Question: when a tool sets variables before it runs `git commit`, does a step
that hk runs from the commit-msg hook see them. This matters because
`add-agent-trailer` reads `CLAUDECODE`.

The driver creates a throwaway repository with one commit-msg step (`p-env`)
that writes the two variables to a log. The steps run, in order: a commit with
neither variable set, a commit with `CLAUDECODE=1` and `PROBE_AGENT_VAR=xyz` set
through `env`, an amend, a git alias (`alias.ci`), a bash alias expanded in a
script, a rebase reword, and a control commit with the variables unset. The
driver exports the variables after the second commit, so the later runs inherit
them from the driver shell, as they would from an agent shell tool.

Driver, kept outside the repository (`driver-env.sh`):

```sh
#!/bin/sh
# Driver for the environment visibility probe. Usage: driver-env.sh WORKDIR (must exist, empty)
# Requires hk and pkl on PATH (mise exec) and envprobe.sh in WORKDIR/tools.
set -eu
w=$1
export PROBE_LOG="$w/probe.log"
export GIT_CONFIG_GLOBAL="$w/gitconfig"
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[commit]\n\tgpgsign = false\n' > "$GIT_CONFIG_GLOBAL"
export GIT_EDITOR=true
unset CLAUDECODE PROBE_AGENT_VAR
mkdir "$w/repo" && cd "$w/repo" && git init -q -b main .
cat > hk.pkl <<'PKL'
amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"
hooks {
  ["commit-msg"] { steps { ["p-env"] { check = "sh $PROBE_SH env-probe" } } }
}
PKL
export PROBE_SH="$w/tools/envprobe.sh"
git add hk.pkl
hk install >/dev/null 2>&1
show() { printf '\n$ %s\n' "$1"; : > "$PROBE_LOG"; }
run() { show "$1"; shift; timeout 60 "$@" >/dev/null 2>&1 </dev/null || echo "(exit $?)"; cat "$PROBE_LOG"; }
run 'git commit -m one   (no variables set)' git commit -m one
run 'CLAUDECODE=1 PROBE_AGENT_VAR=xyz git commit --allow-empty -m two' env CLAUDECODE=1 PROBE_AGENT_VAR=xyz git commit --allow-empty -m two
export CLAUDECODE=1 PROBE_AGENT_VAR=xyz
run 'git commit --amend --no-edit --allow-empty' git commit --amend --no-edit --allow-empty
# a bash alias, expanded inside a script file
git config alias.ci 'commit --allow-empty'
run 'git ci -m three   (git alias)' git ci -m three
printf 'shopt -s expand_aliases\nalias gc="git commit --allow-empty -m four"\ngc\n' > "$w/alias.sh"
run 'bash script: alias gc="git commit --allow-empty -m four"; gc' bash "$w/alias.sh"
# rebase reword
echo 5 > f5; git add f5; git commit -q --no-verify -m five; echo 6 > f6; git add f6; git commit -q --no-verify -m six
show 'rebase reword of HEAD~1 (sequence editor sets reword; message editor true)'
GIT_SEQUENCE_EDITOR="sed -i '1s/^pick/reword/'" timeout 60 git rebase -i HEAD~2 >/dev/null 2>&1 </dev/null || echo "(exit $?)"
cat "$PROBE_LOG"
show 'control: variables removed again, git commit'
env -u CLAUDECODE -u PROBE_AGENT_VAR timeout 60 git commit --allow-empty -m seven >/dev/null 2>&1 </dev/null; cat "$PROBE_LOG"
```

The probe script (`envprobe.sh`):

```sh
#!/bin/sh
# usage: envprobe.sh LABEL   (prints selected environment into $PROBE_LOG)
{
  printf 'step=%s CLAUDECODE=[%s] PROBE_AGENT_VAR=[%s]\n' "$1" "${CLAUDECODE-<unset>}" "${PROBE_AGENT_VAR-<unset>}"
} >> "${PROBE_LOG:?}"
```

Invocation:
`REPO_POLICY_PACK_PKL_CA=/root/.ccr/ca-bundle.crt mise exec -- sh
driver-env.sh WORKDIR`,
with `envprobe.sh` copied to `WORKDIR/tools`. Output:

```text

$ git commit -m one   (no variables set)
step=env-probe CLAUDECODE=[<unset>] PROBE_AGENT_VAR=[<unset>]

$ CLAUDECODE=1 PROBE_AGENT_VAR=xyz git commit --allow-empty -m two
step=env-probe CLAUDECODE=[1] PROBE_AGENT_VAR=[xyz]

$ git commit --amend --no-edit --allow-empty
step=env-probe CLAUDECODE=[1] PROBE_AGENT_VAR=[xyz]

$ git ci -m three   (git alias)
step=env-probe CLAUDECODE=[1] PROBE_AGENT_VAR=[xyz]

$ bash script: alias gc="git commit --allow-empty -m four"; gc
step=env-probe CLAUDECODE=[1] PROBE_AGENT_VAR=[xyz]

$ rebase reword of HEAD~1 (sequence editor sets reword; message editor true)
step=env-probe CLAUDECODE=[1] PROBE_AGENT_VAR=[xyz]

$ control: variables removed again, git commit
step=env-probe CLAUDECODE=[<unset>] PROBE_AGENT_VAR=[<unset>]
```

Result: every commit that set the variables, by any of the five routes, showed
`CLAUDECODE=[1]` and `PROBE_AGENT_VAR=[xyz]` inside the hk step. The first and
last commits, with the variables absent, showed `<unset>`, so the step does not
invent the values. The rebase reword fired the commit-msg step once, consistent
with the matrix earlier in this document.

Two faults of the first driver run are recorded here. The first run reported
exit 1 for the amend because the commit was empty and needed `--allow-empty`,
and the rebase stopped on an empty commit that the driver had made. Both were
faults of the driver and not of hk, and the driver above is the corrected one. A
bash alias defined and used in a single `bash -c` string is not expanded,
because bash reads the whole string before the alias exists, so the alias case
runs from a script file.

Limits: the probe ran in a sandbox shell. It shows that git and hk pass the
environment on, not that any particular agent sets any particular variable.

### Pre-push input

Question: does `{{hook_stdin}}` arrive intact for several ref lines, a deletion,
and a new branch, and how can a step read it without shell injection. The step
receives the two template values through the step `env` mapping, as the earlier
section on the message file path did for `{{commit_msg_file}}`:

```pkl
env {
  ["REPO_POLICY_PACK_PUSH_ARGS"] = "{{hook_args}}"
  ["REPO_POLICY_PACK_PUSH_STDIN"] = "{{hook_stdin}}"
}
```

The remote is a bare repository in a directory whose name contains a space
(`remote dir.git`), to test the arguments too.

Driver (`driver-push.sh`):

```sh
#!/bin/sh
# Driver for the pre-push probe. Usage: driver-push.sh WORKDIR (must exist, empty)
# Requires hk and pkl on PATH (mise exec) and pushprobe.sh in WORKDIR/tools.
set -u
w=$1
export PROBE_LOG="$w/probe.log" PROBE_SH="$w/tools/pushprobe.sh"
export GIT_CONFIG_GLOBAL="$w/gitconfig"
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[commit]\n\tgpgsign = false\n' > "$GIT_CONFIG_GLOBAL"
cd "$w" && git init -q --bare "remote dir.git"
git init -q -b main repo && cd repo
cat > hk.pkl <<'PKL'
amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"
hooks {
  ["pre-push"] {
    steps {
      ["p-push"] {
        env {
          ["REPO_POLICY_PACK_PUSH_ARGS"] = "{{hook_args}}"
          ["REPO_POLICY_PACK_PUSH_STDIN"] = "{{hook_stdin}}"
        }
        check = "sh $PROBE_SH"
      }
    }
  }
}
PKL
git add hk.pkl && git commit -q -m base --no-verify
hk install >/dev/null 2>&1
git remote add origin "$w/remote dir.git"
show() { printf '\n$ %s\n' "$1"; : > "$PROBE_LOG"; }
run() { show "$1"; shift; timeout 60 "$@" >"$w/out.txt" 2>&1 </dev/null; echo "(push exit $?)"; cat "$PROBE_LOG"; }
echo "--- does git allow a ref name with a space?"
git branch "has space" 2>&1 | sed 's/^/  /'
git check-ref-format --branch "has space"; echo "  check-ref-format exit $?"
echo "--- does git allow a hostile name without spaces? (dollar, parentheses, brace, quotes, semicolon, ampersand, pipe, backtick)"
hostile='x$(touch${IFS}PWNED)`touch${IFS}PWNED2`;a&b|c"d'"'"'e'
git branch "$hostile" && echo "  git accepted it: $(git branch --list 'x*')"
git remote add "bad name" /nowhere 2>&1 | sed 's/^/  remote add with a space: /'
git branch topic
run 'git push origin main topic   (two refs, new branches)' git push origin main topic
git commit -q --allow-empty --no-verify -m two
run 'git push origin main topic   (second push, main moves, topic unchanged)' git push origin main topic
run 'git push origin :topic   (deletion)' git push origin :topic
run 'git push origin main and the hostile branch name   (two refs, one hostile)' git push origin main "$hostile"
git commit -q --allow-empty --no-verify -m three
git push -q --no-verify origin HEAD:refs/heads/new1 >/dev/null 2>&1
run 'git push origin main HEAD:refs/heads/new2 :refs/heads/new1   (update, new, delete in one push)' git push origin main HEAD:refs/heads/new2 :refs/heads/new1
run 'git push origin main   (nothing new to push)' git push origin main
echo; echo "--- PWNED present in repo or remote after the hostile name?"
find "$w" -name 'PWNED*' | wc -l
```

Probe script (`pushprobe.sh`). It reads the values only from environment
variables, in double quotes, and splits each line with `read -r` and `IFS=' '`:

```sh
#!/bin/sh
# Reads hk pre-push data from step environment variables only. usage: pushprobe.sh
# Prints the byte-level view and a safe line-by-line parse.
{
  echo "--- pre-push step"
  printf 'args env  : [%s]\n' "$REPO_POLICY_PACK_PUSH_ARGS"
  printf 'stdin env bytes (od -c):\n'
  printf '%s' "$REPO_POLICY_PACK_PUSH_STDIN" | od -An -c | sed 's/^/  /'
  n=0
  printf '%s\n' "$REPO_POLICY_PACK_PUSH_STDIN" | while IFS=' ' read -r lref lsha rref rsha extra; do
    [ -n "$lref$lsha$rref$rsha" ] || continue
    n=$((n+1))
    printf 'line %s: local_ref=[%s] local_sha=[%s] remote_ref=[%s] remote_sha=[%s] extra=[%s]\n' "$n" "$lref" "$lsha" "$rref" "$rsha" "$extra"
  done
} >> "${PROBE_LOG:?}"
```

Output, with the work directory shortened to `/tmp/WORK`. The byte dump
(`od -c`) is shown for the last push only, because every dump has the same form:

```text
--- does git allow a ref name with a space?
  fatal: 'has space' is not a valid branch name
fatal: 'has space' is not a valid branch name
  check-ref-format exit 128
--- does git allow a hostile name without spaces? (dollar, parentheses, brace, quotes, semicolon, ampersand, pipe, backtick)
  git accepted it:   x$(touch${IFS}PWNED)`touch${IFS}PWNED2`;a&b|c"d'e
  remote add with a space: fatal: 'bad name' is not a valid remote name

$ git push origin main topic   (two refs, new branches)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c): omitted here, same form as the last run below
line 1: local_ref=[refs/heads/main] local_sha=[cba4939bff31be56b533560d9595985a5ac63bf2] remote_ref=[refs/heads/main] remote_sha=[0000000000000000000000000000000000000000] extra=[]
line 2: local_ref=[refs/heads/topic] local_sha=[cba4939bff31be56b533560d9595985a5ac63bf2] remote_ref=[refs/heads/topic] remote_sha=[0000000000000000000000000000000000000000] extra=[]

$ git push origin main topic   (second push, main moves, topic unchanged)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c): omitted here, same form as the last run below
line 1: local_ref=[refs/heads/main] local_sha=[a10941a546cb20fb80f598adc7232fca3471fa4d] remote_ref=[refs/heads/main] remote_sha=[cba4939bff31be56b533560d9595985a5ac63bf2] extra=[]

$ git push origin :topic   (deletion)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c): omitted here, same form as the last run below
line 1: local_ref=[(delete)] local_sha=[0000000000000000000000000000000000000000] remote_ref=[refs/heads/topic] remote_sha=[cba4939bff31be56b533560d9595985a5ac63bf2] extra=[]

$ git push origin main and the hostile branch name   (two refs, one hostile)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c): omitted here, same form as the last run below
line 1: local_ref=[refs/heads/x$(touch${IFS}PWNED)`touch${IFS}PWNED2`;a&b|c"d'e] local_sha=[cba4939bff31be56b533560d9595985a5ac63bf2] remote_ref=[refs/heads/x$(touch${IFS}PWNED)`touch${IFS}PWNED2`;a&b|c"d'e] remote_sha=[0000000000000000000000000000000000000000] extra=[]

$ git push origin main HEAD:refs/heads/new2 :refs/heads/new1   (update, new, delete in one push)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c):
     r   e   f   s   /   h   e   a   d   s   /   m   a   i   n    
     6   7   9   a   3   7   1   9   9   9   6   5   1   c   5   1
     f   3   5   d   1   0   c   1   2   6   9   d   4   6   9   2
     3   c   5   6   2   8   8   1       r   e   f   s   /   h   e
     a   d   s   /   m   a   i   n       a   1   0   9   4   1   a
     5   4   6   c   b   2   0   f   b   8   0   f   5   9   8   a
     d   c   7   2   3   2   f   c   a   3   4   7   1   f   a   4
     d  \n   (   d   e   l   e   t   e   )       0   0   0   0   0
     0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0
  *
     0   0   0       r   e   f   s   /   h   e   a   d   s   /   n
     e   w   1       6   7   9   a   3   7   1   9   9   9   6   5
     1   c   5   1   f   3   5   d   1   0   c   1   2   6   9   d
     4   6   9   2   3   c   5   6   2   8   8   1  \n   H   E   A
     D       6   7   9   a   3   7   1   9   9   9   6   5   1   c
     5   1   f   3   5   d   1   0   c   1   2   6   9   d   4   6
     9   2   3   c   5   6   2   8   8   1       r   e   f   s   /
     h   e   a   d   s   /   n   e   w   2       0   0   0   0   0
     0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0
  *
     0   0   0  \n
line 1: local_ref=[refs/heads/main] local_sha=[679a371999651c51f35d10c1269d46923c562881] remote_ref=[refs/heads/main] remote_sha=[a10941a546cb20fb80f598adc7232fca3471fa4d] extra=[]
line 2: local_ref=[(delete)] local_sha=[0000000000000000000000000000000000000000] remote_ref=[refs/heads/new1] remote_sha=[679a371999651c51f35d10c1269d46923c562881] extra=[]
line 3: local_ref=[HEAD] local_sha=[679a371999651c51f35d10c1269d46923c562881] remote_ref=[refs/heads/new2] remote_sha=[0000000000000000000000000000000000000000] extra=[]

$ git push origin main   (nothing new to push)
(push exit 0)
--- pre-push step
args env  : [origin /tmp/WORK/remote dir.git]
stdin env bytes (od -c): omitted here, same form as the last run below

--- PWNED present in repo or remote after the hostile name?
0
```

Findings:

1. **Git refuses a space in a ref name.** `git branch "has space"` and
   `git check-ref-format --branch` both fail, so the requested two-ref push with
   a space in a name cannot be built. A name that contains shell metacharacters
   but no space is allowed, and the probe pushed one: `x$(touch${IFS}PWNED)`
   followed by a backtick command, a semicolon, an ampersand, a pipe, a double
   quote, and a single quote. Git also refuses a remote name containing a space.
2. **Multi-line stdin survives.** The byte dump shows lines separated by single
   newline characters and a final newline. The environment variable held all
   lines, so one `read` loop sees every ref.
3. **Hostile names stay data.** The hostile ref name arrived byte for byte in
   both the local and the remote ref field. The final `find` found no file named
   `PWNED*`, so nothing ran. The values reach the step through the environment,
   never through the command string, so the shell never parses them.
4. **Deletion.** `git push origin :topic` gives local ref `(delete)` and a local
   object name of 40 zeros. A step must test for that literal and for the
   all-zero name, and it must not treat `(delete)` as a branch.
5. **New branch.** A push of a new branch gives a remote object name of 40
   zeros.
6. **Only changed refs appear.** The second push named `main` and `topic`, but
   only `main` appeared, because `topic` was up to date. The step cannot assume
   that every named ref is listed.
7. **Nothing to push.** `git push origin main` with nothing new still ran the
   step, and stdin was empty. A step must accept an empty value and pass.
8. **Arguments.** `{{hook_args}}` rendered as `origin /tmp/WORK/remote dir.git`:
   the remote name, one space, and the URL, with the URL space kept. A URL with
   a space cannot be told apart from a second argument, so a script that needs
   the URL must not split it on spaces. Because git refuses a space in a remote
   name, the first word is the remote name and the rest is the URL. The remote
   name is expected to be the only part the planned steps need, because the ref
   lines carry the rest.
9. **HEAD as a source.** `git push origin HEAD:refs/heads/new2` shows the local
   ref as `HEAD`, not `refs/heads/...`. A branch guard must match the remote ref
   (the third field), not the local one.

Safe reading pattern, as proven by the probe: put the value in a step `env`
entry, then in the script read it as follows, quote every use, and never use
`eval`, `sh -c`, or an unquoted expansion on a field.

```sh
printf '%s\n' "$REPO_POLICY_PACK_PUSH_STDIN" |
  while IFS=' ' read -r local_ref local_sha remote_ref remote_sha extra; do
    :
  done
```

The split on a single space is safe because git ref names cannot hold a
space, as finding 1 shows. A pipe into `while` runs the loop in a subshell, so a
variable set inside the loop is lost after it. Task 5 must test how a failing
verdict leaves the loop, for example by reading the lines from a temporary file
with `done < file`. That was not probed here.

Limits: the probe used a local bare repository over a file path. It does not
show the arguments for an SSH or HTTPS URL, though the form (`origin` followed
by the URL string) is the git contract. Tera, hk's template engine, did not
change any of the characters tested (`$`, parentheses, braces, a backtick, a
semicolon, an ampersand, a pipe, and both quote characters). Other characters
such as `<` and `>` were not tested.

### Agent table

Principle: a variable is called `vendor documented` only when the vendor
publishes it. Everything else is `community listed`, with the third party that
lists it. A third-party list can be wrong or stale. No entry is claimed correct
for a vendor unless the vendor documents it.

Sources read on 2026-12-21 (the tool reported stored copy dates for some):

- S1. Anthropic, Claude Code environment variables:
  <https://code.claude.com/docs/en/env-vars> (vendor).
- S2. `ergebnis/agent-detector` on Packagist, README at
  <https://github.com/ergebnis/agent-detector> (stored copy 2026-10-01).
- S3. `is-ai-agent` 0.2.0 on docs.rs, source at
  <https://docs.rs/crate/is-ai-agent/0.2.0/source/src/lib.rs> (stored copy
  2026-12-04). The crate documentation page
  <https://docs.rs/is-ai-agent/latest/is_ai_agent/> also describes the generic
  variables.
- S4. `gechr/x/agent` on pkg.go.dev:
  <https://pkg.go.dev/github.com/gechr/x/agent>.
- S5. `detect-coding-agent` 0.1.0 on docs.rs,
  <https://docs.rs/crate/detect-coding-agent/0.1.0/source/src/providers.rs>
  (stored copy 2026-11-28). This list includes generic variables such as `HOME`,
  `PAGER`, and `TERM_PROGRAM` for some agents. Those are far too common to use,
  and this record does not carry them.
- S6. `agenthint` on PyPI, <https://pypi.org/project/agenthint/> (names
  `CODEX_CI` and `CODEX_THREAD_ID` as Codex signals, and the `AI_AGENT`
  convention).

| Agent display name | Environment variables                                                                                            | Status                                                                                                             | Sources                                                       | Executable name and its label                                                                        |
| ------------------ | ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| Claude Code        | `CLAUDECODE` (value `1`)                                                                                         | vendor documented                                                                                                  | S1. Also listed by S2, S3, S4, S5                             | `claude`, vendor documented, from the vendor quickstart <https://code.claude.com/docs/en/quickstart> |
| Claude Code        | `CLAUDE_CODE`, `CLAUDE_CODE_IS_COWORK`                                                                           | community listed                                                                                                   | S2 (both), S3 (`CLAUDE_CODE`)                                 | not applicable                                                                                       |
| Codex              | `CODEX_SANDBOX`, `CODEX_CI`, `CODEX_THREAD_ID`                                                                   | community listed                                                                                                   | S2, S3, S4 (`CODEX_SANDBOX`), S5 (`CODEX_THREAD_ID`), S6      | not verified                                                                                         |
| Cursor             | `CURSOR_AGENT`, `CURSOR_TRACE_ID`, `CURSOR_EXTENSION_HOST_ROLE` (S3 uses it only when its value is `agent-exec`) | community listed                                                                                                   | S2, S3, S4 (`CURSOR_AGENT`)                                   | not verified                                                                                         |
| Gemini CLI         | `GEMINI_CLI`                                                                                                     | community listed                                                                                                   | S2, S3, S5                                                    | not verified (the vendor page read gave the package `@google/gemini-cli` and no launch command)      |
| OpenCode           | `OPENCODE`, `OPENCODE_CLIENT`                                                                                    | community listed                                                                                                   | S2 (both), S3 (`OPENCODE_CLIENT`), S5 (`OPENCODE` and others) | `opencode`, vendor documented, from the vendor page <https://opencode.ai/docs/>                      |
| Antigravity        | `ANTIGRAVITY_AGENT`                                                                                              | community listed                                                                                                   | S2, S3, S5                                                    | not verified                                                                                         |
| Augment            | `AUGMENT_AGENT`                                                                                                  | community listed                                                                                                   | S2, S3, S5                                                    | not verified                                                                                         |
| Amp                | `AMP_CURRENT_THREAD_ID`                                                                                          | community listed                                                                                                   | S2, S5                                                        | not verified                                                                                         |
| Cline              | `CLINE_ACTIVE`                                                                                                   | community listed                                                                                                   | S3                                                            | not verified                                                                                         |
| Goose              | `GOOSE_TERMINAL`                                                                                                 | community listed                                                                                                   | S3                                                            | not verified                                                                                         |
| GitHub Copilot     | `COPILOT_MODEL`, `COPILOT_ALLOW_ALL`, `COPILOT_GITHUB_TOKEN`, `COPILOT_CLI`                                      | community listed. `COPILOT_GITHUB_TOKEN` looks like a credential name and must never be printed                    | S2, S3                                                        | not verified                                                                                         |
| Replit             | `REPL_ID`                                                                                                        | community listed, and S6 calls it a weak signal because every Replit workspace has it, including human-driven ones | S2, S3, S4, S6                                                | not applicable                                                                                       |
| Pi                 | `PI_CODING_AGENT`                                                                                                | community listed                                                                                                   | S2                                                            | not verified                                                                                         |
| Qwen Code          | `QWEN_CODE`                                                                                                      | community listed                                                                                                   | S5                                                            | not verified                                                                                         |
| Devin              | none. S3 checks for the file `/opt/.devin`                                                                       | community listed                                                                                                   | S3                                                            | not applicable                                                                                       |

Executable names: none of the third-party sources lists process or executable
names. S3 and S5 state or show that they check none. `claude` and `opencode`
come from the vendors' own pages, and are the only two cells labelled vendor
documented. Every other cell reads "not verified" or "not applicable", which
means that no source gives a name. For every other agent the process-tree
fallback has no sourced name, so Task 6 should either carry only `claude` and
`opencode` in its executable table, or record a source for each name it adds.
One of the sources read lists executable names for harnesses that the plan does
not use (for example `dsh`, `omp`, `dcode`), and those are not carried.

The vendor statement for Claude Code, paraphrased from S1, section Variables:
`CLAUDECODE` is set to `1` in subprocesses that Claude Code spawns, namely the
Bash and PowerShell tools, tmux sessions, hook commands, status line commands,
and stdio MCP server subprocesses, and IDE extensions also set it in their
integrated terminals. The page tells scripts to use it to detect that they run
inside a Claude Code subprocess. It names `CLAUDE_CODE_CHILD_SESSION` as the
variable to use to tell a process spawned directly by a tool call or hook from
one spawned by a stdio MCP server. The page was read to character 100000 of
201259, and the `CLAUDECODE` row was found within that range. The rest was not
read.

#### The generic AGENT and AI_AGENT convention

| Source                   | How it is described                                                                                                                                                                                                                                                                                                                                                            |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| S4                       | `AGENT` is the "proposed cross-tool convention" and `AI_AGENT` is the more specific variant used by Vercel detection tooling. Each is set to an agent name (for example `goose` or `amp`) or to a truthy token such as `1`. A named value is returned in lower case, and a bare truthy value means presence without identity. The values `0`, `false`, `no`, and `off` opt out |
| S3 crate page            | `AI_AGENT` is checked first and used when its value names a known agent. `AGENT` is checked next under the same condition. An unknown `AI_AGENT` name or a bare true value gives an unknown agent. An unknown `AGENT` name is ignored because it is too generic to trust. Blank and falsy values are ignored                                                                   |
| S3 source, version 0.2.0 | A different version: `AGENT` is checked first and takes priority over every other signal, and `AI_AGENT` is not referenced. The behaviour differs between versions of the same crate                                                                                                                                                                                           |
| S5                       | Lists `AGENT` and `AI_AGENT` for Crush, and `AGENT` for Amp, as agent specific markers                                                                                                                                                                                                                                                                                         |
| S6                       | Documents `AI_AGENT` with example values `codex` and `claude-code`, and does not mention `AGENT`                                                                                                                                                                                                                                                                               |
| S2                       | Mentions `AI_AGENT` as a generic variable that can be set to indicate an agent, and does not mention `AGENT`                                                                                                                                                                                                                                                                   |

No vendor documentation for `AGENT` or `AI_AGENT` was found. The sources
disagree on which of the two to read first and whether `AGENT` counts at all, so
the convention is `community listed`. Design consequences for Task 6: read a
generic value only when it matches a name in the table, treat `1` and other bare
truthy values as "an agent, identity unknown" and do not name one in a trailer,
treat `0`, `false`, `no`, and `off` as an explicit opt out, and never print the
value. Whether an opt out should suppress detection from other signals is a
policy choice that the sources split on (S4 says it does, S3 says it does not)
and the owner should confirm.

### Not proven in this part

- That any agent other than Claude Code sets the variables listed. Only the
  third-party lists name them.
- That an agent running a `git commit` keeps its marker variable in the
  commit-msg environment. The probe proves the pass-through only for variables
  set by the shell that runs git.
- That Claude Code still sets `CLAUDECODE=1` in future releases. This is the
  vendor page as read on 2026-12-21.
- The documented precedence among the three Forgejo CODEOWNERS locations.
- Any GitLab or Forgejo location for CONTRIBUTING, CODE_OF_CONDUCT, SECURITY,
  SUPPORT, GOVERNANCE (GitLab and Forgejo), and FUNDING (GitLab). Absence from
  the pages read is not proof of absence in the product.
- The pre-push arguments for a remote reached over SSH or HTTPS, and tera
  handling of characters that were not tested.
- Whether the fetch tool's "stored copy" dates mean a page changed after those
  dates. The text of each page was read on 2026-12-21 through that tool and may
  lag the live page.
- Executable names for every agent except `claude` and `opencode`.

## Re-run on hk 2.18.0, Pkl 0.33.2, and ShellCheck 0.12.0

This part records the dependency raise of 2026-12-21. It does not replace the
evidence above, which was gathered on hk 2.15.0 and Pkl 0.33.1.

### Versions and sources

| Tool       | Before | After  | Source and date checked                                                                                                                                                        |
| ---------- | ------ | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| hk         | 2.15.0 | 2.18.0 | The crates.io listing gave 2.18.0 as the highest stable version, updated 2026-12-18. The release asset `hk@2.18.0` and its checksum file each answered HTTP 200 on 2026-12-21. |
| Pkl        | 0.33.1 | 0.33.2 | The official changelog, dated 2026-12-17.                                                                                                                                      |
| ShellCheck | 0.11.0 | 0.12.0 | The release page, dated 2026-12-02.                                                                                                                                            |

ShellSpec stays at 0.28.1, supplied from a local checkout, because no newer
release could be confirmed from a reliable source.

### What was run

- `mise install` installed the three tools. `hk --version` printed `hk 2.18.0`,
  `pkl --version` printed `Pkl 0.33.2`, and `shellcheck --version` printed
  `version: 0.12.0`.
- `hk validate` accepted a scratch `hk.pkl` that amends the 2.18.0 package URL.
  hk then wrote `4ab5a1098e532211.url` and `4ab5a1098e532211.zip` to its package
  cache, and the URL file held
  `https://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0.zip`. The hash
  function in `spec/e2e_spec.sh` computes the same name, and the self-check
  there now expects it.
- `mise run check` exited 0.
- `mise run test:pkl` printed
  `100.0% tests pass [146 passed], 100.0% asserts pass [205 passed]`.
- `mise run test:shell` printed `616 examples, 0 failures` under each of `sh`,
  `bash`, and `zsh`. The 28 end-to-end examples in that suite run real git and
  real hk 2.18.0 against the packaged module.

### Not proven in the dependency re-run

- The individual probes recorded above were not repeated one by one. The
  end-to-end spec covers the behaviour they established, and any behaviour that
  the spec does not exercise is still evidenced for 2.15.0 only. That includes
  the shell quoting of template values for characters other than the ones the
  spec uses, and whether hk verifies a downloaded ZIP against its checksum.
- That GitHub flags 2.18.0 as a stable release, because the release page was not
  read.
- Behaviour on Windows and macOS.

## REUSE steps

This part records what was run on 2026-12-21 for the `reuse-annotate` and
`reuse-lint` steps, with hk 2.18.0, Pkl 0.33.2, and `reuse` 6.3.0. The
`mise latest` command printed 6.3.0 for `pipx:reuse` on the same day.

### Hk ships no builtin for reuse

The cached package `4ab5a1098e532211.zip` was unzipped. It holds `Builtins.pkl`,
`Config.pkl`, `builtins_meta.json`, and 205 entries under `builtins/`. The
command `grep -rli reuse .` over the unzipped tree printed no file name, and
`find . -iname '*reuse*'` printed none. So the steps run the tool themselves.

### What reuse 6.3.0 does

These outputs were printed in a scratch repository.

```text
$ reuse lint-file a.sh b.txt c.bin d.pkl
a.sh: no license identifier
a.sh: no copyright notice
...
lint-file-rc=1
```

```text
$ reuse annotate --copyright "Adam Moss" --license Apache-2.0 --year 2026 \
    --copyright-prefix spdx --skip-unrecognised a.sh b.txt c.bin
Successfully changed header of a.sh
Skipped unrecognised file 'b.txt'
Successfully changed header of c.bin.license
```

- `lint-file` needs the paths to exist relative to the directory it runs in, and
  it exits 1 and prints one line for each missing part.
- A `.txt` file is not recognised by this release, so it is skipped when
  `--skip-unrecognised` is given.
- A binary file gets a separate `c.bin.license` file, even with
  `--skip-unrecognised`. The step names that file and fails, so it is not left
  out of a commit unnoticed.
- `--style` and `--skip-unrecognised` exclude each other. `reuse annotate`
  printed `Error: '--style' is mutually exclusive with: '--skip-unrecognised'`
  and exited 2, so the script passes one or the other.
- `--` ends the options, and the script puts it before the file name.
- `reuse download Apache-2.0` wrote `LICENSES/Apache-2.0.txt` in the current
  directory.
- A file whose own text holds a line such as the licence tag followed by other
  text is read as a tag, and `reuse lint` reported an invalid expression for it.
  The specs that hold such text as test data are wrapped in
  `REUSE-IgnoreStart` and `REUSE-IgnoreEnd` comments, or build the tag from
  parts.

### What hk did with the steps

`spec/e2e_spec.sh`, "REUSE steps end to end through real hk", wires
`Hooks.reusePreCommit` into a `pre-commit` hook with `fix = true` and runs real
git and real hk, with `stash = "git"` for six examples and with no stash for
two. All eight examples passed, as part of the 658 examples that
`mise run test:shell` ran under each of `sh`, `bash`, and `zsh` on 2026-12-22.

- A commit that adds `a.sh` and `b.pkl` with no header was made with the header
  in both committed files, and `git status --porcelain` printed nothing after
  the commit. So hk staged the files that the fix processed. Its `Config.pkl`
  says for `Step.stage` that hk stages the files processed by the step, and
  that is not limited to the files a fix changed: a covered file with an
  unstaged line was committed with that line when the step did not refuse it
  (reproduced by the final review, 2026-12-21, with real hk 2.18.0).
- A commit of a file added in 2019, changed, and committed again carried the
  header year 2019.
- A file that already stated its copyright and licence was committed
  unchanged.
- A file with an unknown comment style, a file with unstaged changes, and a
  commit with no licence text under `LICENSES/` each blocked the commit, and the
  hook log held the message of the step. For the unknown style, hk printed the
  step command and then:

```text
reuse-annotate stderr:
reuse-annotate: notes.unknownext has a comment style that reuse does not know; name its suffix in the styles setting or cover it in REUSE.toml
```

- With no `stash` setting, hk did not hide unstaged changes from the step: the
  step saw the unstaged change and refused. With `stash = "git"` on the hook, a
  covered file with one staged line and one unstaged line was committed with the
  staged line only, and the unstaged line stayed in the working tree. Both are
  examples in `spec/e2e_spec.sh`. Other `stash` values were not examined.

### Not proven for the REUSE steps

- That `reuse-lint` always runs after `reuse-annotate`. The `exclusive` setting
  is documented to wait for the steps before it, and the examples passed, but
  output cannot prove that a race is absent.
- Partly staged files other than the two cases above, and a stash that
  conflicts with the header the step wrote.
- A repository with a `.gitattributes` filter, a submodule, or a sparse
  checkout.
- A pre-commit run from a linked worktree.
- A commit made across midnight on 31 December.
- Windows and macOS.
