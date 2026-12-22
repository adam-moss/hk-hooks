---
title: repo-policy-pack additional hooks design
subtitle: Community file checks, push guards, sign-off checks, and AI agent disclosure
description: Design for six further repo-policy-pack steps that work with GitHub, GitLab, and Forgejo repositories, and that record or restrict AI coding agent involvement through an Assisted-by trailer.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/drafting-compass
---

# Repo-policy-pack additional hooks design

## Status

Written on 2026-12-21, and reviewed by the owner on the same day ("Looks ok").
The owner approved the direction in conversation: build everything in one plan,
accept a file from any supported forge location, and use `Assisted-by` as the
agent trailer. The six steps are now implemented on the branch
`feature/more-hooks`. The Revision section lists where the implementation
differs from the text above. The owner set the version number of the release
that carries them to 0.2.0.

This document supersedes the non-goal "Adding hooks that do not exist upstream"
in `2026-12-02-repo-policy-pack-design.md`. Every other part of that design
still applies.

## Intent

`repo-policy-pack` replaces three of the owner's GitLab pre-commit repositories.
The owner now wants it to grow past that, in two directions:

1. More community health hooks, for repositories hosted on GitHub, GitLab, or
   Forgejo.
2. Detection of AI coding agents, so that a commit can record, or refuse, agent
   involvement.

## Goals

- Add six steps, listed under Hooks.
- Make each file-related check accept the locations of GitHub, GitLab, and
  Forgejo, so that no forge is treated as the default.
- Record agent involvement with the `Assisted-by` trailer, following the
  convention that several projects use, without claiming that the agent authored
  or certified the change.
- Reuse the existing script, trailer, and process-tree machinery, including its
  empty-message and merge-message safeguards.
- Keep every step usable with one import and with no script files in the
  consuming repository.

## Non-goals

- Duplicating hk builtins. hk 2.15.0 already has `detect-private-key`,
  `check-merge-conflict`, `check-added-large-files`,
  `check-conventional-commit`, `no-commit-to-branch`, and several YAML linters.
  This package adds none of those. A consumer should use the builtins for them.
- Enforcing anything on a server. Every step here is advisory, because a user
  can remove a local hook.
- Proving that an agent did or did not write a change. Detection is best effort.
- Detecting an agent that leaves no trace on the machine, for example a remote
  or web-hosted agent.
- Detecting the model in use. No source read so far exposes it to a subprocess,
  so the trailer names the agent only.
- Calling any forge API, or reading any network resource, from a hook.
- Supporting Windows.

## Anti-goals

The change fails its purpose, even if it technically works, if any of these are
true:

- A file check fails a repository because it uses GitLab or Forgejo conventions
  instead of GitHub conventions.
- A step that adds a trailer turns an abandoned commit into a real commit, or
  fuses the trailer into a merge subject. Both bugs existed once in the trailer
  steps and were fixed.
- Agent detection runs a command or reads a file chosen by the environment, or
  writes an environment value into a shell as code.
- A configuration value from `hk.pkl` can be interpreted as shell code.
- The package presents agent detection as proof.

## Hooks

| Step id                       | Git hook   | Behaviour                                                                                                  |
| ----------------------------- | ---------- | ---------------------------------------------------------------------------------------------------------- |
| `check-community-files`       | pre-push   | Fails when a required community file is missing or empty, accepting any supported forge location.          |
| `check-signoff`               | commit-msg | Fails when the message has no `Signed-off-by:` trailer. Optionally requires it to match the commit author. |
| `block-protected-branch-push` | pre-push   | Rejects a push that updates, deletes, or force-updates a protected branch.                                 |
| `block-fixup-push`            | pre-push   | Rejects a push that contains a `fixup!`, `squash!`, or `amend!` commit, or a work-in-progress commit.      |
| `add-agent-trailer`           | commit-msg | Adds an `Assisted-by:` trailer naming a detected agent.                                                    |
| `block-agent-commits`         | commit-msg | Rejects a commit when an agent is detected. For projects that forbid agent contributions.                  |

The owner was shown a seventh step, `require-agent-disclosure`, in conversation.
It is removed: when `add-agent-trailer` is present, the trailer is always added,
so a separate check that the trailer exists can never fail.
`block-agent-commits` covers the policy case. This is a change by the assistant,
for the owner to confirm.

`check-community-files` replaces the earlier idea of a YAML check for
`FUNDING.yml` and issue form configuration. hk already ships `yamllint`, `ryl`,
and `yq`, and a shell script cannot validate YAML reliably. The README will show
how to point those builtins at the same files.

## Forge file locations

