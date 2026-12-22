---
title: "ADR 0001: inline the hook scripts into the step commands"
subtitle: How the shell scripts travel inside the repo-policy-pack package
description: Architecture decision record for shipping each hook script as readable text inside the Pkl package, with the context, the decision, the consequences, and the alternatives that were rejected.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/file-code
---

# ADR 0001: inline the hook scripts into the step commands

## Status

Accepted by the owner on 2026-12-02, as part of the approved design.

## Context

repo-policy-pack must give a consuming repository six hooks with a single import
of the package. Each hook is a POSIX shell script.

- hk has no feature for running a script file from a package. A step has a
  command string.
- A consuming repository downloads the package as a ZIP, so a script inside the
  package is reachable only through Pkl, with a relative `read()`.
- Pkl cannot write files during evaluation, so it cannot place a script on disk
  for hk to run.
- hk renders each step command through a template engine, so a command that
  holds `{{` or `{%` is interpreted rather than run verbatim.
- The design sets an anti-goal that a consumer must not copy, vendor, or
  separately install any script, and an anti-goal that the generated command
  must be readable and reviewable by a person.

## Decision

Each family module reads its scripts with `read()` through `Script.load` and
places the text into the `check` of the step. The command that hk runs is the
script text, readable in the hk plan output. `Script.load` fails evaluation,
naming the file and the marker, when the text contains `{{` or `{%`.

Two further choices follow from the decision:

- A value that hk must template, such as the commit message file path, travels
  in the step `env` mapping and not in the command. The command expands the
  environment variable inside double quotes. hk 2.15.0 has no shell quoting
  filter for templates, so this keeps the rendered value out of the shell parser
  (`docs/reference/hk-behaviour.md`).
- The two blocking scripts share `src/scripts/lib/process-tree.sh`. Each step
  command is one inlined script, so `src/CommunityHealth.pkl` puts the shared
  functions in front of each blocking script.

## Consequences

- A consumer needs one import and no script files, and the package ZIP carries
  the scripts. Because the scripts use relative `read()` calls, the ZIP must
  keep all of `src/`. The `exclude` list in `PklProject` leaves `src/` in place.
- A person can read the command in the hk plan output, which meets the
  readability anti-goal.
- No script may contain `{{` or `{%`. The guard turns a silent corruption into
  an evaluation error, and `tests/pkl/Script.test.pkl` proves the guard fails.
- The command is as long as the script, and the blocking hooks repeat the shared
  functions in each command.
- A change to a script needs a new package release, because package contents are
  immutable once published.
- The packaged relative `read()` was proven through both the pkl CLI and hk,
  with a locally built ZIP, in `spec/e2e_spec.sh` and
  `docs/reference/hk-behaviour.md`.

## Alternatives considered

### Base64

Each module would embed the script encoded and decode it at run time. This
avoids the template hazard, because encoded text holds no braces. It makes the
command opaque, so a reviewer cannot read what runs without decoding it, which
breaks the readability anti-goal. Rejected.

### External script path

Each step would run a script file at a path, and a consumer would obtain the
file. Pkl cannot write files during evaluation, so this needs an extra bootstrap
step in every consumer to copy or install the scripts. That breaks the single
import goal and the anti-goal against vendoring. Rejected.

### Hk native

The design records that hk has no feature for running a script file, and its
non-goals exclude replacing, wrapping, or modifying hk builtin steps. Whether hk
builtins could reproduce the behaviour of the six hooks was not investigated,
because the non-goal made it out of scope. Rejected as out of scope, not as
proven impossible.
