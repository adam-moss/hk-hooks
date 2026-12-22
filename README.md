---
title: repo-policy-pack
subtitle: Shell-based git hooks for hk
description: A Pkl package of fourteen shell-based git hooks for the hk git hook manager, eight of them optional, with every script shipped inside the package.
owner: Adam Moss
diataxis_type: reference
icon: lucide/package
---

# repo-policy-pack

repo-policy-pack is a Pkl package that provides fourteen git hooks as steps for
[hk](https://hk.jdx.dev): six that the first release shipped, and eight optional
ones. Each step runs a shell script written for `sh`, and every script is stored
inside the package, so a consuming repository needs no script files of its own.

The package replaces three earlier pre-commit hook repositories:
`pre-commit-trailer`, `pre-commit-ssh-git-signing-key`, and
`pre-commit-community-health`. See
[docs/how-to/migration.md](docs/how-to/migration.md) for the mapping from the
old hook identifiers and trailer names. A consumer of the first release needs no
change: the eight optional steps are opt-in, and the four mappings of the first
release are unchanged.

> **Warning:** The presence of a `Hooks-Config:` trailer does not prove that any
> hook ran. A commit can carry the trailer when it was made with `--no-verify`,
> when the hooks were removed, or when someone typed the trailer by hand. Do not
> rely on the trailer in a threat model without a server-side check.
>
> **Warning:** Agent detection is advisory. An `Assisted-by:` trailer, or a
> commit that `block-agent-commits` lets through, does not prove that an AI
> coding agent did or did not write the change. Every signal can be unset,
> spoofed, or missed, and a user can skip the step (see Agent detection below).
> Do not use detection as an access control.
>
> **Warning:** `check-community-files` accepts a file in any location that any
> selected forge honours, so it can pass a file that the forge you use ignores.
> It also reads the working tree, so a file that exists on disk but is not
> committed passes (see Community file check below).

## Pinned hk version

The package is built and tested against hk 2.18.0. Its `Config.pkl` is imported
through this pinned URL:

```text
package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl
```

hk does not resolve `@name` dependency imports, so the full URL is written in
each module. Every change of the pinned hk version needs a new package release.
The behaviour of hk that the hooks depend on is recorded for 2.15.0, and the
re-run on 2.18.0 is recorded, with the command output that proves it, in
[docs/reference/hk-behaviour.md](docs/reference/hk-behaviour.md).

## Hooks of the first release

| Step id                  | Git hook           | Behaviour                                                                                                                 |
| ------------------------ | ------------------ | ------------------------------------------------------------------------------------------------------------------------- |
| `add-config-trailer`     | commit-msg         | Adds a `Hooks-Config:` trailer holding the SHA-256 digest of `hk.pkl`.                                                    |
| `add-skipped-trailer`    | commit-msg         | Adds one `Hooks-Skipped:` trailer for each skipped hook.                                                                  |
| `add-ssh-signing-key`    | commit-msg         | Adds `user.signingKey` to `ssh-agent` when it is an SSH key and is not loaded.                                            |
| `remove-ssh-signing-key` | post-commit        | Removes that key from `ssh-agent` after the commit.                                                                       |
| `block-no-verify`        | prepare-commit-msg | Rejects a commit made with `--no-verify` or `-n`, and a merge made by `git merge --no-verify` or `git pull --no-verify`.  |
| `block-skip-ci-push`     | pre-push           | Rejects a push that carries a `skip.ci` or `ci.skip` push option, given on the command line or through `push.pushOption`. |

The `Hooks` module groups the steps by git hook: `Hooks.commitMsg`,
`Hooks.postCommit`, `Hooks.prepareCommitMsg`, and `Hooks.prePush`. Assign each
mapping to the `steps` of the matching hook.

## Optional hooks

Six further steps are opt-in. They are not in the four mappings above, so an
existing `hk.pkl` behaves as before. The defaults of each step are in
`Hooks.optionalCommitMsg` and `Hooks.optionalPrePush`, and a consumer picks the
entries it wants by key. The mappings `Trailers.steps` and
`CommunityHealth.steps` are unchanged.

| Step id                       | Git hook   | Behaviour                                                                                                                |
| ----------------------------- | ---------- | ------------------------------------------------------------------------------------------------------------------------ |
| `check-community-files`       | pre-push   | Fails when a required community file is missing or empty, accepting the locations of GitHub, GitLab, and Forgejo.        |
| `block-protected-branch-push` | pre-push   | Blocks every update and force update of a protected branch, and blocks its deletion. It allows the push that creates it. |
| `block-fixup-push`            | pre-push   | Blocks a push that carries a `fixup!`, `squash!`, `amend!`, or work-in-progress commit.                                  |
| `check-signoff`               | commit-msg | Fails a message with no `Signed-off-by:` trailer, and optionally one that does not name the commit author.               |
| `add-agent-trailer`           | commit-msg | Adds an `Assisted-by:` trailer naming a detected AI coding agent.                                                        |
| `block-agent-commits`         | commit-msg | Fails a commit when an AI coding agent is detected.                                                                      |

The defaults are these.

- `check-community-files` requires `README`, `LICENSE`, `CODE_OF_CONDUCT`,
  `CONTRIBUTING`, and `SECURITY`, searches all three forges, and inherits
  nothing.
- `block-protected-branch-push` protects `main` and `master`, and allows neither
  a force update nor a deletion.
- `check-signoff` requires a `Signed-off-by:` trailer, and `matchAuthor` is off.
- `add-agent-trailer` writes the key `Assisted-by`.
- `block-fixup-push` and `block-agent-commits` have no settings.

Do not select both `add-agent-trailer` and `block-agent-commits`. With an agent
detected, the second blocks every commit that the first would annotate.

Two more steps, for the REUSE specification, are opt-in too. They need a
copyright holder and a licence, which have no default, so they are built by a
function and not listed in the `optional*` mappings.

| Step id          | Git hook   | Behaviour                                                                                  |
| ---------------- | ---------- | ------------------------------------------------------------------------------------------ |
| `reuse-annotate` | pre-commit | Adds an SPDX header to each staged file that states no copyright or licence (a fix).       |
| `reuse-lint`     | pre-commit | Fails when the tree is not compliant with the REUSE specification, with `reuse lint`.      |

## Usage

Create or edit `hk.pkl` in the consuming repository. The `import` line below
uses the placeholder package URI from `PklProject`. Replace it with the released
URI once the owner has published the package (see Release checklist).

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "package://example.invalid/repo-policy-pack@0.2.0#/src/Hooks.pkl"

hooks {
  ["commit-msg"] { steps = Hooks.commitMsg }
  ["post-commit"] { steps = Hooks.postCommit }
  ["prepare-commit-msg"] { steps = Hooks.prepareCommitMsg }
  ["pre-push"] { steps = Hooks.prePush }
}
```

Then run `hk install` to write the git hooks. This shape is the one that
`spec/e2e_spec.sh` builds and runs against real git and real hk 2.18.0, using
the package built from this repository.

To use only some steps, select them by key instead of assigning the whole
mapping, for example
`steps { ["block-no-verify"] = Hooks.prepareCommitMsg["block-no-verify"] }`.
That selection form is not exercised by the end-to-end spec.

### Optional steps

Pick optional steps by key, next to the steps of the first release. This example
keeps the first release steps of `commit-msg` and `pre-push`, adds two optional
`commit-msg` steps, and adds every optional `pre-push` step with its default
options.

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "package://example.invalid/repo-policy-pack@0.2.0#/src/Hooks.pkl"

hooks {
  ["commit-msg"] {
    steps {
      for (id, step in Hooks.commitMsg) { [id] = step }
      ["check-signoff"] = Hooks.optionalCommitMsg["check-signoff"]
      ["add-agent-trailer"] = Hooks.optionalCommitMsg["add-agent-trailer"]
    }
  }
  ["pre-push"] {
    steps {
      for (id, step in Hooks.prePush) { [id] = step }
      for (id, step in Hooks.optionalPrePush) { [id] = step }
    }
  }
}
```

To change an option, build the step with the function of its family module and a
typed options object from `Options.pkl`. Pkl checks every value when `hk.pkl` is
evaluated, before hk sees the step. The options reach the scripts as data in
`REPO_POLICY_PACK_*` environment variables, never as code.

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "package://example.invalid/repo-policy-pack@0.2.0#/src/CommunityHealth.pkl"
import "package://example.invalid/repo-policy-pack@0.2.0#/src/Trailers.pkl"
import "package://example.invalid/repo-policy-pack@0.2.0#/src/Options.pkl"

hooks {
  ["pre-push"] {
    steps {
      ["check-community-files"] = CommunityHealth.checkCommunityFiles(
        new Options.CommunityFilesOptions {
          required = List("README", "LICENSE", "SECURITY")
          inherited = List("SECURITY")
          forges = List("gitlab")
        })
      ["block-protected-branch-push"] = CommunityHealth.blockProtectedBranchPush(
        new Options.ProtectedBranchOptions {
          `protected` = List("main", "release/*")
          allowDelete = true
        })
      ["block-fixup-push"] = CommunityHealth.blockFixupPush
    }
  }
  ["commit-msg"] {
    steps {
      ["check-signoff"] = Trailers.checkSignoff(new Options.SignoffOptions { matchAuthor = true })
      ["add-agent-trailer"] = Trailers.addAgentTrailer(new Options.AgentTrailerOptions { key = "Generated-by" })
    }
  }
}
```

The step `block-agent-commits` takes no options, so it is a value and not a
function. Use it instead of `add-agent-trailer`, never next to it.

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "package://example.invalid/repo-policy-pack@0.2.0#/src/Trailers.pkl"

hooks {
  ["commit-msg"] {
    steps {
      ["block-agent-commits"] = Trailers.blockAgentCommits
    }
  }
}
```

Keep the step ids shown here. `HK_SKIP_STEPS` and the `Hooks-Skipped` trailer
name a step by its id. `protected` is a reserved word in Pkl, so the option is
written in backticks. A value that the options reject, such as the trailer key
`X.Agent`, fails evaluation with a type constraint error.

The examples in this section and in the Usage section were evaluated once with
`pkl eval` on 2026-12-21. The package URI is a placeholder, so the evaluation
replaced it with the path of `src/` in this repository. The shape that runs
against real git and real hk is the one in `spec/e2e_spec.sh`, which uses the
built package.

Two limits of the optional steps with hk 2.18.0 are recorded in the module
comment of `src/Hooks.pkl`. hk runs the steps of one hook in parallel unless a
step is `exclusive`, and the three `commit-msg` steps that rewrite the message
file (`add-config-trailer`, `add-skipped-trailer`, and `add-agent-trailer`) are
exclusive, so they never run at the same time as another step of that hook. That
rests on the documented meaning of `exclusive`: a real hk run gave one trailer
of each kind, but output cannot prove that a race is absent. And when one
`pre-push` step fails, hk was observed to abort the other running steps, in a
run where `block-protected-branch-push` failed. The end-to-end test "blocks a
push to main and allows a normal push of a feature branch" in `spec/e2e_spec.sh`
uses that scenario but does not assert the abort, so no test covers it. Two
simultaneous failures were not observed, so a second failure may go
unreported. The module comment of `src/Hooks.pkl` says that hk may show only one
of the two messages.

### REUSE steps

`Hooks.reusePreCommit` builds both steps from a typed options object. The hook
needs `fix = true`, because `reuse-annotate` is a fix, and the `reuse` tool
needs to be on `PATH`. It should also set `stash = "git"`, so that unstaged work
is kept out of the step and so out of the commit: hk stages the files that the
step processed, not only the files that it changed. List `reuse-annotate` first:
`reuse-lint` is exclusive, so it waits for the steps before it.

```pkl
amends "package://github.com/jdx/hk/releases/download/v2.18.0/hk@2.18.0#/Config.pkl"

import "package://example.invalid/repo-policy-pack@0.2.0#/src/Hooks.pkl"
import "package://example.invalid/repo-policy-pack@0.2.0#/src/Options.pkl"

hooks {
  ["pre-commit"] {
    fix = true
    stash = "git"
    steps = Hooks.reusePreCommit(new Options.ReuseOptions {
      copyright = "Adam Moss"
      license = "Apache-2.0"
    })
  }
}
```

The options are these.

- `copyright` is the holder written into the header, such as `Adam Moss`. It has
  no default.
- `license` is one SPDX licence identifier, such as `Apache-2.0`. It has no
  default.
- `styles` maps a file name suffix to a comment style of the `reuse` tool, for
  formats it does not know by name. The default is `.pkl` to `cppsingle`, and a
  value you set replaces the whole mapping.

The annotate step works on the staged files that are added, copied, modified, or
renamed. Only the part that is missing is written, so a file with a copyright
notice and no licence gets the licence line alone. The year is the year of the
commit that added the file, followed across a rename, and the current year for a
file that no commit holds. The step never stages anything itself. hk stages the
files that the step processed (`Step.stage` in the `Config.pkl` of hk 2.18.0),
which are all the staged files, so a staged file with unstaged changes would be
committed whole. The step therefore refuses every staged file with unstaged
changes, covered or not, and without `stash = "git"` a partly staged file blocks
the commit. With `stash = "git"` hk sets the unstaged changes aside first, and a
partly staged file is committed as it is staged. The step also fails, and says
why, for a file whose comment style is unknown, for a binary file (the tool
writes a `.license` file that you add to the commit), and for a path that git
quotes. The lint step reads the whole working tree, so a file that exists on
disk but is not committed passes.
[docs/explanation/decisions/0004-reuse-steps.md](docs/explanation/decisions/0004-reuse-steps.md)
records the decision, and `spec/reuse_spec.sh` and the REUSE examples of
`spec/e2e_spec.sh` run the steps against real git and real hk 2.18.0.

### Requirements on the machine

The scripts run under `sh`. They use utilities that Linux and macOS provide, and
not all of them are strictly POSIX: the signing key steps use
`grep -r --include`, and the `ps` fallback of the blocking steps uses `ps -ww`.
They also need the following tools.

- `git`, for every step. `check-signoff` needs git 2.15 or later
  (`git interpret-trailers --parse`) and fails closed with a message on an older
  git. `add-agent-trailer` and `block-agent-commits` use the same command to
  read existing trailers. With an older git they do not read them, so
  `add-agent-trailer` can add a trailer next to a `Co-Authored-By:` trailer for
  the same agent. The four trailer scripts also pass `--no-divider`, so that a
  line of three dashes in a message body is text, and a git that rejects the
  option is run without it. Checked on 2026-12-22 against the git
  documentation: the release notes of git 2.15.0 introduce `--parse`, and the
  manual of git 2.19.2 documents `--no-divider` where the manual of git 2.18.0
  does not. The release that added `--no-divider` is not established, because
  the 2.19.0 release notes do not mention it. The scripts probe the capability
  and do not depend on the version number. A git before 2.19 reads a body that
  holds a line of three dashes as a patch, which the option exists to prevent.
- `hk` on `PATH`, for `add-skipped-trailer`, which runs
  `hk config get skip_steps`.
- `sha256sum` or `shasum`, for `add-config-trailer`.
- `ssh-add`, for the two signing key steps.
- `/proc` on Linux, or `ps` elsewhere, for the two blocking steps and for the
  process tree signal of agent detection.

## Behaviour notes

### Hooks-Config and Hooks-Skipped

`Hooks-Config` holds the hex SHA-256 digest of `hk.pkl` at the repository root.
`hk.local.pkl` is not hashed. hk can also find its configuration through
`HK_FILE` or in a parent directory. Those cases are not supported: when the
repository root holds no `hk.pkl`, `add-config-trailer` fails and says so, and
the step can be skipped with `HK_SKIP_STEPS=add-config-trailer`. `Hooks-Skipped`
appears once for each skipped step, taken from `hk config get skip_steps`, which
merges the Pkl, git configuration, and environment sources. Both scripts are
idempotent, because hk runs `commit-msg` again on `git commit --amend`. Each run
replaces the existing trailers, so an amend never adds duplicates, and a skip
list that becomes empty removes the old `Hooks-Skipped` trailers.
`add-skipped-trailer` removes only its own trailers. Other trailers, including
empty ones such as `Fixes:`, are kept.

A merge commit made by `git merge` or `git pull` gets the trailers too. git
writes the merge message without a final newline, so the scripts add one before
they edit the message, and the trailers start their own block.
`spec/e2e_spec.sh` checks a merge with `-m`, a merge with the default message, a
merge made by `git pull`, and a merge commit that is then amended, which keeps
one `Hooks-Config` trailer.

Both scripts leave a message unchanged when git would abort the commit as empty,
so that adding a trailer does not turn an abandoned message into a commit. The
check applies git's own rules (`git_message_is_empty` in
`src/scripts/lib/process-tree.sh`): the message is cleaned in the mode that git
will use after `commit-msg`, cut at the scissors line, and then counts as empty
when it holds only blank lines and `Signed-off-by:` lines, or only the unedited
text of the commit template (`commit.template` or `-t`). A relative `-t` path is
read from the directory where git was started, which git passes to hooks as
`GIT_PREFIX`, and a relative `commit.template` is read from the repository root,
as git reads both. A `verbatim` message counts as empty only when nothing comes
before the scissors line. The cleanup mode comes from the command line of the
owning `git commit` or `git merge` (`--cleanup`), then from `commit.cleanup`,
and otherwise from git's default: `strip` when the message is edited, and
`whitespace` when `-m`, `-F`, or `-C` gives it without `-e`. Abbreviated long
options such as `--ed` and `--cl=strip` are read as git reads them, and short
options are read by the rules of each subcommand (`-s` is `--signoff` for
`git commit` and takes a strategy for `git merge`). Only `strip` removes comment
lines, which `git stripspace --strip-comments` finds by `core.commentChar`. With
`core.commentChar` set to `auto`, a line that starts with any character that git
may pick counts as a comment. The check fails safe: when it cannot be certain of
the mode, it assumes `strip`, which treats the most messages as empty. That is
the case for an option it does not know or that is ambiguous, for an owner other
than `git commit` or `git merge`, for a hook with no git ancestor, and for the
`ps` fallback, which loses argument boundaries, so that
`git commit -e -m "drop --no-edit"` cannot be misread there.
`spec/trailers_spec.sh` and `spec/e2e_spec.sh` test each of these rules, among
them `-s -e -m WIP`, `--ed`, `--edi`, `--cl=strip`, an unknown and an ambiguous
option, a hook with no git ancestor, the `ps` fallback, `git commit -s` with the
editor quit unchanged, an unedited template given with `-t` from a subdirectory
or with `commit.template`, and `core.commentChar=auto`. A message such as
`#123 fix the parser` given with `-m` or `-F`, or kept by `--cleanup=whitespace`
or `--cleanup=verbatim`, gets the trailers, except where the check assumes
`strip`. With git 2.43.0, an alias such as `git ci`, where `ci` stands for
`commit`, runs a child `git commit` that owns the hook, so
`git ci -m '#123 fix the parser'` gets the trailers too
(`spec/trailers_spec.sh`). When the template cannot be known, the message is
treated as empty and gets no trailer: that is the case for a relative `-t` path
when `GIT_PREFIX` is unset, and for the `ps` fallback whenever a word of the
command line looks like `-t` or `--template`, because the fallback cannot read
the path reliably. Limits: `GIT_MERGE_AUTOEDIT` is not read, and git aborts a
merge only when its message is empty, so for a merge the check can only treat
more messages as empty than git does. A commit made with `--allow-empty-message`
and an empty message gets no trailer.