The file checks accept a superset: a file satisfies a requirement if it exists,
and is not empty, in any location that any of the selected forges honours. The
default selection is all three forges. This can pass a file that one specific
forge ignores. That risk is accepted and documented, because the alternative is
to fail repositories that are correct for their own forge.

Locations confirmed from forge documentation on 2026-12-21:

| Item                                                                                 | GitHub                                          | GitLab                                        | Forgejo                                                                                                                       |
| ------------------------------------------------------------------------------------ | ----------------------------------------------- | --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| Community files such as CODE_OF_CONDUCT, CONTRIBUTING, SECURITY, SUPPORT, GOVERNANCE | repository root, `.github`, or `docs`           | not confirmed                                 | not confirmed                                                                                                                 |
| Issue templates                                                                      | `.github/ISSUE_TEMPLATE`                        | `.gitlab/issue_templates`, `.md` only         | `.forgejo`, `.gitea`, `.github`, or `docs`, with an `issue_template` or `ISSUE_TEMPLATE` directory, `.md`, `.yaml`, or `.yml` |
| Pull or merge request template                                                       | `.github/pull_request_template.md` and variants | `.gitlab/merge_request_templates`, `.md` only | one file named `PULL_REQUEST_TEMPLATE` or `pull_request_template`, in the same four directories                               |
| CODEOWNERS                                                                           | root, `.github`, or `docs`                      | root, `docs`, or `.gitlab`                    | not confirmed                                                                                                                 |
| FUNDING                                                                              | `.github/FUNDING.yml`                           | none known                                    | documented by Forgejo, location not read                                                                                      |
| Inheritance from an organisation-wide repository                                     | yes, from a public `.github` repository         | not applicable to this check                  | not supported for templates                                                                                                   |

Entries marked "not confirmed" are verified in plan Task 1 against forge
documentation before any script depends on them. Until then the table in the
script carries only confirmed entries, and the remaining entries are accepted
from the repository root, `docs`, and the forge directories (`.github`,
`.gitlab`, `.forgejo`, `.gitea`) as a documented assumption.

Correction (plan Task 3): the earlier GitLab CODEOWNERS cell read
`.gitlab/CODEOWNERS` only. GitLab documentation, read in plan Task 1 and
recorded in `docs/reference/hk-behaviour.md`, says GitLab checks `CODEOWNERS` in
the root, then `docs/CODEOWNERS`, then `.gitlab/CODEOWNERS`, and uses the first
match. The cell now lists all three.

Where the evidence says a location is "not documented" (GitLab and Forgejo
community files such as CODE_OF_CONDUCT, CONTRIBUTING, and SECURITY),
`check-community-files` applies a documented assumption through
`lib/forge-paths.sh`: the root and `docs` are accepted for every forge, together
with the forge directories `.gitlab` (GitLab), and `.forgejo`, `.gitea`, and
`.github` (Forgejo). The directory `.github` is accepted with the default forge
selection because GitHub honours it. Setting `forges` to `gitlab` alone rejects
a file that exists only in `.github`. The check reads the working tree at the
repository root, not the tree of the pushed commits, so an uncommitted file
passes. The set of directories belongs to the forge and applies to every
required name, `README` and `LICENSE` included, so a file such as `docs/LICENSE`
or `.github/LICENSE` passes although no forge documents that place. These are
accepted risks of the superset approach.

## Configuration

The six steps need settings that the existing steps do not, for example the
protected branch names. Pkl modules expose a function for each configurable
step. A function takes a typed options object, validates it at evaluation time,
and returns an hk step whose settings travel in step environment variables. This
is the same pattern as `REPO_POLICY_PACK_MESSAGE_FILE`: configuration is data
that a script expands inside double quotes, never code.

Validation rules, enforced by Pkl before hk sees the step:

- Names and branch patterns match `^[A-Za-z0-9._/*-]+$`.
- The agent trailer key matches `^[A-Za-z0-9][A-Za-z0-9-]*$`, because git
  accepts only letters, digits, and `-` in a trailer key. It is checked again by
  the script.
- Lists are non-empty where a step needs a value.
- `forges` contains only `github`, `gitlab`, and `forgejo`.

`Hooks.pkl` builds the defaults itself, in `optionalCommitMsg` and
`optionalPrePush`, from default option objects. The `steps` mappings of the
family modules are unchanged (see Revision).

Defaults:

- `check-community-files` requires `README`, `LICENSE`, `CODE_OF_CONDUCT`,
  `CONTRIBUTING`, and `SECURITY`, with a configurable `inherited` list of names
  that are skipped because an organisation supplies them.
- `block-protected-branch-push` protects `main` and `master`, and blocks every
  update, creation, force update, and deletion of them (see Revision).
