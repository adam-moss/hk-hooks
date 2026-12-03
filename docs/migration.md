---
title: Migrating to hk-hooks
subtitle: From the three pre-commit hook repositories to one hk package
description: How to move from pre-commit-trailer, pre-commit-ssh-git-signing-key, and pre-commit-community-health to hk-hooks, with the mapping of hook identifiers and trailer names and the behaviour changes.
owner: Adam Moss
diataxis_type: how-to
---

# Migrating to hk-hooks

This guide moves a repository from the three GitLab pre-commit hook repositories to the hk-hooks package. The old repositories are `pre-commit-trailer`, `pre-commit-ssh-git-signing-key`, and `pre-commit-community-health`. The old hook identifiers below were read from the `.pre-commit-hooks.yaml` file in each of those repositories.

## Hook identifier mapping

| Old repository | Old hook id | Old stage | New step id | New git hook |
|---|---|---|---|---|
| pre-commit-trailer | `add-pre-commit-config-trailer` | commit-msg | `add-config-trailer` | commit-msg |
| pre-commit-trailer | `add-pre-commit-user-skipped-trailer` | commit-msg | `add-skipped-trailer` | commit-msg |
| pre-commit-ssh-git-signing-key | `add-ssh-git-signing-key` | commit-msg | `add-ssh-signing-key` | commit-msg |
| pre-commit-ssh-git-signing-key | `remove-ssh-git-signing-key` | post-commit | `remove-ssh-signing-key` | post-commit |
| pre-commit-community-health | `block-commit-no-verify` | prepare-commit-msg | `block-no-verify` | prepare-commit-msg |
| pre-commit-community-health | `block-push-skip-ci` | push | `block-skip-ci-push` | pre-push |

## Trailer name mapping

| Old trailer | New trailer | Value |
|---|---|---|
| `Pre-Commit-Config:` | `Hooks-Config:` | The SHA-256 digest of the configuration file. The old value covered `.pre-commit-config.yaml`. The new value covers `hk.pkl`. |
| `Pre-Commit-User-Skipped:` | `Hooks-Skipped:` | One trailer for each skipped hook. The old value was a hook id from pre-commit. The new value is an hk step id. |

The new names are neutral about the hook manager, so a later change of tool does not force another rename.

Existing commits keep their old trailers. The package does not rewrite history and does not convert old trailers. A search of history for the trailers therefore needs both names:

```sh
git log --format='%H %(trailers:key=Hooks-Config,key=Pre-Commit-Config)'
```

A new commit carries only the new names. A commit that was made before the migration and is later amended or reworded with hk-hooks active keeps its old trailers and gains the new ones.

## Steps

1. Remove the three `repo:` entries from `.pre-commit-config.yaml`, or remove the file if nothing else uses it.
2. Add the hk configuration from the usage section of the [README](../README.md) to `hk.pkl`.
3. Run `hk install` to write the git hooks. If pre-commit installed hooks earlier, run `pre-commit uninstall --hook-type commit-msg --hook-type post-commit --hook-type prepare-commit-msg --hook-type pre-push` first, so that the two tools do not both write the same hook files.
4. Replace any use of `SKIP` to skip a hook. In hk, skip a step by its new step id, for example with the `HK_SKIP_STEPS` environment variable.

## Behaviour changes

Each change below is tied to a script or a test. Changes 1 to 5 follow the design of the package and the verified hk behaviour. Changes 6 to 8 are behaviour changes from the original hooks, and each states its reason and its effect. Change 9 adapts the guidance text to hk.

1. **Hash input.** `Hooks-Config` holds the hex SHA-256 digest of `hk.pkl` only, and `hk.local.pkl` is not hashed. The `U<path>` clean-up that the old script needed is gone. See `src/scripts/add-config-trailer.sh`.
2. **No platform branches for `sed`.** The trailer scripts use `git interpret-trailers` instead of `sed -i`, so no macOS branch exists. See `src/scripts/add-skipped-trailer.sh`.
3. **Stricter shell.** Scripts run with `set -eu`, and the expansions that were unquoted in the old SSH scripts are quoted.
4. **Message file source.** The trailer scripts read the commit message file from the hk template variable `commit_msg_file`, passed through an environment variable, and not from `$1` as given by git.
5. **Skipped hooks source.** The old script read the `SKIP` environment variable. The new script runs `hk config get skip_steps`, because the environment variable is empty when a skip comes from the Pkl file or git configuration. See `docs/hk-behaviour.md`.
6. **Key search narrowed to `*.pub` files.** The old SSH scripts searched every file under `~/.ssh` for the text of `user.signingKey`. The new scripts search only files named `*.pub`. A private key file does not hold the public key text, so the old search could match only public key files or unrelated files such as `known_hosts`. The reason is to stop the search matching unrelated files. The effect is that, if the key text is held only in a file without the `.pub` suffix, the new scripts report that no public key file matches and do nothing. This change is in `src/scripts/add-ssh-signing-key.sh` and `src/scripts/remove-ssh-signing-key.sh`, and `spec/ssh_spec.sh` has a test that ignores files such as `known_hosts`.
7. **Whole-argument matching in the blocking hooks.** The old community health scripts matched the text `--no-verify` or the push option text anywhere in the command line. The new scripts match whole arguments of the owning `git commit` or `git push` process. A commit message that merely contains `--no-verify` is allowed. The tests are in `spec/community_health_spec.sh`.
8. **Sequencer rule.** A commit started directly by another git process, such as the commit that the rebase sequencer runs for `git rebase --continue` after a conflict or for an edited squash or fixup, is allowed by `block-no-verify`. A commit typed by a user or run by `rebase --exec` is still blocked. The tests are in the `block-no-verify on sequencer-driven commits` group in `spec/community_health_spec.sh`.
9. **Guidance text.** The block messages point to the `HK_SKIP_STEPS` environment variable instead of the pre-commit `SKIP` variable.

## Behaviour to know about

These behaviours are carried over from the old hooks or are limits of the new ones. The README gives the detail.

- **Preloaded key removal.** `remove-ssh-signing-key` removes the configured key after every commit, including a key that was already in `ssh-agent` before the commit. This matches the old hook.
- **Passphrase prompt.** `ssh-add` may prompt for a passphrase, and the scripts do not suppress the prompt. Whether the prompt is visible when hk runs the step was not tested.
- **Aliases and abbreviated options.** `block-no-verify` and `block-skip-ci-push` do not expand git aliases and do not recognise abbreviated long options, so `git ci -n` and `git commit --no-ver` are allowed.
- **Git-named wrappers.** A wrapper that is itself named `git` and runs `git commit -n` as its direct child is allowed by the sequencer rule.
- **Advisory only.** A user can remove the hooks, so the blocking steps are advisory and server-side checks remain necessary.
- **The trailer proves nothing about execution.** The `Hooks-Config` trailer does not prove that any hook ran, as was the case for `Pre-Commit-Config`.

## Verifying the migration

Make a throwaway commit and read its message.

```sh
git commit --allow-empty -m 'test migration'
git log -1 --format=%B
```

The output ends with a `Hooks-Config:` trailer. It also holds one `Hooks-Skipped:` trailer for each step that you skipped.
