---
title: repo-policy-pack implementation plan
subtitle: Task-by-task plan for the repo-policy-pack Pkl package
description: Implementation plan for repo-policy-pack, a Pkl package of shell-based git hooks for hk, derived from the approved design.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/list-checks
---

# Repo-policy-pack implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use
> checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a Pkl package, `repo-policy-pack`, that provides six shell-based
git hooks as hk steps, with every script stored inside the package.

**Architecture:** Each hook is a POSIX shell script under `src/scripts/`. A
small Pkl module reads a script with `read()`, rejects hk template markers, and
returns the text. Three family modules turn scripts into hk `Step` values, and
`Hooks.pkl` groups them by git hook for consumers.

**Tech Stack:** Pkl, hk (pinned `package://` import), POSIX `sh`, `git`,
`shellcheck`, ShellSpec for shell tests, mise for tools and tasks.

**Spec:** `docs/explanation/design/2026-12-02-repo-policy-pack-design.md`

## Global constraints

- Package name `repo-policy-pack`, in `/home/claude/hk-hooks`; licence
  Apache-2.0 with the 2022 Adam Moss ISC notice preserved in `NOTICE`.
- Step ids: `add-config-trailer`, `add-skipped-trailer`, `add-ssh-signing-key`,
  `remove-ssh-signing-key`, `block-no-verify`, `block-skip-ci-push`.
- Trailers: `Hooks-Config` (hex SHA-256 digest of `hk.pkl` only) and
  `Hooks-Skipped` (one per skipped step).
- Git hooks: commit-msg, post-commit, prepare-commit-msg, pre-push.
- Scripts are POSIX `sh`, start with `set -eu`, quote every expansion, and never
  pass untrusted values to a shell as code.
- No macOS `sed -i` branches. Trailer edits use `git interpret-trailers`.
- Scripts are inlined as readable text. Evaluation must fail if a script
  contains `{{` or `{%`.
- hk `Config.pkl` is imported through one pinned `package://` URL. The pin is
  hk's latest stable release, chosen in Task 2 and recorded in `README.md`.
- Prose is British English with the Oxford comma, in Markdown with front matter
  `title`, `subtitle`, `description`, `owner`, `diataxis_type`. Code is American
  English. No emoji, no em dashes, no contractions.
- Tools and tasks live in `mise.toml`. Installing tools, creating a git
  repository, committing, and publishing each need the owner's explicit approval
  before the step runs.
- Shell tests use ShellSpec and run under `sh`, `bash`, and `zsh` for every
  spec. Each script under test is executed by the shell that runs the spec, not
  by its shebang.
- Every hook that edits or inspects a commit is tested for three git scenarios:
  a new commit, `git commit --amend`, and a rebase.
- No result is reported without the command output that produced it.

## Review focus

1. A commit message that merely contains the text `--no-verify` (for example
   `git commit -m "explain --no-verify"`) must not be blocked. The upstream
   substring match would block it. This is a deliberate improvement outside the
   spec and needs the owner's confirmation in the Task 6 review.
2. `user.signingKey` unset, a GPG key, or an SSH key whose file is missing or
   matches several files in `~/.ssh` must exit cleanly with a clear message,
   never call `ssh-add` with an empty argument.
3. An empty or unset list of skipped steps must add no trailer and exit zero.
4. A new commit, `git commit --amend`, and a rebase (a `reword` and an `edit`
   followed by `git commit --amend`, and a plain `pick`) must each leave exactly
   one `Hooks-Config` trailer and no duplicated `Hooks-Skipped` trailers, and
   the blocking hooks must not falsely block a rebase.
5. A repository path or commit message file path containing spaces must work for
   every script.

---

### Task 1: scaffold, toolchain, and licence

**Files:**

- Create: `PklProject`, `mise.toml`, `LICENSE`, `NOTICE`, `.gitignore`,
  `.editorconfig`, `.shellspec`, `spec/spec_helper.sh`,
  `spec/support/new_repo.sh`, `README.md` (stub with front matter)

**Interfaces:**

- Produces: mise tasks `check` (pkl eval of all modules plus `shellcheck`),
  `test:pkl`, `test:shell` (runs ShellSpec three times, once each with
  `--shell sh`, `--shell bash`, and `--shell zsh`, and fails if any run fails),
  and `package`. `spec/support/new_repo.sh` defines `new_repo` (creates a
  throwaway git repository with a fixed identity in a temp directory and prints
  its path) and `run_hook <script> <args...>` (executes the script with the
  shell that runs the spec).
