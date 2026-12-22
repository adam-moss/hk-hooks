---
title: Migrating to repo-policy-pack
subtitle: From the three pre-commit hook repositories to one hk package
description: How to move from pre-commit-trailer, pre-commit-ssh-git-signing-key, and pre-commit-community-health to repo-policy-pack, with the mapping of hook identifiers and trailer names and the behaviour changes.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/arrow-right-left
---

# Migrating to repo-policy-pack

This guide moves a repository from the three GitLab pre-commit hook repositories
to the repo-policy-pack package. The old repositories are `pre-commit-trailer`,
`pre-commit-ssh-git-signing-key`, and `pre-commit-community-health`. The old
hook identifiers below were read from the `.pre-commit-hooks.yaml` file in each
of those repositories.

## Hook identifier mapping

| Old repository                 | Old hook id                           | Old stage          | New step id              | New git hook       |
| ------------------------------ | ------------------------------------- | ------------------ | ------------------------ | ------------------ |
| pre-commit-trailer             | `add-pre-commit-config-trailer`       | commit-msg         | `add-config-trailer`     | commit-msg         |
| pre-commit-trailer             | `add-pre-commit-user-skipped-trailer` | commit-msg         | `add-skipped-trailer`    | commit-msg         |
| pre-commit-ssh-git-signing-key | `add-ssh-git-signing-key`             | commit-msg         | `add-ssh-signing-key`    | commit-msg         |
| pre-commit-ssh-git-signing-key | `remove-ssh-git-signing-key`          | post-commit        | `remove-ssh-signing-key` | post-commit        |
| pre-commit-community-health    | `block-commit-no-verify`              | prepare-commit-msg | `block-no-verify`        | prepare-commit-msg |
| pre-commit-community-health    | `block-push-skip-ci`                  | push               | `block-skip-ci-push`     | pre-push           |

## Trailer name mapping

| Old trailer                | New trailer      | Value                                                                                                                         |
| -------------------------- | ---------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `Pre-Commit-Config:`       | `Hooks-Config:`  | The SHA-256 digest of the configuration file. The old value covered `.pre-commit-config.yaml`. The new value covers `hk.pkl`. |
| `Pre-Commit-User-Skipped:` | `Hooks-Skipped:` | One trailer for each skipped hook. The old value was a hook id from pre-commit. The new value is an hk step id.               |

The new names are neutral about the hook manager, so a later change of tool does
not force another rename.

Existing commits keep their old trailers. The package does not rewrite history
and does not convert old trailers. A search of history for the trailers
therefore needs both names:

```sh
git log --format='%H %(trailers:key=Hooks-Config,key=Pre-Commit-Config)'
```

A new commit carries only the new names. A commit that was made before the
migration and is later amended or reworded with repo-policy-pack active keeps
its old trailers and gains the new ones.

## Steps

1. Remove the three `repo:` entries from `.pre-commit-config.yaml`, or remove
   the file if nothing else uses it.

