---
title: repo-policy-pack design
subtitle: A Pkl package of shell-based git hooks for hk
description: Design for repo-policy-pack, a Pkl package that replaces three GitLab pre-commit hook repositories with hk steps whose shell scripts ship inside the package.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/drafting-compass
---

# Repo-policy-pack design

## Status

Approved by the owner on 2026-12-02. No implementation exists yet.

## Intent

The owner maintains three pre-commit hook repositories on GitLab:

- `gitlab.com/adam-moss/pre-commit-trailer`
- `gitlab.com/adam-moss/pre-commit-ssh-git-signing-key`
- `gitlab.com/repo-hooks/pre-commit-community-health`

The owner now uses [hk](https://hk.jdx.dev) instead of pre-commit.
`repo-policy-pack` is a single Pkl package that modernises and replaces all
three. It provides six hooks as hk steps. Each step runs a POSIX shell script,
and every script is stored inside the package, so a consuming repository needs
no script files of its own.

## Goals

- Provide the six hooks listed under Hooks, with behaviour equivalent to the
  upstream hooks except where this document records a change.
- Ship each shell script inside the package and make it usable from `hk.pkl`
  with a single `amends` or `import` of the package.
- Keep scripts readable and auditable, both in the repository and in the command
  that hk runs.
- Publish the package so that it works with hk's package loading, including its
  offline cache.
- Document the package for public readers, in Markdown, with front matter on
  every document.

## Non-goals

- Adding hooks that do not exist upstream.
- Replacing, wrapping, or modifying hk builtin steps.
- Supporting Windows. The upstream scripts are POSIX shell and macOS or Linux
  only.
- Providing a compatibility layer for pre-commit.
- Rewriting history or migrating the old trailers in existing commits.

## Anti-goals

The package fails its purpose, even if it technically works, if any of these are
true:

- A consumer must copy, vendor, or separately install any script.
- A script silently does nothing when its precondition fails in a way that hides
  a policy bypass.
- The generated hk command cannot be read and reviewed by a person.
- An hk upgrade silently changes behaviour without a package release.

## Hooks

| Step id                  | Git hook           | Behaviour                                                                      |
| ------------------------ | ------------------ | ------------------------------------------------------------------------------ |
| `add-config-trailer`     | commit-msg         | Adds a `Hooks-Config:` trailer holding the SHA-256 digest of `hk.pkl`.         |
| `add-skipped-trailer`    | commit-msg         | Adds one `Hooks-Skipped:` trailer for each skipped hook.                       |
| `add-ssh-signing-key`    | commit-msg         | Adds `user.signingKey` to `ssh-agent` when it is an SSH key and is not loaded. |
| `remove-ssh-signing-key` | post-commit        | Removes that key from `ssh-agent` after the commit.                            |
| `block-no-verify`        | prepare-commit-msg | Rejects a commit made with `--no-verify`.                                      |
| `block-skip-ci-push`     | pre-push           | Rejects a push that carries a `skip.ci` or `ci.skip` push option.              |

## Naming decisions

Chosen by the owner:

- Trailers are `Hooks-Config` and `Hooks-Skipped`. They are neutral about the
  hook manager, so a later change of tool does not force another rename.
- Step ids drop the `pre-commit`, `ssh-git`, and `commit` or `push` qualifiers
  that the old repository names carried.
- The package is named `repo-policy-pack` and lives in `/home/claude/hk-hooks`.
- The licence is Apache-2.0.

The step ids `add-config-trailer` and `add-skipped-trailer` were adjusted by the
assistant from the earlier proposal `add-hk-config-trailer`, so that the ids
match the neutral trailer names. The owner approved the design containing these
ids.

## Package structure

```text
repo-policy-pack/
  PklProject
  mise.toml
  LICENSE
  NOTICE
  README.md
  src/
    Hooks.pkl
    Trailers.pkl
    SshSigningKey.pkl
    CommunityHealth.pkl
    scripts/
      add-config-trailer.sh
      add-skipped-trailer.sh
      add-ssh-signing-key.sh
      remove-ssh-signing-key.sh
      block-no-verify.sh
      block-skip-ci-push.sh
      lib/
        process-tree.sh
  tests/
  docs/
```

`Hooks.pkl` aggregates the three family modules. Each family module reads its
scripts with `read()` and defines its steps.

## Approaches considered

hk has no feature for running a script file. A consuming repository downloads
the package as a ZIP, so a script inside it is reachable only through Pkl.

1. **Inline readable text. Chosen.** Each module reads the script and places its
   text into the step command. The text is readable in the hk plan output.
   Evaluation fails if a script contains the hk template markers `{{` or `{%`,
   which hk would otherwise interpret.
2. **Base64.** Each module embeds the script encoded and decodes it at run time.
   It avoids template hazards but makes commands opaque and harder to audit.
   Rejected.
3. **Materialise scripts onto disk at install time.** Pkl cannot write files
   during evaluation, so this needs an extra bootstrap step in every consumer.
   Rejected as it breaks the single import goal.

The owner chose approach 1.

The owner also chose one package with three modules rather than three separate
packages, because one version and one import URL are simpler for consumers.

## Behaviour changes from upstream

All of these are proposals by the assistant that the owner approved as part of
the design:

- `Hooks-Config` holds the hex SHA-256 digest of `hk.pkl` only. It is generated
  with a portable command and no longer needs the `U<path>` clean-up.
  `hk.local.pkl` is not hashed.
- The macOS branches that vary `sed -i` are removed. Trailer edits use
  `git interpret-trailers` operations instead.
- Scripts run with `set -eu`, and the unquoted expansions in the upstream SSH
  scripts are quoted.
- The scripts read the commit message file from a template variable provided by
  hk instead of from `$1`.

## Assumptions

- The owner is the only contributor to the three upstream repositories, so the
  owner may relicense that code under Apache-2.0. This was checked with
  `git shortlog` on 2026-12-02 and shows one author in all three.
- hk passes the commit message file to commit-msg steps as the `commit_msg_file`
  template variable. This is documented in hk source and is to be confirmed
  against the pinned release.
- hk supports `post-commit`. This is not confirmed by the hk documentation read
  so far and must be verified before the SSH removal step is built.
- hk exposes the set of skipped steps to a running step in some form. The
  mechanism is not documented in the pages read so far and must be verified
  before `add-skipped-trailer` is built.
- The package is evaluated by the hk version that matches the pinned
  `package://` URL. The pin is chosen at build time from hk's latest stable
  release, and the exact version is recorded in the README.

## Constraints

- hk does not resolve `@name` dependency imports, so the package imports hk
  `Config.pkl` through a full pinned `package://` URL.
- Package contents are immutable once published, so every change needs a new
  version.
- hk applies its own templating to step commands.
- Scripts must run under `sh` with only POSIX utilities, plus `git`, `ssh-add`,
  and a SHA-256 tool.
- All prose is British English with the Oxford comma. Code and identifiers are
  American English.
- Tools and tasks are declared in `mise.toml`.

## Risks

| Risk                                                                            | Impact                                                   | Mitigation                                                            |
| ------------------------------------------------------------------------------- | -------------------------------------------------------- | --------------------------------------------------------------------- |
| The package is pinned to one hk version.                                        | A new hk release may require a new package release.      | Record the pinned version, and test against it in CI.                 |
| Old commits carry `Pre-Commit-Config` and `Pre-Commit-User-Skipped`.            | Tooling that searches history sees two names.            | Document both names in the README.                                    |
| The process-tree walk in the two blocking hooks depends on `ps` output.         | A different parent chain under hk could break detection. | Isolate it in `lib/process-tree.sh`, test it, and document the limit. |
| `--no-verify` and push options can be bypassed by a user who removes the hooks. | The blocking hooks are advisory, not enforcement.        | State this in the README. Server-side checks remain necessary.        |
| The `Hooks-Config` trailer does not prove any hook ran.                         | Misuse in a threat model.                                | Carry the upstream warning into the README.                           |
| `ssh-add` can prompt for a passphrase.                                          | A hook may block in a non-interactive session.           | Document the behaviour. Do not suppress the prompt.                   |
| Inlined script text could contain hk template markers.                          | hk would alter or fail the command.                      | The Pkl evaluation guard and a test for it.                           |

## Standards applied

The following requirements are applied during implementation, and the README
will list each control the package actually meets:

- OWASP: command injection prevention, which means quoting every expansion and
  passing no untrusted value to a shell as code.
- OWASP: secure defaults and least privilege, which means no network access and
  no files written outside the repository or the commit message file.
- NIST SSDF: version control, review, and testing of the scripts, and a recorded
  licence.
- CIS: not applicable to the package itself beyond the above, so none is
  claimed.

No compliance claim is made beyond what the tests and review show.

## Testing

- Pkl package tests, including a test that proves the template marker guard
  fails.
- Shell tests for each script against throwaway git repositories.
- `shellcheck` on every script.
- `pkl project package` as the build check.

No result is reported without the command output that produced it.

## Left to the builder

- The exact `git interpret-trailers` commands for the two trailer scripts.
- The exact portable SHA-256 command.
- The publish location and the `baseUri` and `packageZipUrl` values, which the
  owner must supply before any release.
- Wording of the README and any further documentation.
