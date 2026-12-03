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
| Template variable for the commit message file | `{{commit_msg_file}}`, which renders as `.git/COMMIT_EDITMSG`, relative to the repository root | Yes |
| `post-commit` under `hooks` | Supported. `hk install` writes `.git/hooks/post-commit` | Yes |
| How a step learns which steps were skipped | Run `hk config get skip_steps` from inside the step. It prints a JSON list that merges the Pkl, git config, and environment sources. There is no template variable. `HK_SKIP_STEPS` reaches the step only when the user set it in the environment | Yes |
| Push options in a pre-push step | Not visible. Only the process tree, where `git push -o ...` is the grandparent of the step shell | Yes |
| Hook firing on amend and rebase | See the matrix under Hooks on amend and rebase | Yes |

None of these answers contradicts the design at `docs/superpowers/specs/2026-12-02-hk-hooks-design.md`. Three points need a design adjustment or a note, and they are listed under Consequences for the design.

## Environment

All experiments ran on the following, installed through `mise.toml`:

- hk 2.15.0 (the installed version and the pinned version are the same, so every experiment ran on 2.15.0).
- pkl 0.33.1.
- git as installed in the workspace, with a throwaway global configuration (`GIT_CONFIG_GLOBAL`) that disables signing.
- A throwaway repository under a directory created with `mktemp -d`, outside `/home/claude/hk-hooks`. No hk hook was installed in `/home/claude/hk-hooks`.

## Step 1: the pinned release and URL

### Which release is latest

The GitHub release page and the GitHub API are blocked for this session. `https://github.com/jdx/hk/releases/latest` returned HTTP 403, and `gh api repos/jdx/hk/releases/latest` reported that GitHub access to the repository is not enabled. I did not work around either block.

The latest stable release was therefore derived, not read from the release page. Four independent sources agree on 2.15.0:

- The hk documentation site navigation shows `v2.15.0` as the current version.
- The first entry of `CHANGELOG.md` on the main branch is `## [2.15.0] ... - 2026-11-30`.
- `Cargo.toml` on the main branch has `version = "2.15.0"`.
- Release assets exist for `v2.15.0` and do not exist for `v2.15.1`, `v2.15.2`, `v2.16.0`, `v2.16.1`, `v2.17.0`, or `v3.0.0`.

```text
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

A direct `pkl eval` of the URL fails TLS verification in this workspace unless Pkl is given the proxy certificate bundle, as `~/.ccr/README.md` directs:

```text
$ pkl eval hk.pkl
Error during SSL handshake with host `github.com`:
unable to find valid certification path to requested target

$ pkl eval --ca-certificates /root/.ccr/ca-bundle.crt hk.pkl     # succeeds, prints the default Config
```

`hk validate` and `hk run` loaded the package without any extra option. TLS verification was never disabled.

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

The first push attempt to a bare remote without `receive.advertisePushOptions` failed with `fatal: the receiving end does not support push options`, after the pre-push step had already run. Setting that option on the remote let the push succeed. The option does not affect what the hook sees.

## Step 2, question 5: hooks on a new commit, amend, and rebase

The matrix lists, for every hook that fired, the arguments the step received, the `hk run` process, and the owner. The owner is the parent of the `hk run` process, which is the process that git started to run the hook. Each `hk:` and `owner:` line shows `pid ppid args`, copied from `ps` output in the step.

Setup: `GIT_EDITOR=true` so no editor waits. For rebase, `GIT_SEQUENCE_EDITOR` was `true` for pick, a script that changes the first `pick` to `reword` for reword, and a script that changes the first `pick` to `edit` for edit. The rebase replayed two commits onto a diverged base, so git performed real cherry-picks rather than a fast-forward.

```text
 
##### SCENARIO: 1 new commit: git commit -m new
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    4147  4146 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 4146  4141 git commit -m new
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:    4210  4146 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner: 4146  4141 git commit -m new
--- step=post-commit  args=[hook_args=|]
    hk:    4281  4146 hk run post-commit --from-hook
    owner: 4146  4141 git commit -m new

##### SCENARIO: 2a amend: git commit --amend (editor)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:    4346  4345 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner: 4345  4141 git commit --amend
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:    4410  4345 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner: 4345  4141 git commit --amend
--- step=post-commit  args=[hook_args=|]
    hk:    4481  4345 hk run post-commit --from-hook
    owner: 4345  4141 git commit --amend

##### SCENARIO: 2b amend: git commit --amend --no-edit
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:    4545  4544 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner: 4544  4141 git commit --amend --no-edit
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:    4608  4544 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner: 4544  4141 git commit --amend --no-edit
--- step=post-commit  args=[hook_args=|]
    hk:    4679  4544 hk run post-commit --from-hook
    owner: 4544  4141 git commit --amend --no-edit
##### SCENARIO: 3 rebase pick: git rebase -i master (both picks)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    4761  4759 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 4759  4753 git rebase -i master
--- step=post-commit  args=[hook_args=|]
    hk:    4824  4759 hk run post-commit --from-hook
    owner: 4759  4753 git rebase -i master
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    4887  4759 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 4759  4753 git rebase -i master
--- step=post-commit  args=[hook_args=|]
    hk:    4950  4759 hk run post-commit --from-hook
    owner: 4759  4753 git rebase -i master

##### SCENARIO: 4 rebase reword (first commit reworded, second picked)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    5247  5244 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 5244  5237 git rebase -i master
--- step=post-commit  args=[hook_args=|]
    hk:    5310  5244 hk run post-commit --from-hook
    owner: 5244  5237 git rebase -i master
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:    5374  5373 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner: 5373  5244 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:    5438  5373 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner: 5373  5244 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=post-commit  args=[hook_args=|]
    hk:    5509  5373 hk run post-commit --from-hook
    owner: 5373  5244 /usr/lib/git-core/git commit --amend --no-gpg-sign -e
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    5572  5244 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 5244  5237 git rebase -i master
--- step=post-commit  args=[hook_args=|]
    hk:    5635  5244 hk run post-commit --from-hook
    owner: 5244  5237 git rebase -i master

