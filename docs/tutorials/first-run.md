---
title: First run
subtitle: Install the hooks in an empty repository and watch them block a commit and a push
description: A tutorial that takes a reader from an empty git repository to a trailer written by a hook, a commit that a hook blocks, a skip that the commit records, and a push that a hook blocks.
owner: Adam Moss
diataxis_type: tutorial
icon: lucide/rocket
---

# First run

In this tutorial you create an empty repository, install the first-release hooks
of repo-policy-pack with hk, and watch them work. You will see a hook write a
trailer, a hook block a commit, a skip that the next commit records, and a hook
block a push. It takes about ten minutes.

Every command and every line of output below was run with hk 2.18.0 and git
2.43.0 on Linux. The output is shortened to the lines that matter. hk prints the
start of each step script as well, which this page leaves out, and hk prints an
en-dash between the fields of its progress lines, which this page writes as a
hyphen.

## Before you start

You need three things.

- git, version 2.15 or later.
- hk 2.18.0 on your `PATH`. Run `hk --version` and check that it prints
  `hk 2.18.0`.
- A clone of this repository. Note its path, because the package is not yet
  published and the tutorial imports it from disk.

You do not need the `pkl` command. hk 2.18.0 evaluates `hk.pkl` itself.

The commands below use `/path/to/repo-policy-pack` for the clone. Replace it
with the real path each time.

## Step 1: create a repository

Create an empty repository on a branch called `main`, and give it an identity.

```sh title="create-repository.sh"
git init -b main tutorial
cd tutorial
git config user.name "Tutorial User"
git config user.email "tutorial@example.com"
```

## Step 2: write hk.pkl

Create a file called `hk.pkl` in the repository root with this content.

```pkl title="hk.pkl"
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "/path/to/repo-policy-pack/src/Hooks.pkl"

hooks {
  ["commit-msg"] { steps = Hooks.commitMsg }
  ["post-commit"] { steps = Hooks.postCommit }
  ["prepare-commit-msg"] { steps = Hooks.prepareCommitMsg }
  ["pre-push"] { steps = Hooks.prePush }
}
```

The `amends` line pulls in the hk configuration schema. The `import` line pulls
in the steps. Each `hooks` entry assigns a group of steps to the git hook that
runs it.

## Step 3: install the hooks

Run `hk install`.

```sh title="install.sh"
hk install
```

hk writes one git hook for each entry of `hooks`.

```text title="output"
hk Installed hk hook: .../tutorial/.git/hooks/commit-msg
hk Installed hk hook: .../tutorial/.git/hooks/post-commit
hk Installed hk hook: .../tutorial/.git/hooks/prepare-commit-msg
hk Installed hk hook: .../tutorial/.git/hooks/pre-push
```

## Step 4: make a commit and read the trailer

Make an empty commit.

```sh title="first-commit.sh"
git commit --allow-empty -m "chore: first commit"
```

Five steps pass, and git makes the commit.

```text title="output"
✔ block-no-verify
✔ add-config-trailer
✔ add-skipped-trailer
✔ add-ssh-signing-key
✔ remove-ssh-signing-key
[main (root-commit) c94467d] chore: first commit
```

Your commit hash differs. Read the message that the hooks wrote.

```sh title="show-message.sh"
git log -1 --format=%B
```

```text title="output"
chore: first commit

Hooks-Config: da49dddfb2a960dcf18b39162f9a9c19ff3ce56fce9af6d725967857f9313430
```

The `Hooks-Config` trailer holds the SHA-256 digest of `hk.pkl`. Check it
yourself.

```sh title="check-digest.sh"
sha256sum hk.pkl
```

The digest printed is the one in the trailer. Yours differs from the one above,
because the digest depends on the exact content of your `hk.pkl`. The other
steps that passed did nothing here. `add-skipped-trailer` found no skipped step,
and the two signing key steps found no SSH key to load.

## Step 5: try to bypass the hooks

Make a commit with `--no-verify`, which tells git to skip hooks.

```sh title="no-verify.sh"
git commit --allow-empty --no-verify -m "chore: second commit"
```

The `block-no-verify` step stops the commit.

```text title="output"
block-no-verify - Using `--no-verify` is not allowed in this project
block-no-verify - If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable
✗ block-no-verify
```

The command exits with status 1. Run `git rev-list --count HEAD` and it prints
`1`, so git made no second commit.

## Step 6: skip a step in the supported way

The message names the way out: the `HK_SKIP_STEPS` environment variable. Skip
one step for one commit.

```sh title="skip-step.sh"
HK_SKIP_STEPS=add-ssh-signing-key git commit --allow-empty -m "chore: third commit"
git log -1 --format=%B
```

The commit succeeds, and the message records the skip.

```text title="output"
chore: third commit

Hooks-Config: da49dddfb2a960dcf18b39162f9a9c19ff3ce56fce9af6d725967857f9313430
Hooks-Skipped: add-ssh-signing-key
```

A reviewer who reads the history can now see which step this commit skipped.

## Step 7: try to push with a skip.ci option

Create an empty bare repository to act as the remote, and add it.

```sh title="add-remote.sh"
git init --bare ../remote.git
git remote add origin ../remote.git
```

Push with a push option that asks a forge to skip its pipeline.

```sh title="push-skip-ci.sh"
git push -o skip.ci origin main
```

The `block-skip-ci-push` step stops the push.

```text title="output"
block-skip-ci-push - Using `--push-option=skip.ci` is not allowed in this project
block-skip-ci-push - If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable
✗ block-skip-ci-push
error: failed to push some refs to '../remote.git'
```

Check that nothing reached the remote.

```sh title="check-remote.sh"
git -C ../remote.git for-each-ref
```

The command prints nothing. Now push without the option.

```sh title="push-plain.sh"
git push origin main
```

The push succeeds, and `git -C ../remote.git for-each-ref` now lists
`refs/heads/main`.

## What you have done

You installed four git hooks that run six steps, and you saw each one act. A
step wrote a trailer, a step blocked a bypass, a skip left a record, and a step
blocked a push.

## Next steps

- Look up every step and its options in the [hook catalogue][catalogue].
- Read why the package is built this way in the [overview][overview].
- Add the optional steps by key, as the [README][readme] shows.

## Assumptions, risks, and constraints

### Assumptions

- You use a Linux or macOS machine with a POSIX shell. The tutorial was run only
  on Linux.
- The clone of this repository stays where you imported it from, because
  `hk.pkl` names its path.

### Risks

- The `Hooks-Config` trailer does not prove that a hook ran. A commit made with
  `--no-verify` before you installed the hooks, or by someone who removed them,
  can carry no trailer, and a person can type one by hand.

### Constraints

- The import path of `hk.pkl` is a local path because the package is not
  published. Once it is, the README shows the package URI to use instead.

[catalogue]: ../reference/hook-catalogue.md
[overview]: ../explanation/overview.md
[readme]: https://github.com/adam-moss/repo-policy-pack#readme