2. Add the hk configuration from the usage section of the
   [README](https://github.com/adam-moss/repo-policy-pack#readme) to `hk.pkl`.

3. Run `hk install` to write the git hooks. If pre-commit installed hooks
   earlier, run the following first, so that the two tools do not both write
   the same hook files.

    ```sh
    pre-commit uninstall --hook-type commit-msg --hook-type post-commit \
      --hook-type prepare-commit-msg --hook-type pre-push
    ```

4. Replace any use of `SKIP` to skip a hook. In hk, skip a step by its new step
   id, for example with the `HK_SKIP_STEPS` environment variable.

## Optional steps

A consumer that already uses repo-policy-pack, or that follows the steps above,
needs no change. The six newer steps (`check-community-files`,
`block-protected-branch-push`, `block-fixup-push`, `check-signoff`,
`add-agent-trailer`, and `block-agent-commits`) are opt-in. They are not in
`Hooks.commitMsg`, `Hooks.postCommit`, `Hooks.prepareCommitMsg`, or
`Hooks.prePush`, and the four mappings are unchanged, so an `hk.pkl` that
assigns them behaves as before. To use a new step, pick it by key from
`Hooks.optionalCommitMsg` or `Hooks.optionalPrePush`, or build it with its
option function. The README shows each form and says which defaults apply. Two
things to know before you enable one:

- `block-protected-branch-push` blocks every update of an existing `main` and
  `master` by default, including a plain fast-forward, unless `allowForcePush`
  is true. The push that creates the branch, such as the first push to an empty
  remote, is allowed. The owner has not yet confirmed the rule for updates.
- Select either `add-agent-trailer` or `block-agent-commits`, not both. Agent
  detection is advisory and never proof.

The old pre-commit hooks had no equivalent of these six steps, so nothing in the
mapping tables above changes.

## Behaviour changes

Each change below is tied to a script or a test. Changes 1 to 5 follow the
design of the package and the verified hk behaviour. Changes 6 to 9 are
behaviour changes from the original hooks, and each states its reason and its
effect. Change 10 adapts the guidance text to hk.

1. **Hash input.** `Hooks-Config` holds the hex SHA-256 digest of `hk.pkl` only,
   and `hk.local.pkl` is not hashed. The `U<path>` clean-up that the old script
   needed is gone. See `src/scripts/add-config-trailer.sh`.
2. **No platform branches for `sed`.** The trailer scripts use
   `git interpret-trailers` instead of `sed -i`, so no macOS branch exists. See
   `src/scripts/add-skipped-trailer.sh`.
3. **Stricter shell.** Scripts run with `set -eu`, and the expansions that were
   unquoted in the old SSH scripts are quoted.
4. **Message file source.** The trailer scripts read the commit message file
   from the hk template variable `commit_msg_file`, passed through an
   environment variable, and not from `$1` as given by git.
5. **Skipped hooks source.** The old script read the `SKIP` environment
   variable. The new script runs `hk config get skip_steps`, because the
   environment variable is empty when a skip comes from the Pkl file or git
   configuration. See `docs/reference/hk-behaviour.md`.
6. **Key search narrowed to `*.pub` files.** This is an intended change. The old
   SSH scripts searched every file under `~/.ssh` for the text of
   `user.signingKey`, except `allowed_signers_file` and `authorized_signatures`.
   The new scripts search only files named `*.pub`. The reason is to stop the
   search matching unrelated files, such as `known_hosts`. The effect is that,
   if the key text is held only in a file without the `.pub` suffix, the new
   scripts report that no public key file matches and do nothing. This change is
   in `src/scripts/add-ssh-signing-key.sh` and
   `src/scripts/remove-ssh-signing-key.sh`, and `spec/ssh_spec.sh` has a test
   that ignores files such as `known_hosts`.
7. **Whole-argument matching in the blocking hooks.** The old community health
   scripts matched the text `--no-verify` or the push option text anywhere in
   the command line. The new scripts match whole arguments of the owning
   `git commit`, `git merge`, or `git push` process. A commit message that
   merely contains `--no-verify` is allowed. The tests are in
   `spec/community_health_spec.sh`.
8. **Sequencer rule.** A commit started directly by another git process, such as
   the commit that the rebase sequencer runs for `git rebase --continue` after a
   conflict or for an edited squash or fixup, is allowed by `block-no-verify`. A
   commit typed by a user or run by `rebase --exec` is still blocked. The tests
   are in the `block-no-verify on sequencer-driven commits` group in
   `spec/community_health_spec.sh`.
9. **`-n` is blocked on a commit.** The old `block-commit-no-verify` script
   matched only the text `--no-verify`. The new script also blocks
   `git commit -n` and clusters that hold `n`, such as `-an`, because `-n` is
   the short form of `--no-verify` for `git commit`. The reason is that `-n`
   skips the same hooks. The effect is that a commit made with `-n` is now
   rejected. On `git merge`, `-n` means `--no-stat`, so only `--no-verify` is
   blocked there. The tests are in `spec/community_health_spec.sh`, for example
   "blocks -n", "blocks -an after a tracked file exists", and "allows git merge
   -n, which means --no-stat".
10. **Guidance text.** The block messages point to the `HK_SKIP_STEPS`
    environment variable instead of the pre-commit `SKIP` variable.

## Behaviour to know about

These behaviours are carried over from the old hooks or are limits of the new
ones. The README gives the detail.

- **Preloaded key removal.** `remove-ssh-signing-key` removes the configured key
  after every commit, including a key that was already in `ssh-agent` before the
  commit. This matches the old hook.
- **Passphrase prompt.** `ssh-add` may prompt for a passphrase, and the scripts
  do not suppress the prompt. Whether the prompt is visible when hk runs the
  step was not tested.
- **Signing key forms.** `user.signingKey` may hold the key text, the key text
  after `key::`, or the path to a `.pub` file. A path to a private key file is
  not supported. A key is matched by its type and key data, so a differing
  comment does not matter.
- **Configuration found elsewhere.** `Hooks-Config` covers `hk.pkl` at the
  repository root only. When hk finds its configuration through `HK_FILE` or in
  a parent directory, `add-config-trailer` fails with a message, and the step
  can be skipped with `HK_SKIP_STEPS=add-config-trailer`.
- **Abandoned messages.** A message that git would abort as empty gets no
  trailer, so git still aborts the commit. The scripts apply git's rules: the
  cleanup mode that git will use, `Signed-off-by:` lines, and the unedited
  commit template. When the mode is uncertain (an unknown or ambiguous option,
  an owner other than `git commit` or `git merge`, no git ancestor, or the `ps`
  fallback), they assume `strip`. A message such as `#123 fix the parser` given
  with `-m` or `-F`, or kept by `--cleanup=whitespace` or `--cleanup=verbatim`,
  gets the trailers, except where `strip` is assumed. A relative `-t` path is
  read from the directory where git was started (`GIT_PREFIX`), and a relative
  `commit.template` from the repository root, as git reads them. When the
  template cannot be known (a relative `-t` path without `GIT_PREFIX`, or a word
  that looks like `-t` under the `ps` fallback), the message gets no trailer. A
  commit made with `--allow-empty-message` and an empty message gets no trailer
  either. The README gives the detail.
- **Aliases and abbreviated options.** With git 2.43.0, an alias runs a child
  git process. `git ci -n`, where `ci` stands for `commit`, is allowed by
  `block-no-verify` because that child `git commit -n` has a git process as its
  parent, so the sequencer rule applies. An alias of `push` is checked as usual.
  The blocking steps do not recognise abbreviated long options, so
  `git commit --no-veri` is allowed. git itself rejects an ambiguous
  abbreviation such as `--no-ver`. A push option set through `push.pushOption`,
  including `git -c`, is read and blocked, and so are `git merge --no-verify`
  and `git pull --no-verify`.
- **Git-named wrappers.** A wrapper that is itself named `git` and runs
  `git commit -n` as its direct child is allowed by the sequencer rule.
- **The `ps` fallback.** Where `/proc` is not available, as on macOS, the
  blocking steps read the command line with `ps`, which loses argument
  boundaries. The fallback can block a commit whose message holds a blocked
  word, and can allow `git commit --allow-empty-message -m "" -n`, because the
  empty argument vanishes.
- **Advisory only.** A user can remove the hooks, so the blocking steps are
  advisory and server-side checks remain necessary.
- **The trailer proves nothing about execution.** The `Hooks-Config` trailer
  does not prove that any hook ran, as was the case for `Pre-Commit-Config`.

## Verifying the migration

Make a throwaway commit and read its message.

```sh
git commit --allow-empty -m 'test migration'
git log -1 --format=%B
```

The output ends with a `Hooks-Config:` trailer. It also holds one
`Hooks-Skipped:` trailer for each step that you skipped.