- [ ] **Step 1: Ask the owner to approve installing tools and creating a git
      repository.** Install `pkl`, `hk`, `shellcheck`, and ShellSpec through
      `mise.toml`, confirm `bash` and `zsh` are present on the machine, then
      `git init` in `/home/claude/hk-hooks`. Do nothing further until approved.
      Record the ShellSpec variable that names the running shell, as `run_hook`
      depends on it.
- [ ] **Step 2: Write `spec/support/support_spec.sh`** asserting that `new_repo`
      returns a directory where `git rev-parse --git-dir` succeeds and has a
      committer identity, and that `run_hook` runs a one-line script that prints
      `$0` and the shell version under each of the three shells.
- [ ] **Step 3: Run `mise run test:shell`.** Expected: FAIL, as `new_repo` and
      `run_hook` do not exist yet.
- [ ] **Step 4: Implement `new_repo`, `run_hook`, `.shellspec` options,
      `mise.toml` tasks, `PklProject` (package block with name
      `repo-policy-pack`, placeholder `baseUri`), `LICENSE` (Apache-2.0), and
      `NOTICE` carrying "Copyright (c) 2022, Adam Moss" and the statement that
      code derives from the three ISC-licensed upstream repositories.**
- [ ] **Step 5: Run `mise run test:shell`.** Expected: PASS.
- [ ] **Step 6: Commit, when the owner has approved committing.**

### Task 2: verify hk behaviour and pin the version

**Files:**

- Create: `docs/reference/hk-behaviour.md` (front matter required)
- Modify: `mise.toml` (hk version), `README.md` (pinned version)

**Interfaces:**

- Produces: the pinned URL string `HK_PKL_URL` recorded in
  `docs/reference/hk-behaviour.md`, and written answers to the four open
  questions below. Tasks 4 to 7 rely on these answers.
- [ ] **Step 1: Determine hk's latest stable release** from its release page and
      record the version and the exact `package://` URL.
- [ ] **Step 2: In a throwaway repository, with a minimal `hk.pkl` amending that
  pinned URL, prove each of these with real `hk run` output, and record the
  command and output:**
  - the template variable name that carries the commit message file for a
    commit-msg step
  - whether `post-commit` can be declared under `hooks` and is installed by
    `hk install`
  - the mechanism, environment variable or template variable, that tells a step
    which steps were skipped
  - whether a pre-push step can see the push options, or only the process tree
  - which of prepare-commit-msg, commit-msg, and post-commit fire, and with
    which arguments, for a new commit, for `git commit --amend`, and for a
    rebase (`pick`, `reword`, and `edit` followed by `git commit --amend`), plus
    the process that owns each hook in each case
- [ ] **Step 3: Stop and report to the owner if any answer contradicts the
      design.** Do not continue to Task 4 until the owner has seen it.
- [ ] **Step 4: Commit, when approved.**

### Task 3: script loader with the template guard

**Files:**

- Create: `src/Script.pkl`, `tests/pkl/Script.test.pkl`,
  `tests/pkl/fixtures/ok.sh`, `tests/pkl/fixtures/braces.sh`,
  `tests/pkl/fixtures/percent.sh`

**Interfaces:**

- Produces: `function load(relativePath: String): String` in module `Script`,
  returning the file text read relative to `src/`, and throwing an error naming
  the file and the offending marker when the text contains `{{` or `{%`.
- [ ] **Step 1: Write `Script.test.pkl`** with facts: `load` of `ok.sh` equals
      the file text; `load` of `braces.sh` and of `percent.sh` each throw with a
      message containing the file name and the marker.
- [ ] **Step 2: Run `mise run test:pkl`.** Expected: FAIL, `Script` module not
      found.
- [ ] **Step 3: Implement `load`** using `read()` and `contains`.
- [ ] **Step 4: Run `mise run test:pkl`.** Expected: PASS.
- [ ] **Step 5: Commit, when approved.**

### Task 4: trailer hooks

**Files:**

- Create: `src/scripts/add-config-trailer.sh`,
  `src/scripts/add-skipped-trailer.sh`, `src/Trailers.pkl`,
  `spec/trailers_spec.sh`, `tests/pkl/Trailers.test.pkl`

**Interfaces:**

