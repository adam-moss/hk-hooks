---
title: repo-policy-pack additional hooks implementation plan
subtitle: Task-by-task plan for six further repo-policy-pack steps
description: Implementation plan for community file checks, sign-off checks, push guards, and AI agent disclosure steps in repo-policy-pack, derived from the draft design.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/list-checks
---

# Repo-policy-pack additional hooks implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use
> checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add six shell-based hk steps to `repo-policy-pack`:
`check-community-files`, `check-signoff`, `block-protected-branch-push`,
`block-fixup-push`, `add-agent-trailer`, and `block-agent-commits`.

**Architecture:** Each step is a POSIX shell script under `src/scripts/`,
inlined by the existing `Script.load`. Configurable steps get a Pkl function
that validates a typed options object and passes it to the script through step
environment variables. Shared logic lives in `src/scripts/lib/`. `Hooks.pkl`
aggregates the new steps by git hook.

**Tech Stack:** Pkl, hk 2.15.0 (the existing pinned import), POSIX `sh`, `git`,
`shellcheck`, ShellSpec, mise.

**Spec:** `docs/explanation/design/2026-12-21-more-hooks-design.md`

## Global constraints

- Step ids: `check-community-files`, `check-signoff`,
  `block-protected-branch-push`, `block-fixup-push`, `add-agent-trailer`,
  `block-agent-commits`. The default trailer key is `Assisted-by`.
- Git hooks: `pre-push` for the first, third, and fourth steps, `commit-msg` for
  the others.
- Scripts are POSIX `sh`, start with `set -eu`, quote every expansion, and never
  pass an environment or configuration value to a shell as code.
- Settings travel in step environment variables named `REPO_POLICY_PACK_*`. Pkl
  validates every value before hk sees it: names and branch patterns match
  `^[A-Za-z0-9._/*-]+$`, and `forges` contains only `github`, `gitlab`, and
  `forgejo`.
- The file checks accept a file from any location of any selected forge. The
  default selection is all three. An empty file does not satisfy a requirement.
- An agent value from the environment is matched against a fixed table and never
  printed, executed, or used as a path. Only the table display name reaches a
  trailer.
- Trailer steps reuse the existing empty-message check and the merge-message
  newline fix, and never remove or rewrite a user trailer.
- Do not add a step that duplicates an hk builtin.
- Scripts are inlined as readable text. Evaluation fails on `{{` or `{%`.
- Prose is British English with the Oxford comma, in Markdown with front matter
  `title`, `subtitle`, `description`, `owner`, `diataxis_type`. Code is American
  English. No emoji, no em dashes, no contractions, no unicode punctuation.
- Tools and tasks live in `mise.toml`. Committing needs the owner's approval
  before each task, as for the first plan. Pushing and publishing need separate
  approval.
- Shell tests use ShellSpec and run under `sh`, `bash`, and `zsh` for every
  spec.
- Every commit-msg step is tested for a new commit, `git commit --amend`, a
  rebase reword, a merge with `-m`, a merge with the default message, and an
  abandoned editor commit.
- No result is reported without the command output that produced it.

## Review focus

1. A trailer step must not create a commit from an abandoned message, and must
   not fuse into a merge subject. Reuse the shared check, and test both.
2. A branch name with spaces, quotes, or shell metacharacters pushed through
   `block-protected-branch-push` and `block-fixup-push` must neither break the
   script nor run as code.
3. A branch deletion (all-zero object name) and a push of a new branch (all-zero
   remote object name) must be handled by both push guards without an error.
4. An agent environment variable with a hostile value (command substitution, a
   newline, a very long string) must never reach output, a trailer, or a shell.
5. A repository with no required file in the root but a valid file in `.gitlab`,
   `.forgejo`, or `.gitea` must pass. A file that exists but is empty must fail.
6. A pre-push of several refs, one of them protected, must block, and the
   message must name the protected ref only.

---

### Task 1: verify forge locations, agent signals, and hk behaviour

**Files:**

- Modify: `docs/reference/hk-behaviour.md`

**Interfaces:**

- Produces: written, evidenced answers recorded in
  `docs/reference/hk-behaviour.md`, which Tasks 3 to 7 rely on: (a) the
  confirmed file locations for GitLab and Forgejo community files, CODEOWNERS,
  and FUNDING, each with a source and date; (b) whether an environment variable
  set before `git commit` is visible inside an hk 2.15.0 commit-msg step; (c)
  the table of agent names, variables, and executable names, each marked
  `vendor documented` or `community listed`; (d) whether `{{hook_stdin}}` is
  intact for multi-line stdin in a pre-push step, and how an hk step receives it
  safely in an environment variable.
