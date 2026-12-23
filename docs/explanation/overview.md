---
title: Overview
subtitle: What repo-policy-pack is, what it replaces, and how its parts fit together
description: An explanation of the repo-policy-pack package, the three GitLab pre-commit repositories it replaces, how its Pkl modules fit together, and the four design decisions that shape it.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/layout-dashboard
---

# Overview

repo-policy-pack is a Pkl package of git hooks for [hk][hk], the git hook
manager. A repository imports one module, assigns the steps it wants to its
hooks, and runs `hk install`. This page explains what the package is for and why
it is built as it is. It does not teach a task (the [first-run
tutorial][tutorial] does) and it does not list every step (the [hook
catalogue][catalogue] does).

## What the package replaces

The package replaces three earlier pre-commit hook repositories, which the
owner maintained on GitLab:

- `pre-commit-trailer`, which added trailers to a commit message.
- `pre-commit-ssh-git-signing-key`, which loaded and removed an SSH signing key.
- `pre-commit-community-health`, which blocked certain commands and checked for
  community files.

The owner now uses hk instead of pre-commit. The [migration guide][migration]
maps the old hook identifiers and trailer names to the steps in this package.

## How the modules fit together

The package has one entry module, `Hooks`, which groups the steps by the git
hook that runs them. Each family of steps lives in its own module, and the
shared pieces live in two more.

| Module            | Holds                                                                     |
| ----------------- | ------------------------------------------------------------------------- |
| `Hooks`           | The mappings a consumer assigns to hooks, and the REUSE step function.    |
| `Trailers`        | The trailer steps, the sign-off check, and the agent steps.               |
| `SshSigningKey`   | The steps that load and remove an SSH signing key.                        |
| `CommunityHealth` | The blocking steps, the community file check, and the push checks.        |
| `Reuse`           | The two REUSE steps.                                                      |
| `Options`         | The typed, validated options and the helpers that turn them into strings. |
| `Script`          | The loader that reads a shell script and refuses template markers.        |

The diagram below shows the dependencies. `Hooks` imports each family module,
the family modules import `Options` and `Script`, and `Script` reads the shell
scripts that sit beside the modules.

```mermaid
flowchart TD
    consumer["hk.pkl of a consuming repository"] --> hooks["Hooks"]
    hooks --> trailers["Trailers"]
    hooks --> sshSigningKey["SshSigningKey"]
    hooks --> communityHealth["CommunityHealth"]
    hooks --> reuse["Reuse"]
    trailers --> options["Options"]
    communityHealth --> options
    reuse --> options
    trailers --> script["Script"]
    sshSigningKey --> script
    communityHealth --> script
    reuse --> script
    script --> scripts["shell scripts under src/scripts"]
```

## Four decisions that shape the package

Each decision has a [decision record][decisions] that states the alternatives
that were rejected. The short form follows.

- **The scripts travel inside the package.** hk has no feature for running a
  script file from a package, and a consumer must not copy a script. So each
  script is read by Pkl and inlined into the step command, where hk prints it. A
  person can read what runs ([ADR 0001][adr-1]).
- **Options reach scripts as environment variables.** A setting is a typed Pkl
  value, checked when `hk.pkl` is evaluated, and it reaches the script as data
  in a `REPO_POLICY_PACK_*` variable, never as code ([ADR 0002][adr-2]).
- **Agent detection is advisory.** The agent steps look for signals that an AI
  coding agent is running. Only one agent documents a signal of its own, so
  detection is a best effort and never proof ([ADR 0003][adr-3]).
- **The REUSE steps are separate and need project facts.** The holder and the
  licence have no sensible default, so a function builds the steps from a typed
  options object ([ADR 0004][adr-4]).

## What the package does not do

- It does not publish itself. The package URI in `PklProject` is a placeholder
  until the owner publishes a release.
- It does not enforce anything on the server. A hook runs on a developer
  machine, and `git commit --no-verify` is blocked only when the
  `block-no-verify` step runs. A server-side control is a separate matter.
- It does not prove that an agent made a commit, or that one did not.

## Assumptions, risks, and constraints

### Assumptions

- A consumer uses hk 2.18.0, which the package imports by a pinned URL.
- A consumer runs the hooks on Linux or macOS, with git, a POSIX shell, and the
  tools named in the [hook catalogue][catalogue].

### Risks

- Every change of the pinned hk version needs a new package release, because hk
  does not resolve `@name` imports.
- A blocking step reads the git command line from the process tree, so it can be
  bypassed by a wrapper, and it is not a security control. See
  [Standards][standards].

### Constraints

- A consumer must not copy, vendor, or separately install a script.
- The scripts contain no network client. This is a source review, not a test
  (see [Standards][standards]).

[adr-1]: decisions/0001-inline-scripts.md
[adr-2]: decisions/0002-options-through-environment.md
[adr-3]: decisions/0003-agent-detection-is-advisory.md
[adr-4]: decisions/0004-reuse-steps.md
[catalogue]: ../reference/hook-catalogue.md
[decisions]: decisions/index.md
[hk]: https://hk.jdx.dev/
[migration]: ../how-to/migration.md
[standards]: ../reference/standards.md
[tutorial]: ../tutorials/first-run.md
