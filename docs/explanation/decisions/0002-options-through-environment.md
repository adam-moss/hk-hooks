---
title: "ADR 0002: pass step options through environment variables"
subtitle: How the settings of a configurable repo-policy-pack step reach its script
description: Architecture decision record for typed, validated Pkl option objects whose values travel to the shell scripts as data in step environment variables, with the context, the decision, the consequences, the assumptions, the risks, the constraints, and the alternatives that were rejected.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/settings-2
---

# ADR 0002: pass step options through environment variables

## Status

Accepted by the owner on 2026-12-21, as part of the approved design
(`docs/explanation/design/2026-12-21-more-hooks-design.md`, approach 1).

## Context

Four of the six optional steps need settings that the first release did not: the
files that must exist, the forges to search, the protected branch patterns,
whether a force update or a deletion is allowed, whether a sign-off must name
the author, and the trailer key.

- A step command is script text that hk renders through a template engine and
  then runs in a shell. Any value that is written into that text is read as code
  by the shell, and a value that holds `{{` or `{%` is read as a template.
- The first release already solved this for the commit message file path: the
  value travels in the step `env` mapping, and the script expands it inside
  double quotes (ADR 0001, and `docs/reference/hk-behaviour.md`, "Passing the
  message file path to a step safely").
- Two of the steps also read the ref lines of a push. hk exposes them as the
  template value `hook_stdin`, which can hold a branch name full of shell
  metacharacters. The probe in `docs/reference/hk-behaviour.md` ("Pre-push
  input") shows that such a name reaches a step intact through a step `env`
  entry, and that nothing runs.
- A project changes the protected branch list and the required file list first,
  so hard-coded values are not enough.

## Decision

Each configurable step has a Pkl function in its family module, and the function
takes a typed options object from `src/Options.pkl`.

- Pkl validates every value when `hk.pkl` is evaluated, before hk sees the step.
  Names and branch patterns must match `[A-Za-z0-9._/*-]+`. A trailer key must
  match `[A-Za-z0-9][A-Za-z0-9-]*`, because git accepts nothing else in a
  trailer key. A list that a step needs must not be empty, and `forges` holds
  only `github`, `gitlab`, and `forgejo`.
- The function returns an hk step whose settings travel in
    `REPO_POLICY_PACK_*` entries of the step `env`. A list travels as one string
    with single spaces, built by `Options.joinList`, which fails evaluation for
    a value that holds whitespace. A boolean travels as the word `true` or
    `false`.
- The scripts treat every such value as data. They split a list by hand with
  globbing switched off, quote every expansion, and use a value only as text to
  compare. The trailer key is checked again in the script, so that a step built
  outside Pkl cannot pass a bad key.
- The values that hk must render, `commit_msg_file` and `hook_stdin`, travel the
  same way, in `REPO_POLICY_PACK_MESSAGE_FILE` and `REPO_POLICY_PACK_REFS`.
- The defaults live only in `Hooks.optionalCommitMsg` and
  `Hooks.optionalPrePush`. The `steps` mappings of the family modules are
  unchanged, so a consumer of the first release sees no change.

## Consequences

- A hostile branch name, author name, or trailer value cannot run as code. The
  tests that show this are listed in `docs/reference/standards.md`.
- Pkl rejects a bad value with a type error at evaluation, so a consumer learns
  of the mistake when it edits `hk.pkl` and not when it commits. The validation
  is defence in depth, and the quoting in the scripts is the control that the
  safety rests on.
- A consumer sets an option with a function call and an options object, which is
  more to write than a plain value. The README shows each form.
- A new option needs a change in `src/Options.pkl`, in the Pkl function, and in
  the script, and a new package release.
- An option value cannot hold whitespace, so a file name or branch pattern with
  a space is not supported.
- `protected` is a reserved word in Pkl, so the option is written with
  backticks.
- All ref lines of a push travel in one environment string, so a push of several
  hundred to a thousand refs can exceed the limit for one string on Linux
  (128 KiB) and fail with "Argument list too long" before the script runs. The
  step fails closed, and the way out is `HK_SKIP_STEPS` for that push. The final
  review reproduced it with 1,200 tags pushed to a local bare repository. It is
  not otherwise tested, the threshold was not measured, and reading the refs
  from standard input was not examined.

## Assumptions

- hk 2.15.0 renders the `env` values of a step through its template engine and
  passes them to the step shell unchanged. This is proven for the commit message
  path and for the hostile ref names in the probe, and not for every character.
  The characters `<` and `>` were not tested.
- Git and hk keep passing the environment to hooks.

## Risks

| Risk                                                   | Impact                                                           | Mitigation                                                                                                                                                                                                                                                                                                               |
| ------------------------------------------------------ | ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| A script expands an option value without quotes.       | The value is split or globbed, and in the worst case run.        | Every expansion is quoted, globbing is switched off where a list is split, `shellcheck` runs on every script, and the hostile value tests cover the steps that read refs.                                                                                                                                                |
| Pkl validation and the script check drift apart.       | A value passes one and fails the other.                          | The trailer key is checked in both places against the same rule, and a test covers each rejected value.                                                                                                                                                                                                                  |
| An option name suggests a narrower effect than it has. | A consumer expects less protection or more freedom than it gets. | The doc comments of `ProtectedBranchOptions` and the README state the rule. The name `allowForcePush` lifts every update of a protected branch, not only a forced one, and awaits the owner's confirmation. The rule that every update of a protected branch is blocked by default also awaits the owner's confirmation. |

## Constraints

- hk applies its own templating to step commands and `env` values, so a value
  that holds `{{` or `{%` cannot be passed.
- Package contents are immutable once published, so every change needs a new
  version.
- The scripts are written for `sh` and run under `sh`, `bash`, and `zsh`. They
  are not strictly POSIX, because some use utilities such as `ps -ww` and
  `grep -r --include` (see the README).

## Alternatives considered

### Write the values into the command

Pkl would build the command text with the values in it. This is the shortest
form. It lets a value reach the shell parser as code, and it exposes the value
to the template engine. Rejected, as the anti-goal that a configuration value
must not be interpretable as shell code forbids it.

### One global options object for the package

A single object would hold every setting. A change to one setting then changes
every step, and a step cannot be left out of the options. Rejected in the design
as approach 2.

### Hard-coded defaults only

The simplest form, and it needs no validation. A protected branch list and a
required file list are the first things a project changes. Rejected in the
design as approach 3.

### A configuration file read by the script

Each script would read a file in the consuming repository. The consumer would
have to add and maintain a file, which breaks the goal of one import and no
script files in the consumer, and the file path would itself be a value to
protect. Rejected.
