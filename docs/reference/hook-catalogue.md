---
title: Hook catalogue
subtitle: Every step, its git hook, its options, and the environment it reads
description: Reference catalogue of the fourteen repo-policy-pack steps, with the git hook that runs each one, the Pkl function and options that configure it, and the environment variables that carry its settings.
owner: Adam Moss
diataxis_type: reference
icon: lucide/list-checks
---

# Hook catalogue

This page lists every step in the package. It records what each step is called,
which git hook runs it, how it is configured, and what it reads from its
environment. It describes the package as it is on the `main` branch, and every
fact comes from the Pkl modules under `src/`.

The [README][readme] holds the same hook tables and the longer behaviour notes.
This page repeats part of the README on purpose, so that a reader can look up a
step without reading the notes. When the two disagree, the Pkl modules decide,
and the disagreement is a defect to report.

## How to read the tables

- A step id is the key under `steps` in `hk.pkl`. `HK_SKIP_STEPS` and the
  `Hooks-Skipped` trailer name a step by its id, so keep the ids unchanged.
- An exclusive step waits for the steps before it and blocks the steps after it
  until it finishes. hk runs every other step of one hook in parallel.
- A step that rewrites the commit message file is always exclusive, so two
  rewriting steps never race.

## Steps of the first release

These four mappings are unchanged since the first release. Assign each one to
the `steps` of the matching hook.

| Step id                  | Git hook           | Mapping                   | Exclusive | Options |
| ------------------------ | ------------------ | ------------------------- | --------- | ------- |
| `add-config-trailer`     | commit-msg         | `Hooks.commitMsg`         | yes       | none    |
| `add-skipped-trailer`    | commit-msg         | `Hooks.commitMsg`         | yes       | none    |
| `add-ssh-signing-key`    | commit-msg         | `Hooks.commitMsg`         | yes       | none    |
| `remove-ssh-signing-key` | post-commit        | `Hooks.postCommit`        | yes       | none    |
| `block-no-verify`        | prepare-commit-msg | `Hooks.prepareCommitMsg`  | no        | none    |
| `block-skip-ci-push`     | pre-push           | `Hooks.prePush`           | no        | none    |

| Step id                  | What it does                                                                                                            |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------- |
| `add-config-trailer`     | Adds a `Hooks-Config` trailer holding the SHA-256 digest of `hk.pkl` at the repository root, replacing any earlier one. |
| `add-skipped-trailer`    | Adds one `Hooks-Skipped` trailer for each skipped step, read from `hk config get skip_steps`.                           |
| `add-ssh-signing-key`    | Adds `user.signingKey` to `ssh-agent` when it is an SSH public key that is not already loaded.                          |
| `remove-ssh-signing-key` | Removes that key from `ssh-agent` after the commit.                                                                     |
| `block-no-verify`        | Rejects a commit made with `--no-verify` or `-n`, and a merge made with `--no-verify`.                                  |
| `block-skip-ci-push`     | Rejects a push that carries a `skip.ci` or `ci.skip` push option, from the command line or `push.pushOption`.           |

## Optional steps

Six steps are opt-in. They are never added to the four mappings above. Each one
is built with its default options in `Hooks.optionalCommitMsg` or
`Hooks.optionalPrePush`, and a consumer picks the ones it wants by key.

| Step id                       | Git hook   | Default mapping               | Exclusive | Options class            |
| ----------------------------- | ---------- | ----------------------------- | --------- | ------------------------ |
| `check-signoff`               | commit-msg | `Hooks.optionalCommitMsg`     | no        | `SignoffOptions`         |
| `add-agent-trailer`           | commit-msg | `Hooks.optionalCommitMsg`     | yes       | `AgentTrailerOptions`    |
| `block-agent-commits`         | commit-msg | `Hooks.optionalCommitMsg`     | no        | none                     |
| `check-community-files`       | pre-push   | `Hooks.optionalPrePush`       | no        | `CommunityFilesOptions`  |
| `block-protected-branch-push` | pre-push   | `Hooks.optionalPrePush`       | no        | `ProtectedBranchOptions` |
| `block-fixup-push`            | pre-push   | `Hooks.optionalPrePush`       | no        | none                     |