A rebase pick does not run `commit-msg`, so replayed commits keep their trailers
unchanged. A rebase reword does run it.

### SSH signing key steps

- `user.signingKey` may hold the public key text, the public key text after the
  prefix `key::`, or the path to a public key file whose name ends in `.pub`. A
  leading `~/` in the path stands for `$HOME`. For a path, the steps read the
  key from the file and use the path without `.pub` as the private key. A path
  to a private key file is not supported.
- For key text, the steps search `$HOME/.ssh` for files named `*.pub` that
  contain the key, and treat the file name without `.pub` as the private key.
  This narrowing to `*.pub` files is an intended change from the old hook, which
  searched every file under `~/.ssh` except `allowed_signers_file` and
  `authorized_signatures` (see docs/how-to/migration.md).
- A key is matched by its type and key data only. A comment in `user.signingKey`
  or in the `.pub` file that differs from the comment of the loaded key does not
  matter.
- `add-ssh-signing-key` does nothing, and says why on standard error, when
  `user.signingKey` is unset, is not an SSH public key (for example a GPG key
  identifier), names a `.pub` file that does not exist, matches no `*.pub` file,
  matches more than one `*.pub` file, or names a public key whose private key
  file is missing.
- `ssh-add` may prompt for a passphrase, and the scripts do not suppress the
  prompt. Whether the prompt is visible when hk runs the step was not tested. A
  step that waits for a passphrase in a non-interactive session can block the
  commit.
