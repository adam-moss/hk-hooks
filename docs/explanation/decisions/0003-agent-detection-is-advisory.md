---
title: "ADR 0003: agent detection is advisory"
subtitle: What the AI coding agent steps claim, and what they do not
description: Architecture decision record for best-effort detection of AI coding agents in add-agent-trailer and block-agent-commits, with the context, the decision, the consequences, the assumptions, the risks, the constraints, and the alternatives that were rejected.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/bot
---

# ADR 0003: agent detection is advisory

## Status

The direction was accepted by the owner on 2026-12-21, as part of the approved
design: record agent involvement with an `Assisted-by` trailer, and add a step
that blocks it. Four choices made during the build await the owner's
confirmation: not reading `AGENT` and `AI_AGENT`, carrying two executable names,
keeping the trailer signal in `block-agent-commits`, and keeping community
listed variables that a human may set. They are listed under Decision.

## Context

The owner wants a commit to record, or refuse, the involvement of an AI coding
agent.

- No vendor offers a way to ask a subprocess whether an agent started it.
  Anthropic documents one variable: `CLAUDECODE` is set to `1` in the
  subprocesses that Claude Code spawns, and its IDE extensions also set it in
  their integrated terminals. Every other signal comes from third-party
  detection libraries, which can be wrong or stale
  (`docs/reference/hk-behaviour.md`, "Agent table").
- The generic variables `AGENT` and `AI_AGENT` are documented by no vendor, and
  the sources disagree on which comes first, whether `AGENT` counts, and which
  values opt out.
- No source lists the executable names of most agents. Two vendor pages give
  `claude` and `opencode`.
- Every signal can be unset or spoofed. An agent that runs somewhere else, such
  as a remote or web-hosted agent, leaves no trace on the machine.
- A local hook can be removed or skipped.

## Decision

Detection is best effort, and the package says so wherever it matters.
`add-agent-trailer` and `block-agent-commits` share one routine, `agent_detect`
in `src/scripts/lib/agents.sh`, with three signals tried in order, and the first
match wins: the environment, the process tree, and an existing trailer.

- The environment table is the one in `docs/reference/hk-behaviour.md`, and each
  entry is labelled vendor documented or community listed. Only `CLAUDECODE=1`
  is vendor documented.
- The step prints only a display name that is fixed in the script. It never
  prints an environment value, a command line, a path, or a trailer value, and
  it never evaluates one. A presence test uses `${VAR:+x}`, so a credential-like
  variable is never expanded.
- `AGENT` and `AI_AGENT` are not read, because the sources disagree and a
  reading would be a policy that the sources do not support. This awaits the
  owner.
- The process tree compares the base name of the first word of the command line
  of each ancestor of the step shell (`argv[0]`, which a process can set, so the
  signal is spoofable both ways) with `claude` and `opencode` only. This awaits
  the owner.
- `REPL_ID`, which a source calls a weak signal that every Replit workspace has,
  and the Devin marker, which is a file and not a variable, are not used.
- The trailer signal stays in `block-agent-commits`. An agent that unsets its
  variables but writes its own `Co-Authored-By:` trailer would otherwise pass.
  The cost is that a human co-author named like a single-word agent, or whose
  first name is Claude, is blocked. This awaits the owner.
- Community listed variables that a human may set, for example
  `COPILOT_GITHUB_TOKEN`, are kept, and the limit is documented. This awaits the
  owner.
- A different agent adds a second trailer (git's `addIfDifferent`), and a
  trailer that the user wrote is never removed or rewritten.
- The trailer value is the agent display name only. No model is named, because
  no source read exposes it.
- The README and the step headers state that detection is advisory, and
  `docs/reference/standards.md` claims no control for it.
- A separate `require-agent-disclosure` step was dropped from the design: when
  `add-agent-trailer` is present the trailer is always added, so a check that it
  exists can never fail.

## Consequences

- A commit can lack the trailer when the agent is not detected, and can carry
  it, or be blocked, when a human is detected. A human who commits from a Claude
  Code IDE terminal is detected as Claude Code. This was not tested in a real
  IDE.
- A project that needs the rule must enforce it on the server.
  `block-agent-commits` is a convenience.
- Each table entry can become stale. One table and one test for each entry keep
  a change to one edit.
- A user of a generic agent gets no trailer until the owner chooses a policy for
  `AGENT` and `AI_AGENT`.
- An agent started through an interpreter is not found through the process tree.
- A user can bypass the steps with unset variables, `--no-verify`,
  `HK_SKIP_STEPS`, or a rebase pick, which runs no `commit-msg` hook.
- Selecting both steps makes the second block every commit that the first would
  annotate, so the documentation says to select one.

## Assumptions

- The `CLAUDECODE` behaviour is as Anthropic documents it as of 2026-12-21 and
  may change between releases.
- The third-party lists are accurate for the tools they name. This is not proven
  for any agent other than Claude Code, and not proven that an agent keeps its
  marker variable in the `commit-msg` environment.
- A community listed variable is absent from a human's own shell. This is
  unproven, and the `COPILOT_GITHUB_TOKEN` case shows it can fail.

## Risks

| Risk                                            | Impact                                               | Mitigation                                                                          |
| ----------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------- |
| A reader takes the trailer as proof.            | A false sense of assurance about who wrote a change. | The warning in the README, and no standards claim.                                  |
| A human is blocked by `block-agent-commits`.    | A false block, with the way out printed.             | The block message names the display name and the skip. The limits are documented.   |
| An agent changes its variable.                  | Detection stops silently.                            | The table is one place, with one test for each entry, and the sources are recorded. |
| The detection reads information about the user. | A privacy concern if logged.                         | Only a fixed display name is printed.                                               |

## Constraints

- The scripts are written for `sh` and run under `sh`, `bash`, and `zsh`. They
  are not strictly POSIX, because the process tree code uses `ps -ww` (see the
  README). They need git 2.15 or later to read existing trailers.
- The process tree needs `/proc` or `ps`, and under `ps` the executable name can
  be truncated.
- The scripts call no network service and read no file chosen by the
  environment.
- Package contents are immutable once published.

## Alternatives considered

### Detect nothing and require an explicit setting

A variable such as `REPO_POLICY_PACK_AGENT` would be the only signal. It is
predictable and cannot be spoofed by accident, but it records nothing when a
user forgets to set it, which is the case the step exists for. The design notes
that an explicit setting may still be honoured as the first signal. Rejected as
the only signal.

### Read `AGENT` and `AI_AGENT`

These would cover agents that the table does not name. The sources disagree on
the rules, and a bare true value gives no identity for a trailer. Rejected until
the owner chooses a policy.

### Treat detection as enforcement

The step would be presented as a gate. Every signal can be bypassed, so the
claim would be false. Rejected.

### Name the model in the trailer

It would be more informative. No source read exposes the model to a subprocess.
Rejected.

### Detect more executable names

It would find more agents through the process tree. No source gives them, and a
guessed name can match an unrelated program. Rejected until a source is recorded
for each name.