| Step id                       | What it does                                                                                              |
| ----------------------------- | --------------------------------------------------------------------------------------------------------- |
| `check-signoff`               | Fails a message with no `Signed-off-by` trailer, and optionally one that does not name the commit author. |
| `add-agent-trailer`           | Adds an `Assisted-by` trailer that names a detected AI coding agent.                                      |
| `block-agent-commits`         | Fails a commit when an AI coding agent is detected.                                                       |
| `check-community-files`       | Fails a push when a required community file is missing or empty in every location a forge honours.        |
| `block-protected-branch-push` | Blocks every update, force update, and deletion of a protected branch. The push that creates it passes.   |
| `block-fixup-push`            | Blocks a push that carries a `fixup!`, `squash!`, `amend!`, or work-in-progress commit.                   |

Do not select both `add-agent-trailer` and `block-agent-commits`. With an agent
detected, the second blocks every commit that the first would annotate.

## REUSE steps

The REUSE steps need a copyright holder and a licence, which have no default,
so a function builds them: `Hooks.reusePreCommit(options)`. The hook needs
`fix = true` for the annotate step to run, and the `reuse` tool must be on the
`PATH`. Keep `reuse-annotate` before `reuse-lint`.

| Step id          | Git hook   | Exclusive | Options class  | What it does                                                          |
| ---------------- | ---------- | --------- | -------------- | --------------------------------------------------------------------- |
| `reuse-annotate` | pre-commit | no        | `ReuseOptions` | Adds an SPDX header to each staged file that states no copyright.     |
| `reuse-lint`     | pre-commit | yes       | none           | Fails when the tree is not compliant with the REUSE specification.    |

## Options

Every option class lives in `Options.pkl`. Pkl checks each value when `hk.pkl`
is evaluated, and the scripts receive the values as data in environment
variables, never as code.

### CommunityFilesOptions

| Option      | Type          | Default                                                            | Environment variable         |
| ----------- | ------------- | ------------------------------------------------------------------ | ---------------------------- |
| `required`  | `List<Name>`  | `README`, `LICENSE`, `CODE_OF_CONDUCT`, `CONTRIBUTING`, `SECURITY` | `REPO_POLICY_PACK_REQUIRED`  |
| `forges`    | `List<Forge>` | `github`, `gitlab`, `forgejo`                                      | `REPO_POLICY_PACK_FORGES`    |
| `inherited` | `List<Name>`  | empty                                                              | `REPO_POLICY_PACK_INHERITED` |

`required` and `forges` must not be empty. A name in `inherited` is skipped,
for a repository whose organisation supplies the file.

The directories searched depend on the forges selected.

| Forge     | Directories searched                                  |
| --------- | ----------------------------------------------------- |
| `github`  | the root, `.github`, and `docs`                       |
| `gitlab`  | the root, `docs`, and `.gitlab`                       |
| `forgejo` | the root, `docs`, `.forgejo`, `.gitea`, and `.github` |

A name is satisfied by a non-empty regular file called `NAME`, `NAME.md`,
`NAME.rst`, or `NAME.txt`. The step reads the working tree, not the commits that
are pushed.

### ProtectedBranchOptions

| Option           | Type            | Default          | Environment variable              |
| ---------------- | --------------- | ---------------- | --------------------------------- |
| `protected`      | `List<Pattern>` | `main`, `master` | `REPO_POLICY_PACK_PROTECTED`      |
| `allowForcePush` | `Boolean`       | `false`          | `REPO_POLICY_PACK_ALLOW_FORCE`    |
| `allowDelete`    | `Boolean`       | `false`          | `REPO_POLICY_PACK_ALLOW_DELETE`   |

A pattern matches the whole branch name, and `*` matches any run of characters,
including `/`. `allowForcePush` lifts every update of a protected branch, not
only a force update, and does not allow a deletion. `allowDelete` allows a
deletion and does not allow an update. A push that creates a protected branch is
always allowed. Only branches are protected, not tags.

### SignoffOptions

| Option        | Type      | Default | Environment variable             |
| ------------- | --------- | ------- | -------------------------------- |
| `matchAuthor` | `Boolean` | `false` | `REPO_POLICY_PACK_MATCH_AUTHOR`  |

When `matchAuthor` is true, the sign-off must name the commit author as
`Name <email>`.

### AgentTrailerOptions

| Option | Type         | Default       | Environment variable            |
| ------ | ------------ | ------------- | ------------------------------- |
| `key`  | `TrailerKey` | `Assisted-by` | `REPO_POLICY_PACK_TRAILER_KEY`  |