- [ ] **Step 1: Confirm the "not confirmed" rows of the design table** from
      forge documentation for GitLab and Forgejo. Record the source URL, the
      date, and the exact file names. Where documentation does not state a
      location, record "not documented" and keep the entry out of the script
      table.
- [ ] **Step 2: Run a probe** (as in the earlier hk behaviour record) that sets
      `CLAUDECODE=1` and one other variable before `git commit`, and prints them
      from a commit-msg step. Paste the output.
- [ ] **Step 3: Run a probe** that pushes two refs, one with a space in the
      name, and prints `{{hook_stdin}}` through an environment variable in a
      pre-push step. Paste the output.
- [ ] **Step 4: Record the agent table** with the vendor-documented source for
      Claude Code and the third-party source for every other entry.
- [ ] **Step 5: Gate.** If (b) or (d) fails, stop and report the failure to the
      owner with the evidence. Do not build Tasks 5 or 6 on an unproven
      assumption.
- [ ] **Step 6: Commit, when approved.**

### Task 2: options plumbing

**Files:**

- Create: `src/Options.pkl`, `tests/pkl/Options.test.pkl`
- Modify: `src/Script.pkl` only if a helper is needed

**Interfaces:**

- Produces: in `Options.pkl`, `typealias Forge = "github"|"gitlab"|"forgejo"`;
  `class CommunityFilesOptions { required: List<Name>; forges: List<Forge>;
  inherited: List<Name> }`;
  `class ProtectedBranchOptions { protected: List<Pattern>;
  allowForcePush: Boolean; allowDelete: Boolean }`;
  `class SignoffOptions { matchAuthor: Boolean }`;
  `class AgentTrailerOptions { key: Name }`; `typealias Name` and
  `typealias Pattern` are strings that match the validation rule.
  `function joinList(values: List<String>): String` returns a single
  space-separated string, and rejects a value that contains whitespace.
- Consumes: `Script.load`.
- [ ] **Step 1: Write `Options.test.pkl`** with these cases: a valid object
      passes; a name with a space, a newline, a backtick, a dollar sign, and a
      semicolon each fail; an empty `required` fails; a `forges` entry
      `"bitbucket"` fails; `joinList` of `List("a","b")` equals `"a b"`.
- [ ] **Step 2: Run `mise run test:pkl`.** Expected: FAIL, as the module does
      not exist.
- [ ] **Step 3: Implement `Options.pkl`** with
      `typealias Name = String(matches(Regex("[A-Za-z0-9._/*-]+")))` and the
      classes above.
- [ ] **Step 4: Run `mise run test:pkl`.** Expected: PASS.
- [ ] **Step 5: Commit, when approved.**

### Task 3: check-community-files

**Files:**

- Create: `src/scripts/lib/forge-paths.sh`,
  `src/scripts/check-community-files.sh`, `spec/community_files_spec.sh`,
  `tests/pkl/CommunityFiles.test.pkl`
- Modify: `src/CommunityHealth.pkl`

**Interfaces:**

- Consumes: `Options.CommunityFilesOptions`, the confirmed table from Task 1.
- Produces:
  `CommunityHealth.checkCommunityFiles(options:
  Options.CommunityFilesOptions): hk.Step`,
  a pre-push step with `REPO_POLICY_PACK_REQUIRED`, `REPO_POLICY_PACK_FORGES`,
  and `REPO_POLICY_PACK_INHERITED` in `env`. The shell function
  `forge_dirs <forge>` prints the directories for a forge, one per line.
- [ ] **Step 1: Write `community_files_spec.sh`**, run under each shell, with
      these examples: all required files in the root pass; `CODE_OF_CONDUCT.md`
      in `.github`, in `docs`, and in `.forgejo` each pass (as the table
      allows); a missing `SECURITY` fails and names it; an empty file fails; a
      name in `inherited` is skipped; `forges` set to `gitlab` rejects a file
      found only in a GitHub-only location; a file name with a space in a
      directory name is handled; an extension variant (`.md`, `.rst`, `.txt`,
      none) passes.
- [ ] **Step 2: Run the spec.** Expected: FAIL.
- [ ] **Step 3: Implement `forge-paths.sh` and `check-community-files.sh`.**
      Iterate the space-separated lists with `set -f` and a fixed `IFS`. Print
      every missing name in one message and exit 1. Never evaluate a list value.
- [ ] **Step 4: Write `CommunityFiles.test.pkl`** asserting that the step
      carries the three environment variables, that a bad option fails
      evaluation, and that the script text holds no template marker.
- [ ] **Step 5: Run `mise run check`, `mise run test:pkl`, and
      `mise run test:shell`.** Expected: PASS.