- `remove-ssh-signing-key` removes the configured key after every commit,
  including a key that was already loaded before the commit started.
  `add-ssh-signing-key` returns early when the key is already loaded, so the
  removal step cannot tell a key it added from a key the user loaded. This
  matches the upstream behaviour. `ssh_spec.sh` tests the removal of a loaded
  key.
- hk runs `post-commit` after every replayed commit in a rebase, so the removal
  step runs many times in a rebase and does nothing when the key is not loaded.

### Blocking steps

Both blocking steps read the command line of the owning `git` process from the
process tree, because git does not pass the options to a hook. Matching is on
whole arguments, so a commit message that contains the text `--no-verify` is
allowed, and a remote named `skip.ci-mirror` is allowed.

- `block-no-verify` checks `git commit` for `--no-verify`, `-n`, and clusters
  such as `-an`, and checks `git merge` for `--no-verify`. On a merge only the
  long form counts, because `git merge -n` means `--no-stat`.
  `git pull --no-verify` passes the option to a child `git merge`, which owns
  the hook, so it is blocked too. A fast-forward makes no commit and runs no
  hook, so there is nothing to block.
- `block-skip-ci-push` also reads `push.pushOption` from the git configuration,
  which includes values given with `git -c`. It follows git's rules: the
  configured values count only when the command line gives no push option, an
  empty configured value clears the values before it, and `--no-push-option`
  clears the push options before it on the command line. The block message names
  the option that was found, and says when it came from the configuration.