### ReuseOptions

| Option      | Type                            | Default               | Environment variable               |
| ----------- | ------------------------------- | --------------------- | ---------------------------------- |
| `copyright` | `Holder`                        | none, required        | `REPO_POLICY_PACK_REUSE_COPYRIGHT` |
| `license`   | `SpdxId`                        | none, required        | `REPO_POLICY_PACK_REUSE_LICENSE`   |
| `styles`    | `Mapping<Suffix, CommentStyle>` | `.pkl` is `cppsingle` | `REPO_POLICY_PACK_REUSE_STYLES`    |

Setting `styles` replaces the whole mapping, so repeat `.pkl` when you set any
other suffix.

### Value types

| Type           | Accepts                                                                                |
| -------------- | -------------------------------------------------------------------------------------- |
| `Name`         | The characters `A-Z`, `a-z`, `0-9`, `.`, `_`, `/`, `*`, and `-`, for the whole string. |
| `Pattern`      | The same as `Name`.                                                                    |
| `TrailerKey`   | Letters, digits, and `-`, not starting with `-`.                                       |
| `Forge`        | `github`, `gitlab`, or `forgejo`.                                                      |
| `Holder`       | A name that starts with a letter or digit, with spaces and `.,'@<>()-` allowed.        |
| `SpdxId`       | One SPDX licence identifier. An expression with `AND`, `OR`, or `WITH` is refused.     |
| `Suffix`       | A file name suffix such as `.pkl`.                                                     |
| `CommentStyle` | A lower case `reuse` comment style name such as `cppsingle`.                           |

## Environment

| Variable                        | Set by     | Read by                              | Meaning                                                                                                                                                                           |
| ------------------------------- | ---------- | ------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `REPO_POLICY_PACK_MESSAGE_FILE` | the step   | the trailer and sign-off steps       | The commit message file, from `{{commit_msg_file}}`.                                                                                                                              |
| `REPO_POLICY_PACK_REFS`         | the step   | the protected branch and fixup steps | The ref lines of a push, from `{{hook_stdin}}`.                                                                                                                                   |
| `HK_SKIP_STEPS`                 | the person | hk                                   | Step ids to skip for one command.                                                                                                                                                 |
| `HOOKS_DEBUG`                   | the person | seven steps                          | A non-empty value traces `block-no-verify`, `block-skip-ci-push`, `check-community-files`, `block-protected-branch-push`, `block-fixup-push`, `reuse-annotate`, and `reuse-lint`. |

The option variables in the tables above are set by the step from the options
object, so a person never sets them.

## Trailers

| Trailer         | Written by            | Value                                                                                                                                             |
| --------------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Hooks-Config`  | `add-config-trailer`  | The SHA-256 digest of `hk.pkl` at the repository root.                                                                                            |
| `Hooks-Skipped` | `add-skipped-trailer` | One trailer for each step in `skip_steps`, holding the step id.                                                                                   |
| `Assisted-by`   | `add-agent-trailer`   | A display name from the agent table, with no duplicate when a `Co-Authored-By`, `Assisted-by`, or `Generated-by` trailer already names the agent. |

The agent table is in [the hk behaviour record][agent-table].

## Requirements on the machine

| Requirement       | Needed by                                          |
| ----------------- | -------------------------------------------------- |
| git 2.15 or later | `check-signoff`, which parses trailers with git    |
| `reuse`           | `reuse-annotate` and `reuse-lint`                  |
| `ssh-add`         | `add-ssh-signing-key` and `remove-ssh-signing-key` |

## Assumptions, risks, and constraints

### Assumptions

- The package is built and tested against hk 2.18.0 and Pkl 0.33.2.
- The tables describe the `main` branch. The package is not yet published, so
  the package URI in `PklProject` is a placeholder.

### Risks

- A table here can drift from the Pkl modules. No gate compares them.
- Agent detection and the community file check are advisory and can be
  bypassed. See [Standards][standards].

### Constraints

- This page records facts and does not teach. The [first-run tutorial][tutorial]
  teaches, and the [overview][overview] explains why the package is built as it
  is.

[agent-table]: hk-behaviour.md#agent-table
[overview]: ../explanation/overview.md
[readme]: https://github.com/adam-moss/repo-policy-pack#readme
[standards]: standards.md
[tutorial]: ../tutorials/first-run.md