- Consumes: `Script.load`; the answers recorded in
  `docs/reference/hk-behaviour.md`.
- Produces: `steps: Mapping<String, Step>` in module `Trailers` with keys
  `add-config-trailer` and `add-skipped-trailer`. Both scripts take the commit
  message file path as their first argument. The skipped list is read from the
  source recorded in Task 2.
- [ ] **Step 1: Write `trailers_spec.sh`** using `new_repo`: an `hk.pkl` with
      known content gives `Hooks-Config: <expected hex digest>` and exactly one
      such line after two runs; an empty skip list adds no trailer and exits 0;
      a list `b,a,b` adds exactly `Hooks-Skipped: a` and `Hooks-Skipped: b` once
      each, after two runs; a message file path containing a space works. Repeat
      the trailer assertions through three scenarios, each in every shell: a new
      commit; `git commit --amend` (exactly one `Hooks-Config`, no duplicate
      `Hooks-Skipped`); and a rebase, where a `reword` runs the hooks and ends
      with one of each trailer, a plain `pick` leaves existing trailers
      unchanged, and an `edit` followed by `git commit --amend` behaves like an
      amend. Expected firing behaviour comes from Task 2, not from assumption.
- [ ] **Step 2: Run `mise run test:shell`.** Expected: FAIL, scripts missing.
- [ ] **Step 3: Implement both scripts** with `set -eu` and
      `git interpret-trailers`. Hash only `hk.pkl` at the repository root, using
      `shasum -a 256` or `sha256sum`, whichever is present, and keep only the
      hex digest.
- [ ] **Step 4: Write `Trailers.test.pkl`** asserting both steps exist, that
      each `check` equals the script text, and that no step contains `{{` other
      than hk's own message file variable.
- [ ] **Step 5: Implement `Trailers.pkl`.**
- [ ] **Step 6: Run `mise run check`, `mise run test:pkl`, and
      `mise run test:shell`.** Expected: all PASS, with `shellcheck` clean.
- [ ] **Step 7: Commit, when approved.**

### Task 5: SSH signing key hooks

**Files:**

- Create: `src/scripts/add-ssh-signing-key.sh`,
  `src/scripts/remove-ssh-signing-key.sh`, `src/SshSigningKey.pkl`,
  `spec/ssh_spec.sh`, `tests/pkl/SshSigningKey.test.pkl`

**Interfaces:**

- Consumes: `Script.load`.
- Produces: `steps: Mapping<String, Step>` with keys `add-ssh-signing-key` and
  `remove-ssh-signing-key`. The add script keeps the `--apple-use-keychain`
  option on Darwin only.
- [ ] **Step 1: Write `ssh_spec.sh`** with a fake `ssh-add` placed first on
      `PATH` that records its arguments, and a temporary `HOME` containing a
      fake key pair. Assert: signing key unset, a GPG key id, and an unmatched
      SSH key each exit 0 with no `ssh-add` add or delete call; a matching key
      calls `ssh-add -q <private file>` once; the remove script calls
      `ssh-add -d <private file>` only when the key is loaded; two files
      matching the key produce a clear message and no call; a `HOME` containing
      a space works.
- [ ] **Step 2: Run `mise run test:shell`.** Expected: FAIL.
- [ ] **Step 3: Implement both scripts**, keeping the upstream key-type
      allow-list, and quoting the previously unquoted `extra_options` and
      key-match expansions.
- [ ] **Step 4: Write and satisfy `SshSigningKey.test.pkl`**, then implement
      `SshSigningKey.pkl`. The remove step is attached to post-commit per the
      answer recorded in Task 2.
- [ ] **Step 5: Run the three mise checks.** Expected: all PASS.
- [ ] **Step 6: Commit, when approved.**

### Task 6: community health hooks

**Files:**

- Create: `src/scripts/block-no-verify.sh`, `src/scripts/block-skip-ci-push.sh`,
  `src/scripts/lib/process-tree.sh`, `src/CommunityHealth.pkl`,
  `spec/community_health_spec.sh`, `tests/pkl/CommunityHealth.test.pkl`

**Interfaces:**

- Consumes: `Script.load`. Because each step command is a single inlined script,
  `process-tree.sh` is read separately and concatenated ahead of each blocking
  script by `CommunityHealth.pkl`.
- Produces: `steps` with keys `block-no-verify` and `block-skip-ci-push`.
  `process-tree.sh` defines the shell function `git_command_line` printing the
  argument vector of the owning `git` process, one argument per line.