- An alias is not read as an alias. With git 2.43.0, `git ci -n`, where `ci`
  stands for `commit`, runs a child `git commit -n` whose parent is the `git ci`
  process, so the sequencer rule below allows it
  (`spec/community_health_spec.sh`, "allows git ci -n through an alias, by the
  sequencer rule"). An alias of `push` runs a child `git push`, which
  `block-skip-ci-push` checks as usual (test "blocks -o skip.ci through an
  alias, which runs a child git push").
- Abbreviated long options are not detected. `git commit --no-veri` is allowed,
  although git accepts the abbreviation (`spec/community_health_spec.sh`,
  "allows --no-veri, an abbreviation of --no-verify that git accepts"). git
  itself rejects an ambiguous one such as `--no-ver`, which could be
  `--no-verbose` or `--no-verify`.
- A commit started directly by another git process is allowed (the sequencer
  rule). The rule applies to `git commit` only, not to the `git merge` that
  `git pull` starts. Git's sequencer runs a child `git commit -n` for
  `rebase --continue` after a conflict and for an edited squash or fixup. When
  the owning git process has a git process as its direct parent,
  `block-no-verify` treats the commit as the sequencer's own and allows it. A
  commit typed by a user or run by `rebase --exec` has a shell as its parent and
  is still blocked (tests "blocks -n" and "blocks a git commit -n run by rebase
  --exec, whose parent is a shell"). A commit run by an alias is a child of the
  `git` process that expanded the alias, so it is allowed, as the alias item
  above says. A wrapper that is itself named `git` and runs `git commit -n` as
  its direct child is allowed in error.
- Where `/proc` is not available (for example macOS), the scripts fall back to
  `ps`, which prints the arguments as one string. The fallback splits on blanks
  and so loses argument boundaries. It can block a commit whose message holds a
  blocked word, and `spec/community_health_spec.sh` tests that splitting. It can
  also allow a commit that the `/proc` path blocks, because an empty argument
  vanishes: in `git commit --allow-empty-message -m "" -n`, the fallback reads
  `-n` as the value of `-m`. `spec/community_health_spec.sh` tests that case
  too.
- When a hook has no git ancestor, the scripts allow and exit 0.
- On a block, the script prints a `Received:` line with the full command line of
  the git process. A push URL with embedded credentials would appear in that
  output.
- Set `HOOKS_DEBUG` to a non-empty value to trace either script.

### Community file check

`check-community-files` fails a push when a required file is missing or empty.

- **Working tree, not pushed commits.** The step reads the working tree at the
  repository root, as it is on disk when the hook runs. It does not read the
  commits that are pushed. A file that exists on disk but is not committed
  passes. A push with nothing to send is checked like any other push.
- **Superset across forges.** A file satisfies a requirement when it exists, and
  is not empty, in any location that any selected forge honours. The default
  selection is all three forges, and `forges` narrows it. This can pass a file
  that one forge ignores, and the package accepts that risk so that a repository
  that is correct for its own forge does not fail. The set of directories
  belongs to the forge, not to the file name, so it applies to every required
  name, `README` and `LICENSE` included. A file such as `docs/LICENSE`,
  `.gitlab/README.md`, or `.github/LICENSE` therefore passes, although no forge
  documents those places (GitLab documents `LICENSE` only at the root, and
  GitHub states no `LICENSE` location). The choice to read the working tree and
  to accept this superset awaits the owner's confirmation.
- **Documented assumption for undocumented locations.** GitLab and Forgejo
  document no location for `CONTRIBUTING`, `CODE_OF_CONDUCT`, or `SECURITY` (see
  the tables below). For those names the step accepts the root, `docs`, and the
  directories of the forge (`.gitlab` for GitLab, and `.forgejo`, `.gitea`, and
  `.github` for Forgejo). The directory `.github` is accepted whenever `github`
  or `forgejo` is selected. Setting `forges` to `gitlab` alone rejects a file
  that exists only in `.github`.
- **File names.** A name `NAME` is satisfied by a non-empty regular file called
  `NAME`, `NAME.md`, `NAME.rst`, or `NAME.txt`. Names are case sensitive only on
  a case-sensitive file system. On a case-insensitive one, such as the default
  on macOS, the test for an existing file matches whatever the letter case. A
  directory with the name does not count, and a symlink to a non-empty file
  passes.
- **Inherited names.** A name in `inherited` is skipped, for a repository whose
  organisation supplies the file. Any other missing name still fails.

The tables below are copied from `docs/reference/hk-behaviour.md`, where the
evidence is recorded. Every page was read on 2026-12-21 through a fetch tool
that answers from the page text. The column "Stored copy date reported" gives
the date of the stored copy that the tool said it used, or "none reported".
Absence from the pages read is not proof that a forge ignores a file.
Descriptions are paraphrased.

#### GitHub

| Item                                                            | Location and file names                                                                                                                                                                               | Source                                                                                                                                                               | Stored copy date reported | Read on    |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ---------- |
| CODE_OF_CONDUCT, CONTRIBUTING, SECURITY, SUPPORT, ACCESSIBILITY | `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, `SUPPORT.md`, `ACCESSIBILITY.md` in the repository root, `.github`, or `docs`. When several exist, `.github` wins, then the root, then `docs` | <https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/creating-a-default-community-health-file>                                  | 2026-11-24                | 2026-12-21 |
| GOVERNANCE                                                      | not documented on that page                                                                                                                                                                           | same page                                                                                                                                                            | 2026-11-24                | 2026-12-21 |
| LICENSE                                                         | The same page says a default licence file is not supported as a community health file. A repository `LICENSE` location is not stated on that page                                                     | same page                                                                                                                                                            | 2026-11-24                | 2026-12-21 |
| FUNDING                                                         | `.github/FUNDING.yml` on the default branch. An account can supply a default through a `.github` repository                                                                                           | <https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/displaying-a-sponsor-button-in-your-repository> | 2026-12-13                | 2026-12-21 |
| Issue templates                                                 | `.github/ISSUE_TEMPLATE`, with a `config.yml` in the same directory                                                                                                                                   | the community health file page above                                                                                                                                 | 2026-11-24                | 2026-12-21 |
| Pull request template, single                                   | `pull_request_template.md` in the root, `docs/`, or `.github/`. The page uses lower case and `.md` only, and does not say whether other capitalisation or extensions work                             | <https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/creating-a-pull-request-template-for-your-repository>           | 2026-11-23                | 2026-12-21 |
| Pull request template, several                                  | A `PULL_REQUEST_TEMPLATE/` directory in `.github`, the root, or `docs`, with one file for each template, selected by a `template` query parameter                                                     | same page                                                                                                                                                            | 2026-11-23                | 2026-12-21 |
| CODEOWNERS                                                      | `.github/`, the root, or `docs/`. The first found wins, in that order                                                                                                                                 | <https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners>                              | 2026-11-25                | 2026-12-21 |
| README                                                          | not asked of GitHub in this task                                                                                                                                                                      | not read                                                                                                                                                             | not applicable            | not read   |

#### GitLab

| Item                                                         | Location and file names                                                                                                                                                                                                                     | Source                                                        | Stored copy date reported | Read on    |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- | ------------------------- | ---------- |
| README                                                       | A file named `README`, `index`, or `_index` is rendered. A supported markup extension beats plain text, and ties go to the first in alphabetical order                                                                                      | <https://docs.gitlab.com/user/project/repository/files/>      | 2026-12-10                | 2026-12-21 |
| LICENSE                                                      | GitLab detects the licence from a file such as `LICENSE` or `COPYING` in the root of the default branch. It prefers `LICENSE`, `COPYING`, and their `.md` or `.txt` forms over names such as `LICENSE-3RD-PARTY.md`                         | <https://docs.gitlab.com/user/project/repository/>            | none reported             | 2026-12-21 |
| CODEOWNERS                                                   | One file, checked in this order, first match used: `CODEOWNERS` in the root, `docs/CODEOWNERS`, then `.gitlab/CODEOWNERS`. The page does not state case sensitivity                                                                         | <https://docs.gitlab.com/user/project/codeowners/>            | 2026-12-20                | 2026-12-21 |
| Issue templates                                              | `.gitlab/issue_templates/*.md`. Only `.md` is documented. A `Default.md` (name matched without regard to case) in that directory is the default template                                                                                    | <https://docs.gitlab.com/user/project/description_templates/> | none reported             | 2026-12-21 |
| Merge request templates                                      | `.gitlab/merge_request_templates/*.md`, with the same `Default.md` rule                                                                                                                                                                     | same page                                                     | none reported             | 2026-12-21 |
| Inherited templates                                          | A project inherits from its group and from the instance. The group and instance template repositories are Premium or Ultimate features                                                                                                      | same page                                                     | none reported             | 2026-12-21 |
| CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, GOVERNANCE | not documented. The files page, the repository page, and the templates page do not mention them. A search of `docs.gitlab.com` for a security policy file returned only pages about security policy projects, which are a different feature | pages above, plus a web search on 2026-12-21                  | not applicable            | 2026-12-21 |
| FUNDING                                                      | not documented. A web search found a GitLab issue titled "Add support for Sponsor button" (<https://gitlab.com/gitlab-org/gitlab/-/work_items/378701>). The issue was not read, so no status is claimed                                     | web search on 2026-12-21                                      | not applicable            | 2026-12-21 |

#### Forgejo

| Item                                                         | Location and file names                                                                                                                                                                                                                                                                                | Source                                                                                                                 | Stored copy date reported | Read on    |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- | ------------------------- | ---------- |
| Issue templates                                              | In one of the directories `.forgejo`, `.gitea`, `.github`, or `docs`, inside a subdirectory named `issue_template` or `ISSUE_TEMPLATE`, as `.md`, `.yaml`, or `.yml`. The configuration file is `config.yaml` or `config.yml` in the same subdirectory                                                 | <https://forgejo.org/docs/latest/user/issue-pull-request-templates/>                                                   | none reported             | 2026-12-21 |
| Pull request template                                        | One file named `PULL_REQUEST_TEMPLATE` or `pull_request_template`, with an `.md`, `.yaml`, or `.yml` extension, placed directly in one of the four directories above                                                                                                                                   | same page                                                                                                              | none reported             | 2026-12-21 |
| CODEOWNERS                                                   | `CODEOWNERS` in the root, `docs`, or `.forgejo`. Rules are regular expressions. The documented order of precedence between the locations is not stated in the text read                                                                                                                                | <https://forgejo.org/docs/latest/user/collaboration/pull-requests-and-git-flow/> (the `v15.0` copy of the page agreed) | none reported             | 2026-12-21 |
| FUNDING                                                      | A file with stem `FUNDING`, ending in `.yml` or `.yaml`, matched without regard to case, in `.forgejo`, then `.github`, then the root. The first match wins. No organisation-wide default is described                                                                                                 | <https://forgejo.org/docs/latest/user/repository/funding/>                                                             | 2026-12-18                | 2026-12-21 |
| README, LICENSE                                              | The first-repository page shows `README.md` and a `LICENSE` file at the root as examples. It does not state a rule for other names or places                                                                                                                                                           | <https://forgejo.org/docs/latest/user/first-repository/>                                                               | none reported             | 2026-12-21 |
| CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, SUPPORT, GOVERNANCE | not documented in the pages read (the first-repository page, the pull request and Git flow page, and the template page). A search of `forgejo.org` for these names returned only Forgejo project governance and code of conduct pages, which describe the Forgejo project and not a repository feature | pages above, plus a web search on 2026-12-21                                                                           | not applicable            | 2026-12-21 |

### Protected branch push check

`block-protected-branch-push` reads the ref lines that git gives a `pre-push`
hook. hk renders them from its `hook_stdin` template value into a step
environment variable, which the script reads as data.

- **Every update is blocked, not only a force update. The owner has not yet
  confirmed this rule.** An update and a force update of an existing protected
  branch are both blocked unless `allowForcePush` is true. A deletion is
  blocked unless `allowDelete` is true. The two switches do not cross:
  `allowForcePush` does not allow a deletion, and `allowDelete` does not allow
  an update. The option name `allowForcePush` is narrower than its effect, which
  is to lift every update of a protected branch, and the owner has not yet
  confirmed the name.
- **First push.** A push that creates a protected branch, such as the first
  push of `main` to an empty remote, is always allowed, because the remote has
  nothing yet to protect. The owner chose this on 2026-12-22. Every later push
  of that branch is an update and is blocked unless `allowForcePush` is true.
- **Patterns.** A pattern is matched against the whole branch name, without
  `refs/heads/`. `*` matches any run of characters, including `/`, so
  `release/*` matches `release/1.0/hotfix`. The pattern `*` alone is valid and
  protects every branch.
- **Branches only.** Only `refs/heads` is protected. A tag with the name of a
  protected branch is not.
- **Remote ref.** The match uses the remote ref, so
  `git push origin HEAD:refs/heads/main` is recognised.
- **Unknown old tip.** A force update is a non-fast-forward. When the old tip is
  not in the local repository, which happens after someone else moved the remote
  branch, the step cannot rule out a force update, so it blocks (unless
  `allowForcePush` is true) and says so.
- **Many refs.** Every ref line of a push travels in one environment string,
  `REPO_POLICY_PACK_REFS`, for this step and for the fixup push check. A push of
  several hundred to a thousand refs, such as `git push --tags` or `--mirror` in
  a repository with many tags, can exceed the limit that Linux sets for one
  string (128 KiB) and fail with "Argument list too long" before the script
  runs. The push is then blocked, so the failure is safe, and hk prints the
  whole script. The way out is `HK_SKIP_STEPS` with the step names, for that
  push. The final review reproduced this with 1,200 tags (about 144 KB of ref
  lines) pushed to a local bare repository. No example in this repository tests
  it, and the exact threshold was not measured.
- **Not proven.** Pushes over SSH or HTTPS were not probed. The pre-push input
  was probed against a local bare repository (docs/reference/hk-behaviour.md).

### Fixup and work-in-progress push check

`block-fixup-push` blocks a push that carries a commit whose subject starts with
`fixup!`, `squash!`, or `amend!`, or is a work-in-progress marker.

- **Subjects.** The prefixes `fixup!`, `squash!`, and `amend!` are matched on
  the start of the subject and are case sensitive, as git is. The
  work-in-progress shapes are `WIP`, `WIP:`, `WIP <text>`, `[WIP]`, and `(WIP)`,
  in any letter case. A subject such as `wipe the cache` passes, and so do `WIP`
  followed by a tab and `WIP-1`. This set of shapes was chosen during the build,
  and the owner has not yet confirmed it.
- **Which commits.** For an update, the commits in the range from the old tip to
  the new tip. For a new branch, the commits that no remote-tracking ref holds,
  and with no remote-tracking ref (the first push to an empty remote), the whole
  history. A deletion and an empty input pass.
- **Stale remote-tracking refs.** A commit that the remote already holds but
  that no local remote-tracking ref lists is inspected too. That can block a
  push for an old commit, and never lets a new one pass.
- **Failing safe.** A new tip that is not in the repository fails, and an old
  tip that is not in the repository is handled as a new branch, so that more
  commits are inspected, never fewer.

### Sign-off check

`check-signoff` fails a commit message that has no `Signed-off-by:` trailer.

- **Git version.** It needs git 2.15 or later and fails closed with a clear
  message on an older git.
- **Trailer block only.** The trailers come from
  `git interpret-trailers --parse`, so a `Signed-off-by:` line in the body or in
  a quote does not count. A folded trailer is unfolded, and the key matches in
  any letter case.
- **Merge messages.** A merge message is checked like any other. A merge without
  a sign-off is rejected, so a workflow that exempts merges must skip the step
  for merges. The owner has not yet confirmed this choice.
- **`matchAuthor`.** When true, the sign-off must name the author, as
  `Name <email>` exactly as `git var GIT_AUTHOR_IDENT` reports it, so
  `git commit --author=...` is honoured. `git commit --signoff` signs as the
  committer. With a different author and committer, `git commit -s` alone does
  not satisfy `matchAuthor`, and the sign-off must be added by hand.
- **Fail-open paths.** The step shares the empty-message check of the trailer
  steps, so a commit made with `--allow-empty-message` and an empty message, and
  a message whose cleanup option or template the check cannot read (an unknown
  or ambiguous cleanup option, or a relative `-t` path with `GIT_PREFIX` unset),
  are not checked.

### Agent detection

`add-agent-trailer` and `block-agent-commits` share one detection routine,
`agent_detect` in `src/scripts/lib/agents.sh`. It tries three signals in order
and reports the first match.

1. **The environment.** The table below lists the variables. Only `CLAUDECODE=1`
   is vendor documented, by Anthropic. Anthropic also documents that its IDE
   extensions set `CLAUDECODE` in their integrated terminals, so a human who
   commits from such a terminal is detected as Claude Code. This was not tested
   in a real IDE. Every other entry is community listed: a third party names it,
   and no vendor page read confirms it.
2. **The process tree.** The step compares the base name of the first word of
   the command line of each ancestor of the step shell (`argv[0]` in
   `/proc/PID/cmdline`, or the command name that `ps` prints where there is no
   `/proc`) with `claude` and `opencode`, the only two names that a vendor page
   gives. A process can set its own `argv[0]`, so this signal can be spoofed,
   and it can miss an agent under another name. An agent started through an
   interpreter, for example `node .../cli.js`, shows the interpreter as its
   executable and is not found.
3. **An existing trailer.** A `Co-Authored-By:`, `Assisted-by:`, or
   `Generated-by:` trailer (or one under the configured key) that names an agent
   counts. `add-agent-trailer` uses it to avoid a duplicate.
   `block-agent-commits` keeps it deliberately: an agent that unsets its
   variables but writes its own co-author trailer is otherwise not caught.

The trailer value is the agent display name from the table and nothing else: no
environment value, command line, path, or model name. The key must be letters,
digits, and `-`, not starting with `-`, because git accepts nothing else in a
trailer key. A different agent adds a second trailer, because the step uses
git's `addIfDifferent` rule, and a trailer that the user wrote is never removed
or rewritten.

The variables `AGENT` and `AI_AGENT` are deliberately not read. The sources
disagree on which comes first, whether `AGENT` counts, and which values opt out,
and no vendor documents either one. The owner has not yet confirmed this choice,
or the choice to carry only the executable names `claude` and `opencode`.

Detection can name a human:

- A human who exports a community listed variable in their own shell, for
  example `COPILOT_GITHUB_TOKEN`, is detected as that agent on every commit from
  that shell. The step never prints the value of that variable.
- A human co-author whose first name is Claude, or whose whole name is a
  single-word agent name such as Amp, Pi, Goose, or Cursor, is read as that
  agent by the trailer signal.

Detection is advisory and can be bypassed: an agent can unset its variables or
run git outside its process tree, a user can pass `--no-verify`, skip a step
with `HK_SKIP_STEPS`, or use a rebase pick, which runs no `commit-msg` hook. A
server-side policy remains necessary wherever the rule matters.

Agent table, copied from `docs/reference/hk-behaviour.md`. A variable is
labelled vendor documented only when the vendor publishes it. The sources S1 to
S6 are listed there.

| Agent display name | Environment variables                                                                                            | Status                                                                                                             | Sources                                                       | Executable name and its label                                                                        |
| ------------------ | ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| Claude Code        | `CLAUDECODE` (value `1`)                                                                                         | vendor documented                                                                                                  | S1. Also listed by S2, S3, S4, S5                             | `claude`, vendor documented, from the vendor quickstart <https://code.claude.com/docs/en/quickstart> |
| Claude Code        | `CLAUDE_CODE`, `CLAUDE_CODE_IS_COWORK`                                                                           | community listed                                                                                                   | S2 (both), S3 (`CLAUDE_CODE`)                                 | not applicable                                                                                       |
| Codex              | `CODEX_SANDBOX`, `CODEX_CI`, `CODEX_THREAD_ID`                                                                   | community listed                                                                                                   | S2, S3, S4 (`CODEX_SANDBOX`), S5 (`CODEX_THREAD_ID`), S6      | not verified                                                                                         |
| Cursor             | `CURSOR_AGENT`, `CURSOR_TRACE_ID`, `CURSOR_EXTENSION_HOST_ROLE` (S3 uses it only when its value is `agent-exec`) | community listed                                                                                                   | S2, S3, S4 (`CURSOR_AGENT`)                                   | not verified                                                                                         |
| Gemini CLI         | `GEMINI_CLI`                                                                                                     | community listed                                                                                                   | S2, S3, S5                                                    | not verified (the vendor page read gave the package `@google/gemini-cli` and no launch command)      |
| OpenCode           | `OPENCODE`, `OPENCODE_CLIENT`                                                                                    | community listed                                                                                                   | S2 (both), S3 (`OPENCODE_CLIENT`), S5 (`OPENCODE` and others) | `opencode`, vendor documented, from the vendor page <https://opencode.ai/docs/>                      |
| Antigravity        | `ANTIGRAVITY_AGENT`                                                                                              | community listed                                                                                                   | S2, S3, S5                                                    | not verified                                                                                         |
| Augment            | `AUGMENT_AGENT`                                                                                                  | community listed                                                                                                   | S2, S3, S5                                                    | not verified                                                                                         |
| Amp                | `AMP_CURRENT_THREAD_ID`                                                                                          | community listed                                                                                                   | S2, S5                                                        | not verified                                                                                         |
| Cline              | `CLINE_ACTIVE`                                                                                                   | community listed                                                                                                   | S3                                                            | not verified                                                                                         |
| Goose              | `GOOSE_TERMINAL`                                                                                                 | community listed                                                                                                   | S3                                                            | not verified                                                                                         |
| GitHub Copilot     | `COPILOT_MODEL`, `COPILOT_ALLOW_ALL`, `COPILOT_GITHUB_TOKEN`, `COPILOT_CLI`                                      | community listed. `COPILOT_GITHUB_TOKEN` looks like a credential name and must never be printed                    | S2, S3                                                        | not verified                                                                                         |
| Replit             | `REPL_ID`                                                                                                        | community listed, and S6 calls it a weak signal because every Replit workspace has it, including human-driven ones | S2, S3, S4, S6                                                | not applicable                                                                                       |
| Pi                 | `PI_CODING_AGENT`                                                                                                | community listed                                                                                                   | S2                                                            | not verified                                                                                         |
| Qwen Code          | `QWEN_CODE`                                                                                                      | community listed                                                                                                   | S5                                                            | not verified                                                                                         |
| Devin              | none. S3 checks for the file `/opt/.devin`                                                                       | community listed                                                                                                   | S3                                                            | not applicable                                                                                       |

### Hook behaviour with hk

- hk runs the steps of one hook in parallel unless a step is `exclusive`.
- hk was observed to abort the other running steps when one failed, in a run
  where `block-protected-branch-push` failed. The end-to-end test "blocks a push
  to main and allows a normal push of a feature branch" in `spec/e2e_spec.sh`
  uses that scenario but does not assert the abort, so no test covers it. Two
  simultaneous failures were not observed, so a second failure may go
  unreported. The module comment of `src/Hooks.pkl` says that hk may show only
  one of the two messages.
- The `pre-push` input was probed over a file path to a local bare repository. A
  push over SSH or HTTPS was not probed.
- `Script.load` rejects `{{`, `{%`, and `{#`. The `{#` check is a precaution,
  because it opens a comment in the template syntax. Whether hk treats it as a
  template marker was not tested, and no script holds it.

## Assumptions

- The owner is the only contributor to the three upstream repositories, so the
  owner may relicense that code under Apache-2.0. This was checked with
  `git shortlog` on 2026-12-02 and shows one author in all three.
- hk passes the commit message file to commit-msg steps as the `commit_msg_file`
  template variable. This is proven for hk 2.15.0 by the probes and for hk
  2.18.0 by the end-to-end spec (docs/reference/hk-behaviour.md). In the main
  worktree it renders as `.git/COMMIT_EDITMSG`, relative to the repository root.
  In a linked worktree it renders as an absolute path under
  `.git/worktrees/<name>/`, and `spec/e2e_spec.sh` proves that a commit in a
  linked worktree gets one `Hooks-Config` trailer holding the digest of the
  worktree's `hk.pkl`.
- hk supports `post-commit`. This is proven for hk 2.15.0 by the probes and for
  hk 2.18.0 by the end-to-end spec.
- A running step learns the skipped steps by running `hk config get skip_steps`.
  This is proven for the Pkl, git configuration, and environment sources. Steps
  skipped by profile, condition, or file selection are not proven to be
  reported.
- hk 2.18.0 is the latest stable hk release. This was derived on 2026-12-21 from
  the crates.io listing, which gave 2.18.0 as the highest stable version updated
  on 2026-12-18, and from the release asset for v2.18.0 answering with HTTP 200.
  The stable flag on the GitHub release page was not checked. Check the release
  page before publishing.
- The package is evaluated by the hk version that matches the pinned
  `package://` URL.
- The forge locations and the agent variables are as recorded in
  docs/reference/hk-behaviour.md on 2026-12-21. Forge conventions and agent
  variables change, and each entry can become stale. GitLab and Forgejo document
  no location for `CONTRIBUTING`, `CODE_OF_CONDUCT`, or `SECURITY`, so the step
  applies a stated assumption for them.
- Anthropic documents `CLAUDECODE=1` as of 2026-12-21. It may change between
  releases.
- Environment variables set by a tool before `git commit` reach an hk step. This
  is proven for variables set by the shell that runs git
  (docs/reference/hk-behaviour.md), and not for any particular agent.

## Risks

| Risk                                                                                                                            | Impact                                                                                                     | Mitigation                                                                                                                          |
| ------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| The package is pinned to one hk version.                                                                                        | A new hk release may require a new package release.                                                        | The pinned version is recorded here, and the tests run against it.                                                                  |
| Old commits carry `Pre-Commit-Config` and `Pre-Commit-User-Skipped`.                                                            | Tooling that searches history sees two names.                                                              | Both names are documented in docs/how-to/migration.md.                                                                              |
| The process-tree walk in the two blocking hooks depends on `/proc` or `ps` output.                                              | A different parent chain under hk could break detection.                                                   | The walk is isolated in `src/scripts/lib/process-tree.sh` and tested. The limits are listed under Blocking steps.                   |
| `--no-verify` and push options can be bypassed by a user who removes the hooks.                                                 | The blocking hooks are advisory, not enforcement.                                                          | Server-side checks remain necessary.                                                                                                |
| The `Hooks-Config` trailer does not prove any hook ran.                                                                         | Misuse in a threat model.                                                                                  | The warning at the top of this document.                                                                                            |
| `ssh-add` can prompt for a passphrase.                                                                                          | A hook may block in a non-interactive session.                                                             | Documented. The prompt is not suppressed.                                                                                           |
| A key that was loaded before the commit is removed after it.                                                                    | The user must load the key again.                                                                          | Documented. This matches the upstream behaviour.                                                                                    |
| Inlined script text could contain hk template markers.                                                                          | hk would alter or fail the command.                                                                        | `Script.load` fails evaluation on `{{`, `{%`, or `{#`, and `tests/pkl/Script.test.pkl` covers it.                                   |
| hk ignores `packageZipUrl` and derives the ZIP URL from `baseUri`.                                                              | A release whose `baseUri` does not serve the ZIP at the derived URL fails in hk, and works in the pkl CLI. | See the Release checklist.                                                                                                          |
| The package placeholders are not released values.                                                                               | A consumer cannot use the package until the owner publishes it.                                            | See the Release checklist.                                                                                                          |
| A push URL with credentials is printed by a block message.                                                                      | Credentials appear in the hook output.                                                                     | Not mitigated. Avoid credentials in push URLs.                                                                                      |
| Agent detection is spoofable, incomplete, and can name a human.                                                                 | A commit can lack an `Assisted-by:` trailer, carry one wrongly, or be blocked wrongly.                     | The warning at the top of this document, and the limits under Agent detection. Never use it as an access control.                   |
| The community file check accepts a location that a forge ignores, for every required name, and reads the working tree.          | A false pass. The owner has not yet confirmed reading the working tree.                                    | Documented. Narrow `forges`. A server-side check remains necessary.                                                                 |
| `block-protected-branch-push` blocks every update of an existing protected branch, a plain fast-forward included.               | A routine push to `main` is refused with the default options. The owner has not yet confirmed this rule.   | Documented. Set `allowForcePush = true`, or skip the step with `HK_SKIP_STEPS`. The first push that creates the branch is allowed.  |
| Forge conventions or agent variable names change.                                                                               | A false pass, a false block, or silent loss of detection.                                                  | The sources and dates are recorded in docs/reference/hk-behaviour.md, the tables are in one place each, and every entry has a test. |
| `Script.load` does not reject `{#`.                                                                                             | If hk treated it as a template marker, a script containing it would be altered.                            | No script contains it. Not tested in hk.                                                                                            |

## Constraints

- hk does not resolve `@name` dependency imports, so the package imports hk
  `Config.pkl` through the full pinned `package://` URL.
- Package contents are immutable once published, so every change needs a new
  version.
- hk applies its own templating to step commands, so no script may contain `{{`
  `{%`, or `{#`.
- Scripts must run under `sh` with utilities that Linux and macOS provide, plus
  `git`, `hk`, `ssh-add`, and a SHA-256 tool. They are not strictly POSIX (see
  Requirements on the machine).
- Windows is not supported.
- Tools and tasks are declared in `mise.toml`.

## Development

Install the tools with mise, then run the tasks. ShellSpec 0.28.1 is not
installed by mise in every environment. Set `REPO_POLICY_PACK_SHELLSPEC` to the
path of the `shellspec` executable. Set `REPO_POLICY_PACK_PKL_CA` to a CA bundle
path when Pkl needs one to fetch the hk package. TLS verification stays on.

```text
mise run check        # evaluates every Pkl module and runs shellcheck
mise run test:pkl     # runs the Pkl tests
mise run test:shell   # runs ShellSpec under sh, bash, and zsh
mise run package      # builds the package ZIP into .pkl-package
```

The ShellSpec specs create throwaway repositories and never run git against this
repository. A spec isolation guard enforces that: every repository helper
refuses an empty variable, this repository, and a directory that is not a
scratch repository, and a snapshot of this repository's `HEAD` and refs is
compared after every example. Two limits are known. The guard refuses scratch
repositories placed under the project root, so a `TMPDIR` inside the project
breaks it, and it does not parse global git options that take a separate
argument, such as `--git-dir X`.

The package ZIP holds `src/`, `LICENSE`, `LICENSES/`, `NOTICE`, `REUSE.toml`,
and this README. It does not hold `PklProject`, because `pkl project package`
writes the project metadata to a separate file (`repo-policy-pack@0.2.0`) next
to the ZIP. The `exclude` list in `PklProject` leaves out tests, specs,
documentation, the helper scripts, `renovate.json`, `mise.toml`, and
`mise.lock`. The scripts are read with relative `read()` calls, so all of
`src/`, including `src/scripts/lib/`, stays in the ZIP.

## Release checklist

The values in `PklProject` for `baseUri` and `packageZipUrl` are placeholders on
the reserved `example.invalid` host. They are not release values. The owner must
complete these steps before any release. Nothing in this repository publishes
the package.

The owner chose version 0.2.0 for the release that carries the optional steps,
the REUSE steps, and the updated dependencies. `PklProject` and the examples in
this document read `0.2.0`. A change to the version needs every `import` line
in this document to change with it.

1. Choose the publish location and replace `baseUri` and `packageZipUrl` in
   `PklProject`. hk ignores `packageZipUrl` and fetches
   `https://<host>/<path>@<version>.zip`, derived from `baseUri`. The real
   `baseUri` must therefore serve the ZIP at exactly that URL, and the metadata
   file at `https://<host>/<path>@<version>`.
2. Once the location exists, run
   `pkl project package . --output-path <directory>` without
   `--skip-publish-check`, and confirm the build succeeds. The
   `mise run package` task skips the publish check, because the placeholder
   `baseUri` fails it.
3. Check that the hk 2.18.0 release is flagged as stable on the GitHub release
   page.
4. Update the `import` line in the usage example above to the released URI.
5. Upload the ZIP, its metadata file, and the checksums, and then evaluate a
   consuming `hk.pkl` with hk to confirm the package resolves.

## Gates and development container

Install the pinned tools with `mise install --locked`, then run `mise run lint`
and `mise run test`. [docs/how-to/development.md](docs/how-to/development.md)
lists the gates, the development container, and what was not proven.

## Licence

Three licences apply, chosen by what a file is, and `REUSE.toml` records which
file has which:

- Source code, tests, gates, workflows, and the container build are
  Apache-2.0. See `LICENSE` and `NOTICE`.
- Prose documentation, which is this README, `docs/`, and `plans/`, is
  CC-BY-4.0.
- Trivial configuration and generated data, such as `renovate.json`,
  `.gitignore`, `mise.lock`, and the locks under `.mise/locks/`, are CC0-1.0.

The licence texts are under `LICENSES/`. The standards that the package meets
are listed, with evidence, in
[docs/reference/standards.md](docs/reference/standards.md).