- `check-signoff` requires a `Signed-off-by:` trailer, and `matchAuthor` is off.
- `add-agent-trailer` uses the trailer key `Assisted-by`, configurable.

## Agent detection

Detection uses three signals, in this order, and reports the first match.

1. **Explicit environment.** Claude Code sets `CLAUDECODE` to `1` for every
   command it runs through its shell tools and for its hook commands, according
   to Anthropic's documentation. Other agents are matched on variables that
   third-party detection libraries list, for example `GEMINI_CLI`,
   `CODEX_SANDBOX`, `CODEX_THREAD_ID`, `CURSOR_AGENT`, and `OPENCODE`. Only the
   Claude Code variable is confirmed from the vendor. Every other entry is
   community knowledge and is recorded as such. The cross-tool `AGENT` and
   `AI_AGENT` convention is not read (see Revision).
2. **Process tree.** The step looks for a known agent executable name among the
   ancestors of the step shell, using `lib/process-tree.sh`. Only `claude` and
   `opencode` are known (see Revision).
3. **Existing trailers.** A `Co-Authored-By`, `Assisted-by`, or `Generated-by`
   trailer that already names an agent counts as detected, and prevents a second
   trailer.

Rules:

- The variable and executable names live in one table, `scripts/lib/agents.sh`,
  so that a change is one edit and one test.
- A value read from the environment is matched against the table and never
  printed, executed, or used as a path. Only the table's display name reaches
  the trailer.
- A message that already has an `Assisted-by:` trailer for the same agent is
  left alone. A user trailer is never removed or rewritten.
- The trailer value is the agent display name, for example `Claude Code`. No
  model is named.
- The step reuses the existing empty-message check and merge-message newline
  fix.

## Approaches considered

1. **One option function per configurable step. Chosen.** Typed, validated at
   evaluation time, and consistent with the existing environment-variable
   pattern.
2. **A single global options object for the whole package.** Fewer call sites,
   but one change to any setting changes every step, and a step cannot be
   omitted from the options.
3. **Hard-coded defaults only.** Simplest, but a protected branch list and a
   required file list are the first things a project changes. Rejected.

For detection, an alternative was to require an explicit user setting such as
`REPO_POLICY_PACK_AGENT` and to detect nothing. It is more predictable and
spoof-proof, but it records nothing when a user forgets to set it, which is the
case the step exists for. The chosen design may still honour an explicit setting
as the first signal.

## Assumptions

- hk 2.15.0 passes a pre-push step the remote name, the remote URL, and the ref
  lines, as `{{hook_args}}` and `{{hook_stdin}}`. This is recorded in
  `docs/reference/hk-behaviour.md` from an earlier probe.
- Environment variables set by an agent reach a git hook, and reach an hk step,
  because git and hk pass their environment to children. This is not yet proven
  for hk steps and is verified in plan Task 1.
- The exact `CLAUDECODE` behaviour is as Anthropic documents it. It may change
  between releases.
- Third-party agent detection lists are accurate for the tools they name, and
  each entry can become stale.
- The owner will confirm the trailer default `Assisted-by`, as stated in
  conversation.

## Constraints

- Scripts are POSIX `sh`, start with `set -eu`, and quote every expansion. The
  existing documentation states that two utilities in the package are not
  strictly POSIX, and new scripts must not add more without saying so.
- Every script is inlined as readable text, and evaluation fails on `{{` or
  `{%`.
- hk applies its own templating, so a script cannot contain a template marker.
- Package contents are immutable once published, so every change needs a new
  version.
- Prose is British English with the Oxford comma. Code and identifiers are
  American English. No emoji, no em dashes, no contractions.
- Tools and tasks are declared in `mise.toml`.

## Risks

| Risk                                                                                                          | Impact                                                                                          | Mitigation                                                                                                                           |
| ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Agent signals are spoofable and incomplete.                                                                   | A commit can be missing an `Assisted-by` trailer, or can carry one wrongly.                     | State in the README that detection is best effort and never proof. Never use it as an access control.                                |
| Environment variable names change between agent releases.                                                     | Detection silently stops.                                                                       | One table, one test per entry, a README note on the source of each entry.                                                            |
| Reading the environment and the process tree touches information about the user.                              | A privacy concern if logged.                                                                    | Print only the display name of a matched agent, never an environment value or a command line.                                        |
| The file check accepts a location that a given forge ignores.                                                 | A false pass.                                                                                   | Document it. Allow `forges` to narrow the check.                                                                                     |
| Forge conventions change.                                                                                     | A false fail or a false pass.                                                                   | Keep paths in one table, and record the date and source of each entry.                                                               |
| A new trailer step reintroduces the abandoned-commit or merge-fusion bug.                                     | A real commit is created from an abandoned message, or a trailer is fused into a merge subject. | Reuse the shared check and add the same specs: abandoned commit, amend, reword, merge with `-m`, and merge with the default message. |
| `block-protected-branch-push` and `block-fixup-push` read stdin ref lines that hk passes as a template value. | A hostile branch name could carry shell metacharacters.                                         | Pass the value through an environment variable, and quote every expansion. Test a branch name with spaces and metacharacters.        |
| `block-agent-commits` can be bypassed by unsetting the environment variable.                                  | A policy appears stronger than it is.                                                           | State the limit. Server-side policy remains necessary.                                                                               |

