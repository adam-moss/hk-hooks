---
title: "ADR 0004: REUSE steps"
subtitle: Why the package adds an SPDX header on commit and lints the tree
description: Architecture decision record for the reuse-annotate and reuse-lint steps, with the context, the decision, the consequences, the assumptions, the risks, the constraints, and the alternatives that were rejected.
owner: Adam Moss
diataxis_type: explanation
icon: lucide/scale
---

# ADR 0004: REUSE steps

## Status

The direction was accepted by the owner on 2026-12-21: lint and annotate on
commit, in the `pre-commit` hook, with the year taken from the commit that added
the file and the copyright holder set by the consumer. The details under
Decision were made during the build and await the owner's review.

## Context

The [REUSE specification][reuse-spec] asks that every file state its copyright
and licence in a machine-readable way, and the `reuse` tool checks it. The
owner's sibling template, `golang-lambda`, runs `reuse lint` as a gate and a
`reuse:annotate` task that writes the header for a file that lacks one, dating
it by the commit that added it. The owner wants the same two actions available
to any repository that uses hk, as steps of this package.

- hk 2.18.0 ships no builtin for `reuse`. A search of the cached package
  (`Builtins.pkl`, `builtins/`, and `builtins_meta.json`) for the word found
  nothing (`docs/reference/hk-behaviour.md`, "REUSE steps").
- The holder and the licence belong to the project, so no default is right.
- `reuse annotate` cannot write a comment into every format. It does not know
  Pkl by name, it writes a separate `.license` file for a binary file, and it
  skips a file of an unknown style only when told to.

## Decision

Two steps, in `src/Reuse.pkl`, for the `pre-commit` hook.

- `reuse-annotate` is a fix. For each staged file that is added, copied,
    modified, or renamed, `reuse lint-file` says whether copyright or licence
    information is missing, and only the missing part is written with
    `reuse annotate`. The year is the year of the commit that added the file,
    followed across a rename, and the current year for a file no commit holds.
    The holder, the licence identifier, and the comment styles for formats the
    tool does not know reach the script as `REPO_POLICY_PACK_REUSE_*` data.
    `.pkl` is mapped to `cppsingle` by default.
- `reuse-lint` is an `exclusive` check that runs `reuse lint` over the whole
  tree, because a licence text and `REUSE.toml` decide the verdict for every
  file. It waits for the steps listed before it, so a consumer lists
  `reuse-annotate` first.
- The steps are built by a function, `Hooks.reusePreCommit(options)`, because
  `Options.ReuseOptions` has no default holder or licence. They are not in the
  `optional*` mappings.
- The annotate script never stages a file itself. hk stages the files that the
  step processed (`Step.stage` in the `Config.pkl` of hk 2.18.0), which are all
  the staged files, so a staged file with unstaged changes would be committed
  whole. The script refuses, and fails the step with a message, for every staged
  file with unstaged changes, whether or not it needs a header, and it reads
  each path literally. It also refuses a file of an unknown style, a binary file
  (it leaves the `.license` file that the tool wrote, unstaged, and names it),
  and a path that git quotes.
- The hook needs `fix = true` for the annotate step to run. In a check-only run
  the lint step still fails a tree that lacks headers.
- The hook should set `stash = "git"`. hk then sets unstaged changes aside
  before the step and restores them after it, so a partly staged file is
  committed as it is staged. Without it, the script refuses a partly staged
  file and the commit is blocked. Both cases are run against real hk in
  `spec/e2e_spec.sh`.

## Consequences

- A commit that adds a source file gains its header without a manual step, and
  the header names the year of that commit.
- A tree that is not compliant fails the commit, with the output of
  `reuse lint`.
- The steps need the `reuse` tool on `PATH`. A missing tool fails the step with
  a message, never passes.
- The repository itself follows the same specification: `REUSE.toml`, the
  licence texts under `LICENSES/`, and the `lint:reuse` gate, which proves the
  tool can fail and compares the files it examined with the files git lists.
  Three licences apply: Apache-2.0 for code, CC-BY-4.0 for prose, and CC0-1.0
  for trivial configuration and generated data.

## Assumptions

- The consumer installs `reuse` 6.3.0 or later. The behaviour recorded in
  `docs/reference/hk-behaviour.md` is for 6.3.0.
- The consumer runs the hook with `fix = true`, and a licence text is committed
  under `LICENSES/`.
- A commit is made in the year that the header records, except across midnight
  on 31 December.

## Risks

- A header is written into the working file. A file with partly staged changes
  is refused, and nothing proves that every partial staging is detected. A
  consumer who sets `stash = "git"` relies on hk to set the changes aside and
  restore them, which the e2e example shows for one file only.
- `reuse lint` reads the working tree, not the index, so an uncommitted file can
  pass the check while the commit lacks it.
- The year of a file added before the repository's history was rewritten is the
  year of the rewritten commit.
- The repository records a copyright year of 2026 for every file in
  `REUSE.toml`, which is the year of its creation and not a per-file year.
- A parallel step that edits the same files while `reuse-annotate` runs could
  race it. `reuse-lint` is exclusive, `reuse-annotate` is not.

## Constraints

- Scripts run under `sh`, `bash`, and `zsh` alike, so no unquoted word split.
- Option values are data, validated by Pkl types before hk sees the step.
- No step stages a file itself.

## Alternatives rejected

- A single step with a check and a fix. The `Config.pkl` of hk 2.18.0 says a
  hook with `fix = true` uses fix commands, so the lint would not run after the
  annotate.
- Making `reuse-annotate` exclusive. It would block every step listed after it
  until it finished, for no gain over making the lint exclusive.
- Annotating a binary file by staging the `.license` file from the script. The
  hk documentation says a script that writes the index itself belongs in an
  exclusive step, and the owner can add the file with one command.
- Annotating the staged blob and not the working file. `reuse` reads files from
  disk, so that would need a copy of the index on disk.

[reuse-spec]: https://reuse.software/spec/