- [ ] **Step 6: Commit, when approved.**

### Task 4: check-signoff

**Files:**

- Create: `src/scripts/check-signoff.sh`, `spec/signoff_spec.sh`,
  `tests/pkl/Signoff.test.pkl`
- Modify: `src/Trailers.pkl` or `src/CommunityHealth.pkl` (choose the module
  that already reads the shared process-tree library, and say which in the
  report)

**Interfaces:**

- Consumes: `Options.SignoffOptions`; `git_message_is_empty` from
  `lib/process-tree.sh`.
- Produces: `checkSignoff(options: Options.SignoffOptions): hk.Step`, a
  commit-msg step with `REPO_POLICY_PACK_MESSAGE_FILE` and
  `REPO_POLICY_PACK_MATCH_AUTHOR`.
- [ ] **Step 1: Write `signoff_spec.sh`** covering: a message with a sign-off
      passes; one without fails; an abandoned message (comments only) exits 0,
      as git then aborts; a message whose only content is the sign-off is
      treated as git treats it; `matchAuthor` passes only when the sign-off name
      and email equal `user.name` and `user.email`; a sign-off in the body but
      not in the trailer block does not count; a merge message and an amend are
      handled. Add one real-git example each for `git commit -m`,
      `git commit --amend`, and a rebase reword.
- [ ] **Step 2: Run the spec.** Expected: FAIL.
- [ ] **Step 3: Implement `check-signoff.sh`.** Read the trailers with
      `git interpret-trailers --parse`. Do not modify the message file.
- [ ] **Step 4: Run `mise run check`, `mise run test:pkl`, and
      `mise run test:shell`.** Expected: PASS.
- [ ] **Step 5: Commit, when approved.**

### Task 5: block-protected-branch-push and block-fixup-push

**Files:**

- Create: `src/scripts/block-protected-branch-push.sh`,
  `src/scripts/block-fixup-push.sh`, `spec/push_guards_spec.sh`,
  `tests/pkl/PushGuards.test.pkl`
- Modify: `src/CommunityHealth.pkl`

**Interfaces:**

- Consumes: `Options.ProtectedBranchOptions`; the stdin ref lines as proven in
  Task 1 (`<local ref> <local object> <remote ref> <remote object>`).
- Produces: `blockProtectedBranchPush(options): hk.Step` and
  `blockFixupPush: hk.Step`, both pre-push steps. The ref lines reach the script
  in `REPO_POLICY_PACK_REFS`, and the protected list in
  `REPO_POLICY_PACK_PROTECTED`.
- [ ] **Step 1: Write `push_guards_spec.sh`** with real pushes to a local bare
      repository: a normal push to `main` is blocked; a push to `feature`
      passes; a force push to `main` is blocked; a deletion of `main` is
      blocked; `allowDelete` permits it; a push of several refs with one
      protected is blocked and names that ref only; a branch name containing a
      space and a `$(touch x)` string neither breaks nor runs code (assert that
      file `x` does not exist); a glob pattern such as `release/*` matches
      `release/1.0`; for the fixup guard, a `fixup!`, `squash!`, `amend!`, and
      `WIP` subject each block, a normal subject passes, a new-branch push
      inspects only commits not on the remote, and a deletion is ignored.
- [ ] **Step 2: Run the spec.** Expected: FAIL.
- [ ] **Step 3: Implement both scripts.** Read ref lines with
      `while IFS=' ' read`, match patterns with `case`, and decide force from
      `git merge-base --is-ancestor`. Quote every expansion.
- [ ] **Step 4: Run `mise run check`, `mise run test:pkl`, and
      `mise run test:shell`.** Expected: PASS.
- [ ] **Step 5: Commit, when approved.**

### Task 6: agent detection, add-agent-trailer, and block-agent-commits

**Files:**

- Create: `src/scripts/lib/agents.sh`, `src/scripts/add-agent-trailer.sh`,
  `src/scripts/block-agent-commits.sh`, `spec/agent_spec.sh`,
  `tests/pkl/Agent.test.pkl`
- Modify: `src/Trailers.pkl`

**Interfaces:**

- Consumes: `Options.AgentTrailerOptions`; the agent table from Task 1;
  `git_message_is_empty` and the merge-newline fix used by the existing trailer
  scripts.
- Produces: `agent_detect`, a shell function that prints a display name and
  returns 0, or returns 1 when no agent is found.
  `Trailers.addAgentTrailer(options): hk.Step` (commit-msg, `exclusive = true`)
  and `Trailers.blockAgentCommits: hk.Step`.