##### SCENARIO: 5a rebase edit (first commit; stops)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    5713  5710 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 5710  5237 git rebase -i master
--- step=post-commit  args=[hook_args=|]
    hk:    5776  5710 hk run post-commit --from-hook
    owner: 5710  5237 git rebase -i master

##### SCENARIO: 5b git commit --amend (during edit stop)
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=commit|sha=HEAD|hook_args=.git/COMMIT_EDITMSG|commit|HEAD|]
    hk:    5842  5841 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG commit HEAD
    owner: 5841  5237 git commit --amend
--- step=commit-msg  args=[file=.git/COMMIT_EDITMSG|]
    hk:    5906  5841 hk run commit-msg --from-hook .git/COMMIT_EDITMSG
    owner: 5841  5237 git commit --amend
--- step=post-commit  args=[hook_args=|]
    hk:    5977  5841 hk run post-commit --from-hook
    owner: 5841  5237 git commit --amend

##### SCENARIO: 5c git rebase --continue
--- step=prepare-commit-msg  args=[file=.git/COMMIT_EDITMSG|source=message|sha=|hook_args=.git/COMMIT_EDITMSG|message|]
    hk:    6041  6040 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner: 6040  5237 git rebase --continue
--- step=post-commit  args=[hook_args=|]
    hk:    6104  6040 hk run post-commit --from-hook
    owner: 6040  5237 git rebase --continue
```

Reading the matrix:

| Case | prepare-commit-msg | commit-msg | post-commit | Owner of the hook |
|---|---|---|---|---|
| New commit with `-m` | fires, `source=message`, no sha | fires | fires | `git commit -m ...` |
| `git commit --amend`, with or without `--no-edit` | fires, `source=commit`, `sha=HEAD` | fires | fires | `git commit --amend` (plus `--no-edit` when given) |
| Rebase, pick | fires, `source=message` | does not fire | fires | `git rebase -i master` itself, not a `git commit` child |
| Rebase, reword | fires with `source=message` on the replay, then with `source=commit` and `sha=HEAD` on the reword | fires on the reword only | fires on the replay and again on the reword | replay: `git rebase`; reword: a child `/usr/lib/git-core/git commit --amend --no-gpg-sign -e` |
| Rebase, edit, then `git commit --amend` | the edit stop fires with `source=message`; the amend fires with `source=commit`, `sha=HEAD` | amend only | edit stop and amend | edit stop: `git rebase -i master`; amend: the user's `git commit --amend`; `git rebase --continue` owns the later pick |

For `prepare-commit-msg`, hk passes the message file, then the source (`message` or `commit`), then the commit when the source is `commit`. For `commit-msg` it passes only the file. For `post-commit` it passes nothing.

### `--no-verify`

`git commit --no-verify` (and `-n`) skips `commit-msg` but still runs `prepare-commit-msg` and `post-commit`. This is why a check for `--no-verify` belongs in `prepare-commit-msg`. The process that owns the hook has the flag in its command line:

```text
$ git commit --no-verify -m nv   (hooks that fired, with hk and owner process)
--- step=prepare-commit-msg
    hk:       8021  8020 hk run prepare-commit-msg --from-hook .git/COMMIT_EDITMSG message
    owner:    8020  7675 git commit --no-verify -m nv
--- step=post-commit
    hk:       8085  8020 hk run post-commit --from-hook
    owner:    8020  7675 git commit --no-verify -m nv
```

## Consequences for the design

None of the answers contradicts the design. These points need attention in the later tasks:

1. **Skipped steps.** `add-skipped-trailer` cannot read a template variable or rely on `HK_SKIP_STEPS`, which is empty when the skip comes from git config or Pkl. It should run `hk config get skip_steps` and parse the JSON list. The design assumption "hk exposes the set of skipped steps to a running step in some form" holds, but in this form. The script needs `hk` on `PATH`, and the parser must cope with the JSON list format shown above (`[]` when empty).
2. **Rebase and amend.** `commit-msg` does not fire for a rebase pick, so the trailer steps leave replayed commits untouched. `commit-msg` and `post-commit` fire again on `git commit --amend`, so the trailer scripts must be idempotent. `post-commit` fires after every replayed pick, so `remove-ssh-signing-key` runs many times in a rebase, and `add-ssh-signing-key` (a `commit-msg` step) does not run for picks.
3. **Process tree.** The hook owner is the git process that is the direct parent of `hk run`. Under `git commit` it carries `--no-verify`, `-n`, and `--amend`. Under `git push` it carries the `-o` push options. For a rebase reword, the owner is a child `git commit --amend --no-gpg-sign -e` of `git rebase`. A step shell adds two levels between the script and `hk run` (`sh -o errexit -c ...`, then the script), so a walk from a script starts two parents below `hk run`, and `hk run`'s parent is the git process.
4. **Relative path.** `{{commit_msg_file}}` is relative to the repository root. The scripts should not change directory before reading it. In a linked worktree the value was not tested, so that case is not proven.

## Not proven

- That GitHub flags 2.15.0 as a stable release, because the release page is blocked.
- Skip reporting for steps skipped by profile, condition, or file selection.
- The value of `{{commit_msg_file}}` in a linked git worktree.
- Behaviour of `hk config get skip_steps` when `hk.local.pkl` or the user configuration also sets skips. The command help states that all sources are merged, and the union of Pkl, git config, and environment is proven above.