## Standards applied

- OWASP: injection prevention (configuration and environment values are data,
  never code), secure defaults and least privilege (no network, no writes
  outside the message file), and logging that avoids sensitive data.
- NIST SSDF: version control, review, and testing of the scripts.
- No other compliance claim is made. The README lists only controls that a test
  or a file shows.

## Testing

- ShellSpec under `sh`, `bash`, and `zsh` for every script, against throwaway
  repositories, with the existing helpers.
- Real pushes to a local bare repository for the two push guards, including a
  force push, a branch deletion, and a branch name with spaces.
- Trailer steps are tested for a new commit, `git commit --amend`, a rebase
  reword, a merge with `-m`, a merge with the default message, and an abandoned
  editor commit.
- Agent detection is tested for every table entry, for no agent, for a hostile
  environment value, for the process-tree fallback, and for an existing trailer.
- Pkl tests for option validation, including every rejected value.
- A real hk end-to-end spec for each new hook.
- `shellcheck` on every script and `pkl project package` as the build check.

No result is reported without the command output that produced it.

## Revision

Written when the documentation task (plan Task 8) compared this design with the
code. Each item states what changed and why. The text above is kept, with the
four lines that named a changed rule corrected (the steps mapping, the protected
branch defaults, and the first two items of agent detection), so that a reader
sees the design as it is built.

1. **Defaults live in `Hooks.pkl` only.** The design said each family module
   keeps a ready-made `steps` mapping. The code does not do that.
   `Trailers.steps` and `CommunityHealth.steps` are unchanged, and the defaults
   are in `Hooks.optionalCommitMsg` and `Hooks.optionalPrePush`. The reason is
   that a consumer of the first release must see no change, and the existing
   mappings feed `Hooks.commitMsg` and `Hooks.prePush`.
2. **`AGENT` and `AI_AGENT` are not read.** The design said the convention is
   read when its value names a known agent. The sources recorded in
   `docs/reference/hk-behaviour.md` disagree on which of the two comes first,
   whether `AGENT` counts at all, and which values opt out, and no vendor
   documents either one. Reading them would mean choosing a policy that the
   sources do not support. A user of a generic agent therefore gets no trailer
   until the owner chooses a policy. The owner has not yet confirmed this
   choice.
3. **The process tree walks the ancestors of the step shell, and knows two
   names.** The design said git ancestors. The code walks every ancestor of the
   step shell and compares the base name of the first word of its command line
   (`argv[0]`), which a process can set, so the signal can be spoofed in both
   directions. Only `claude` and `opencode` are carried, because only two vendor
   pages give an executable name. An agent started through an interpreter shows
   the interpreter as its executable and is not found. The owner has not yet
   confirmed the choice of two names.
4. **Protection means every update.** The design said a protected branch rejects
   an update, a deletion, or a force update, which can be read as three separate
   rules with a plain push allowed. The code blocks every creation and update of
   a protected branch, force or not, unless `allowForcePush` is true, and blocks
   a deletion unless `allowDelete` is true. The switches do not cross. A first
   push of `main` to an empty remote is blocked by default. The reason is that a
   protected branch exists to refuse a direct push, and allowing a plain
   fast-forward while blocking a force update would protect little. The owner
   has not yet confirmed this rule, or the option name `allowForcePush`, which
   lifts every update and not only a forced one.
5. **Merge messages are checked for a sign-off.** `check-signoff` treats a merge
   message like any other message. A workflow that exempts merges from sign-off
   must skip the step for merges. The owner has not yet confirmed this choice.
6. **The community file check reads the working tree.** This is stated above,
   and is repeated here because the choice was the implementer's. It matches the
   behaviour of the hook that the package replaces. The owner has not yet
   confirmed this choice.

## Left to the builder

- The exact table of paths for each forge, once Task 1 confirms the unconfirmed
  entries.
- The exact table of agent names and variables, once Task 1 records the source
  of each entry.
- The wording of the README, the migration notes, and the standards document.
- The version number of the next release, which the owner confirms before it is
  set.