- [ ] **Step 1: Write `agent_spec.sh`** covering: each table entry detected from
      its variable; `CLAUDECODE=1` yields `Claude Code`; no agent adds no
      trailer and exits 0; a hostile value such as `$(touch x)`, a newline, and
      a 10000 character string never reaches the output (assert that file `x`
      does not exist and the output holds only the display name); the
      process-tree fallback finds a fake `claude` ancestor; an existing
      `Assisted-by:` for the same agent is not duplicated, including on
      `--amend`; an existing `Co-Authored-By: Claude` suppresses a second
      trailer; a user trailer is never removed; a custom key is honoured; an
      abandoned message creates no commit; a merge with `-m` and with the
      default message keeps its subject and gets a separate trailer block; and
      `block-agent-commits` blocks when an agent is detected and passes when
      none is. Run each commit-msg example for commit, amend, and a rebase
      reword.
- [ ] **Step 2: Run the spec.** Expected: FAIL.
- [ ] **Step 3: Implement `agents.sh`** as a table-driven `case` on fixed
      variable names, with the display name hard-coded in the table. Do not
      interpolate an environment value into any command or output.
- [ ] **Step 4: Implement both scripts.** `add-agent-trailer.sh` uses
      `git interpret-trailers --if-exists doNothing` semantics for the same
      value. Reuse the empty-message check before editing.
- [ ] **Step 5: Run `mise run check`, `mise run test:pkl`, and
      `mise run test:shell`.** Expected: PASS.
- [ ] **Step 6: Commit, when approved.**

### Task 7: aggregate and end-to-end tests

**Files:**

- Modify: `src/Hooks.pkl`, `spec/e2e_spec.sh`, `tests/pkl/Hooks.test.pkl`

**Interfaces:**

- Consumes: every step from Tasks 3 to 6.
- Produces: `Hooks.commitMsg` gains `check-signoff`, `add-agent-trailer`, and
  `block-agent-commits` only when the consumer selects them. Because these steps
  need options or are optional, `Hooks.pkl` exposes the ready-made defaults
  under new names (`Hooks.optionalCommitMsg`, `Hooks.optionalPrePush`) and
  leaves the existing mappings unchanged, so a consumer of the first release
  sees no behaviour change.
- [ ] **Step 1: Write the end-to-end examples** with real hk 2.15.0: a commit
      with `CLAUDECODE=1` gets one `Assisted-by: Claude Code` trailer; the same
      commit with no agent gets none; a push to a protected branch is blocked
      and a push to a feature branch passes; `check-community-files` fails in a
      repository with a missing file and passes with a GitLab layout and with a
      Forgejo layout; each passes the trailer matrix (commit, amend, rebase
      reword, merge `-m`, merge default, abandoned commit).
- [ ] **Step 2: Run `mise run test:shell`.** Expected: FAIL.
- [ ] **Step 3: Update `Hooks.pkl` and `Hooks.test.pkl`** to add the optional
      mappings and assert that the existing mappings are unchanged.
- [ ] **Step 4: Run `mise run check`, `mise run test:pkl`,
      `mise run test:shell`, and `mise run package`.** Expected: PASS, with the
      ZIP listing pasted and the new scripts present.
- [ ] **Step 5: Commit, when approved.**

### Task 8: documentation and release metadata

**Files:**

- Modify: `README.md`, `docs/how-to/migration.md`,
  `docs/reference/standards.md`, `docs/reference/hk-behaviour.md`, `PklProject`
  (version only after the owner confirms)
- Create: `docs/explanation/decisions/0002-options-through-environment.md`,
  `docs/explanation/decisions/0003-agent-detection-is-advisory.md`

**Interfaces:**

- Consumes: the results of Tasks 1 to 7.
- [ ] **Step 1: Update `README.md`** with the six steps, a usage example for
      each option function that is run once to prove it works, the forge table
      with its sources and dates, the agent table with the vendor or community
      label for each entry, and the warnings that agent detection is advisory
      and that a file check can pass a file one forge ignores.
- [ ] **Step 2: Update `docs/reference/standards.md`** with only the OWASP and
      NIST SSDF controls that a test or file shows for the new steps, each tied
      to one.
- [ ] **Step 3: Write the two decision records** (options through environment
      variables; detection is advisory) with context, decision, consequences,
      and alternatives.
- [ ] **Step 4: Update `docs/how-to/migration.md`** to say that existing
      consumers need no change, and that the new steps are opt-in.
- [ ] **Step 5: Ask the owner for the next version number**, and set it only
      after the answer. Do not publish. Do not push without approval.
- [ ] **Step 6: Run `mise run check`, both test suites, and
      `mise run package`.** Expected: PASS, with output pasted. Grep every
      changed document for non-ASCII characters and contractions.
- [ ] **Step 7: Commit, when approved.**
