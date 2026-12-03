---
title: hk-hooks
subtitle: Shell-based git hooks for hk
description: A Pkl package of six shell-based git hooks for the hk git hook manager, with every script shipped inside the package.
owner: Adam Moss
diataxis_type: reference
---

# hk-hooks

hk-hooks is a Pkl package that provides six git hooks as steps for [hk](https://hk.jdx.dev). Each step runs a POSIX shell script, and every script is stored inside the package, so a consuming repository needs no script files of its own.

The package replaces three earlier pre-commit hook repositories: `pre-commit-trailer`, `pre-commit-ssh-git-signing-key`, and `pre-commit-community-health`. See [docs/migration.md](docs/migration.md) for the mapping from the old hook identifiers and trailer names.

> **Warning:** The presence of a `Hooks-Config:` trailer does not prove that any hook ran. A commit can carry the trailer when it was made with `--no-verify`, when the hooks were removed, or when someone typed the trailer by hand. Do not rely on the trailer in a threat model without a server-side check.

## Pinned hk version

The package is built and tested against hk 2.15.0. Its `Config.pkl` is imported through this pinned URL:

```text
package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl
```

hk does not resolve `@name` dependency imports, so the full URL is written in each module. Every change of the pinned hk version needs a new package release. The behaviour of hk 2.15.0 that the hooks depend on is recorded, with the command output that proves it, in [docs/hk-behaviour.md](docs/hk-behaviour.md).

## Hooks

| Step id | Git hook | Behaviour |
|---|---|---|
| `add-config-trailer` | commit-msg | Adds a `Hooks-Config:` trailer holding the SHA-256 digest of `hk.pkl`. |
| `add-skipped-trailer` | commit-msg | Adds one `Hooks-Skipped:` trailer for each skipped hook. |
| `add-ssh-signing-key` | commit-msg | Adds `user.signingKey` to `ssh-agent` when it is an SSH key and is not loaded. |
| `remove-ssh-signing-key` | post-commit | Removes that key from `ssh-agent` after the commit. |
| `block-no-verify` | prepare-commit-msg | Rejects a commit made with `--no-verify` or `-n`. |
| `block-skip-ci-push` | pre-push | Rejects a push that carries a `skip.ci` or `ci.skip` push option. |

The `Hooks` module groups the steps by git hook: `Hooks.commitMsg`, `Hooks.postCommit`, `Hooks.prepareCommitMsg`, and `Hooks.prePush`. Assign each mapping to the `steps` of the matching hook.

## Usage

Create or edit `hk.pkl` in the consuming repository. The `import` line below uses the placeholder package URI from `PklProject`. Replace it with the released URI once the owner has published the package (see Release checklist).

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.15.0/hk@2.15.0#/Config.pkl"

import "package://example.invalid/hk-hooks@0.1.0#/src/Hooks.pkl"

hooks {
  ["commit-msg"] { steps = Hooks.commitMsg }
  ["post-commit"] { steps = Hooks.postCommit }
  ["prepare-commit-msg"] { steps = Hooks.prepareCommitMsg }
  ["pre-push"] { steps = Hooks.prePush }
}
```

Then run `hk install` to write the git hooks. This shape is the one that `spec/e2e_spec.sh` builds and runs against real git and real hk 2.15.0, using the package built from this repository.

To use only some steps, select them by key instead of assigning the whole mapping, for example `steps { ["block-no-verify"] = Hooks.prepareCommitMsg["block-no-verify"] }`. That selection form is not exercised by the end-to-end spec.

### Requirements on the machine

The scripts run under `sh` and need only POSIX utilities, plus the following tools.

- `git`, for every step.
- `hk` on `PATH`, for `add-skipped-trailer`, which runs `hk config get skip_steps`.
- `sha256sum` or `shasum`, for `add-config-trailer`.
- `ssh-add`, for the two signing key steps.
- `/proc` on Linux, or `ps` elsewhere, for the two blocking steps.

## Behaviour notes

### Hooks-Config and Hooks-Skipped

`Hooks-Config` holds the hex SHA-256 digest of `hk.pkl` at the repository root. `hk.local.pkl` is not hashed. `Hooks-Skipped` appears once for each skipped step, taken from `hk config get skip_steps`, which merges the Pkl, git configuration, and environment sources. Both scripts are idempotent, because hk runs `commit-msg` again on `git commit --amend`. Each run replaces the existing trailers, so an amend never adds duplicates and a skip list that becomes empty removes the old `Hooks-Skipped` trailers.

A rebase pick does not run `commit-msg`, so replayed commits keep their trailers unchanged. A rebase reword does run it.

### SSH signing key steps

- The key search is narrowed to public key files. The scripts search `$HOME/.ssh` for files named `*.pub` that contain the text of `user.signingKey`, and treat the file name without `.pub` as the private key. The upstream hook searched every file under the directory. The narrowing is a behaviour change from the original hooks. A private key file does not hold the public key text, so the wider search could match only public key files or unrelated files such as `known_hosts` (see docs/migration.md).
- `add-ssh-signing-key` does nothing, and says why on standard error, when `user.signingKey` is unset, is not an SSH public key (for example a GPG key identifier), matches no `*.pub` file, matches more than one `*.pub` file, or names a public key whose private key file is missing.
- `ssh-add` may prompt for a passphrase, and the scripts do not suppress the prompt. Whether the prompt is visible when hk runs the step was not tested. A step that waits for a passphrase in a non-interactive session can block the commit.
- `remove-ssh-signing-key` removes the configured key after every commit, including a key that was already loaded before the commit started. `add-ssh-signing-key` returns early when the key is already loaded, so the removal step cannot tell a key it added from a key the user loaded. This matches the upstream behaviour. `ssh_spec.sh` tests the removal of a loaded key.
- hk runs `post-commit` after every replayed commit in a rebase, so the removal step runs many times in a rebase and does nothing when the key is not loaded.

### Blocking steps

Both blocking steps read the command line of the owning `git` process from the process tree, because git does not pass the options to a hook. Matching is on whole arguments, so a commit message that contains the text `--no-verify` is allowed, and a remote named `skip.ci-mirror` is allowed.

- Aliases are not expanded. `git ci -n`, where `ci` is an alias for `commit`, is not detected, so the hook allows it.
- Abbreviated long options are not detected. `git commit --no-ver` is allowed, although git accepts the abbreviation.
- A commit started directly by another git process is allowed (the sequencer rule). Git's sequencer runs a child `git commit -n` for `rebase --continue` after a conflict and for an edited squash or fixup. When the owning git process has a git process as its direct parent, `block-no-verify` treats the commit as the sequencer's own and allows it. A commit typed by a user, run by an alias, or run by `rebase --exec` has a shell as its parent and is still blocked. A wrapper that is itself named `git` and runs `git commit -n` as its direct child is allowed in error.
- Where `/proc` is not available (for example macOS), the scripts fall back to `ps`, which prints the arguments as one string. The fallback splits on blanks and so loses argument boundaries. It can block a commit whose message holds a blocked word, and `spec/community_health_spec.sh` tests that splitting. Whether it can also allow a commit that the `/proc` path blocks is not proven, because an empty argument vanishes in the fallback.
- When a hook has no git ancestor, the scripts allow and exit 0.
- On a block, the script prints a `Received:` line with the full command line of the git process. A push URL with embedded credentials would appear in that output.
- Set `HOOKS_DEBUG` to a non-empty value to trace either script.

## Assumptions

- The owner is the only contributor to the three upstream repositories, so the owner may relicense that code under Apache-2.0. This was checked with `git shortlog` on 2026-12-02 and shows one author in all three.
- hk passes the commit message file to commit-msg steps as the `commit_msg_file` template variable. This is proven for hk 2.15.0 outside linked worktrees (docs/hk-behaviour.md). The value in a linked worktree is not proven.
- hk supports `post-commit`. This is proven for hk 2.15.0.
- A running step learns the skipped steps by running `hk config get skip_steps`. This is proven for the Pkl, git configuration, and environment sources. Steps skipped by profile, condition, or file selection are not proven to be reported.
- hk 2.15.0 is the latest stable hk release. This was derived from several sources on 2026-12-03, and the stable flag on the GitHub release page could not be checked. Check the release page before publishing.
- The package is evaluated by the hk version that matches the pinned `package://` URL.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| The package is pinned to one hk version. | A new hk release may require a new package release. | The pinned version is recorded here, and the tests run against it. |
| Old commits carry `Pre-Commit-Config` and `Pre-Commit-User-Skipped`. | Tooling that searches history sees two names. | Both names are documented in docs/migration.md. |
| The process-tree walk in the two blocking hooks depends on `/proc` or `ps` output. | A different parent chain under hk could break detection. | The walk is isolated in `src/scripts/lib/process-tree.sh` and tested. The limits are listed under Blocking steps. |
| `--no-verify` and push options can be bypassed by a user who removes the hooks. | The blocking hooks are advisory, not enforcement. | Server-side checks remain necessary. |
| The `Hooks-Config` trailer does not prove any hook ran. | Misuse in a threat model. | The warning at the top of this document. |
| `ssh-add` can prompt for a passphrase. | A hook may block in a non-interactive session. | Documented. The prompt is not suppressed. |
| A key that was loaded before the commit is removed after it. | The user must load the key again. | Documented. This matches the upstream behaviour. |
| Inlined script text could contain hk template markers. | hk would alter or fail the command. | `Script.load` fails evaluation on `{{` or `{%`, and `tests/pkl/Script.test.pkl` covers it. |
| hk ignores `packageZipUrl` and derives the ZIP URL from `baseUri`. | A release whose `baseUri` does not serve the ZIP at the derived URL fails in hk, and works in the pkl CLI. | See the Release checklist. |
| The package placeholders are not released values. | A consumer cannot use the package until the owner publishes it. | See the Release checklist. |
| A push URL with credentials is printed by a block message. | Credentials appear in the hook output. | Not mitigated. Avoid credentials in push URLs. |

## Constraints

- hk does not resolve `@name` dependency imports, so the package imports hk `Config.pkl` through the full pinned `package://` URL.
- Package contents are immutable once published, so every change needs a new version.
- hk applies its own templating to step commands, so no script may contain `{{` or `{%`.
- Scripts must run under `sh` with only POSIX utilities, plus `git`, `hk`, `ssh-add`, and a SHA-256 tool.
- Windows is not supported.
- Tools and tasks are declared in `mise.toml`.

## Development

Install the tools with mise, then run the tasks. ShellSpec 0.28.1 is not installed by mise in every environment. Set `HK_HOOKS_SHELLSPEC` to the path of the `shellspec` executable. Set `HK_HOOKS_PKL_CA` to a CA bundle path when Pkl needs one to fetch the hk package. TLS verification stays on.

```text
mise run check        # evaluates every Pkl module and runs shellcheck
mise run test:pkl     # runs the Pkl tests
mise run test:shell   # runs ShellSpec under sh, bash, and zsh
mise run package      # builds the package ZIP into .pkl-package
```

The package ZIP holds `src/`, `LICENSE`, `NOTICE`, and this README. It does not hold `PklProject`, because `pkl project package` writes the project metadata to a separate file (`hk-hooks@0.1.0`) next to the ZIP. The `exclude` list in `PklProject` leaves out tests, specs, documentation, and `mise.toml`. The scripts are read with relative `read()` calls, so all of `src/`, including `src/scripts/lib/`, stays in the ZIP.

## Release checklist

The values in `PklProject` for `baseUri` and `packageZipUrl` are placeholders on the reserved `example.invalid` host. They are not release values. The owner must complete these steps before any release. Nothing in this repository publishes the package.

1. Choose the publish location and replace `baseUri` and `packageZipUrl` in `PklProject`. hk ignores `packageZipUrl` and fetches `https://<host>/<path>@<version>.zip`, derived from `baseUri`. The real `baseUri` must therefore serve the ZIP at exactly that URL, and the metadata file at `https://<host>/<path>@<version>`.
2. Once the location exists, run `pkl project package . --output-path <directory>` without `--skip-publish-check`, and confirm the build succeeds. The `mise run package` task skips the publish check, because the placeholder `baseUri` fails it.
3. Check that the hk 2.15.0 release is flagged as stable on the GitHub release page.
4. Update the `import` line in the usage example above to the released URI.
5. Upload the ZIP, its metadata file, and the checksums, and then evaluate a consuming `hk.pkl` with hk to confirm the package resolves.

## Licence

Apache-2.0. See `LICENSE` and `NOTICE`. The standards that the package meets are listed, with evidence, in [docs/standards.md](docs/standards.md).