- [ ] **Step 1: Write `community_health_spec.sh`** by faking the owning process
      with a wrapper that execs `git` with chosen arguments. Assert:
      `commit --no-verify` is blocked with exit 1 and the upstream guidance
      text; `commit -n` is treated as `--no-verify` and blocked;
      `commit -m "explain --no-verify"` is allowed; `push --push-option=skip.ci`
      and `push -o ci.skip` are blocked; a remote named `skip.ci-mirror` is
      allowed; a plain commit and a plain push are allowed. Add the three git
      scenarios: a new commit, `git commit --amend`, and a rebase. `--no-verify`
      is blocked on an amend, and a `reword` or `pick` rebase without the flag
      is never blocked.
- [ ] **Step 2: Run `mise run test:shell`.** Expected: FAIL.
- [ ] **Step 3: Implement `git_command_line` and both scripts.** Match whole
      arguments, not substrings. Set `DEBUG_PRE_COMMIT_COMMUNITY_HEALTH`
      handling aside: replace it with `HOOKS_DEBUG`, which enables `set -x`.
- [ ] **Step 4: Write and satisfy `CommunityHealth.test.pkl`**, then implement
      `CommunityHealth.pkl`.
- [ ] **Step 5: Run the three mise checks.** Expected: all PASS.
- [ ] **Step 6: Report to the owner that whole-argument matching changes
      upstream behaviour** (Review Focus item 1) and wait for confirmation.
- [ ] **Step 7: Commit, when approved.**

### Task 7: aggregate module and end-to-end test

**Files:**

- Create: `src/Hooks.pkl`, `spec/e2e_spec.sh`

**Interfaces:**

- Consumes: `steps` from `Trailers`, `SshSigningKey`, and `CommunityHealth`.
- Produces: in module `Hooks`, four `Mapping<String, Step>` values: `commitMsg`
  (add-config-trailer, add-skipped-trailer, add-ssh-signing-key), `postCommit`
  (remove-ssh-signing-key), `prepareCommitMsg` (block-no-verify), and `prePush`
  (block-skip-ci-push).
- [ ] **Step 1: Write `e2e_spec.sh`**: build the package with
      `pkl project package`, create a throwaway repository whose `hk.pkl` amends
      hk Config at the pinned URL and imports the packaged `Hooks` module from
      the local build, run `hk install`, then assert: a normal commit carries
      one `Hooks-Config` trailer; `git commit --amend` leaves exactly one; an
      interactive rebase that rewords a commit leaves exactly one on the
      reworded commit and does not change the others; `git commit --no-verify`
      is rejected; a push with `skip.ci` is rejected.
- [ ] **Step 2: Run it.** Expected: FAIL, `Hooks.pkl` missing.
- [ ] **Step 3: Implement `Hooks.pkl`.**
- [ ] **Step 4: Run `mise run package` and the e2e test.** Expected: package
      builds and the e2e test PASSES.
- [ ] **Step 5: Commit, when approved.**

### Task 8: documentation and release metadata

**Files:**

- Modify: `README.md`, `PklProject`
- Create: `docs/reference/standards.md`, `docs/how-to/migration.md`,
  `docs/explanation/decisions/0001-inline-scripts.md` (all with front matter)

**Interfaces:**

- Consumes: the pinned URL from Task 2 and the results of Tasks 4 to 7.
- [ ] **Step 1: Write `README.md`**: usage example, the six hooks, the pinned hk
      version, assumptions, risks, and constraints copied from the design, and
      the warning that `Hooks-Config` does not prove any hook ran.
- [ ] **Step 2: Write `docs/how-to/migration.md`**, mapping every old hook id
      and trailer name to the new one and noting that old commits keep the old
      trailers.
- [ ] **Step 3: Write `docs/reference/standards.md`** listing each OWASP and
      NIST SSDF control the package meets, each tied to a test or a file, and
      claiming nothing else.
- [ ] **Step 4: Ask the owner for `baseUri`, `packageZipUrl`, and the publish
      location**, then set them in `PklProject`. Do not publish without explicit
      approval.
- [ ] **Step 5: Run `mise run check`, both test suites, the e2e test, and
      `pkl project package`.** Expected: all PASS, with the output pasted into
      the report.
- [ ] **Step 6: Commit, when approved.**
