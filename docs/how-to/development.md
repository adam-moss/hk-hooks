---
title: Develop repo-policy-pack
subtitle: Set up the tools, run the gates, and use the development container
description: How to install the pinned tools, run the lint gates and the tests, and open the development container for the repo-policy-pack repository, with the limits of what was proven.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/wrench
---

# Develop repo-policy-pack

This page shows how to set up a working copy, run every check, and use the
development container. The pins and gates follow the pattern of the sibling
`golang-lambda` template, cut down to what a Pkl package with shell scripts
needs.

## Set up

1. Install [mise](https://mise.jdx.dev/) at release 2026.12.14 or later.
   `min_version` in `mise.toml` makes an older mise refuse to read the
   repository, because the lockfile format needs the newer release.
2. Run `mise install --locked`. It installs the thirteen tools that `mise.toml`
   pins, from the records in `mise.lock`. The records differ by tool: a
   provenance record for some, a signer record for two, a checksum alone for
   three, and a sub-lock for the two that mise installs through npm and uv.
   `docs/reference/standards.md`, control PO.3, lists which.
3. Supply ShellSpec. It is not a mise tool here. Check out tag 0.28.1, which is
    commit `90e48c950239f3b8a9fdfa3e869592872c77b981`, and set
    `REPO_POLICY_PACK_SHELLSPEC` to the `shellspec` executable in that checkout.
    The `test:shell` and `test:gates` tasks stop with a message that names the
    variable when the file is missing. Its default value is a path on the
    machine that wrote the task, so set it on any other machine.

## Run the checks

| Command               | What it does                                                            |
| --------------------- | ----------------------------------------------------------------------- |
| `mise run lint`       | Runs `check` and every gate below, and reports each failure             |
| `mise run test`       | Runs the Pkl tests, the ShellSpec suite, and the tests of the gates     |
| `mise run test:pkl`   | Runs the Pkl tests                                                      |
| `mise run test:shell` | Runs the ShellSpec suite under `sh`, `bash`, and `zsh`                  |
| `mise run test:gates` | Plants a defect for each gate in the spec and requires the gate to fail |
| `mise run package`    | Builds the package locally, skipping the publish check                  |

In a pipeline, use `mise run --continue-on-error lint`, so that one run reports
every failing gate and not only the first.

## The gates

Each `lint:*` gate prints an OK line that names the units it examined.
`tests/gates/gates_spec.sh` copies the tree to a scratch repository, plants a
defect for each `lint:*` gate, and requires the gate to fail with the expected
message. Three defects are planted for `lint:punctuation` (an em-dash and two
emoji), and at least one for each other gate, with six for `lint:pins`. The
divider and region checks of `lint:punctuation` have no planted defect. The
`check` task is not a gate of that kind: it has no planted defect, and its
verdict is the exit status of `pkl eval` and `shellcheck`. Some gates also prove
their own detector on a planted case at run time: `lint:workflows`,
`lint:reuse`, `lint:secrets`, `lint:spelling`, `lint:yaml`, and the exact
version rule of `lint:pins`. The `test` workflow runs `mise run test:gates`, so
the evidence that the gates can fail is renewed on every pull request.

| Gate                | What it checks                                                                                              |
| ------------------- | ----------------------------------------------------------------------------------------------------------- |
| `check`             | Every Pkl module evaluates, and shellcheck accepts every shell file                                         |
| `lint:markdown`     | rumdl accepts every Markdown file, and its opt-in rules are shown to be in force                            |
| `lint:front-matter` | Every Markdown file carries title, subtitle, description, owner, diataxis_type, and icon                    |
| `lint:punctuation`  | No Unicode dash, quote, ellipsis, arrow, emoji, or non-breaking space, no ruled divider, and paired regions |
| `lint:spelling`     | cspell accepts British spelling, its dictionaries exist, and every project word is used                     |
| `lint:yaml`         | ryl accepts every YAML file and refuses one with no document start                                          |
| `lint:workflows`    | zizmor and arbitre accept every workflow and each refuses a planted defect                                  |
| `lint:reuse`        | reuse reports the tree compliant, reports a planted uncovered file, and examined every file git lists       |
| `lint:secrets`      | betterleaks finds no secret in the tracked files and reports every planted credential                       |
| `lint:pins`         | Tools, actions, and images are pinned exactly, and the pins that must agree do agree                        |

`lint:pins` also holds every hk package URL in `src`, `spec`, `tests`, and
`README.md` to the hk release that `mise.toml` pins. Raising the hk pin is
therefore a change in many files, and the end-to-end spec carries a second
record: the cache file name that hk derives from the package URL. The new name
must be read from the cache that hk itself writes, as
`docs/reference/hk-behaviour.md` shows for 2.18.0, and never only computed.

## Build the documentation site

The pages under `docs/` are organised by Diataxis: `tutorials/`, `how-to/`,
`reference/`, and `explanation/`, each with an `index.md`. `zensical.toml` lists
every published page, so a new page appears on the site only when it is added to
the `nav` there. Every page carries `icon: lucide/` followed by a Lucide icon
name in lower case with hyphens, such as `lucide/book-open`.

Run `mise run docs:build` to build the site into `site/`, which git ignores.
The task fails on any warning, such as a link that does not resolve. The `docs`
workflow runs the same task on every pull request that changes the pages, and
publishes to GitHub Pages from `main` only. The repository's Pages setting must
be "GitHub Actions"; a workflow cannot set it. Front matter is read as YAML by
the site generator, so a value that contains a colon followed by a space must be
quoted, which `lint:front-matter` does not check but the build does.

## Use the development container

Open the repository in an editor that supports Dev Containers, or build the
image with `docker build .devcontainer`. The container runs as a non-root user
with all capabilities dropped and `no-new-privileges` set. Its
`postCreateCommand` runs `mise install`.

If the image is built behind a proxy that re-signs TLS, place the proxy
certificate in `.devcontainer/usr/local/share/ca-certificates/`, as the README
in that directory explains.

## Assumptions, risks, and constraints

Assumptions:

- The pins that were copied from `golang-lambda` (the Debian base image digest,
  the Dockerfile syntax image digest, the two action commits, and the editor
  extension versions) are valid. They were not verified here, because the
  registries and the GitHub API were not reachable from the environment that
  wrote this page.
- The `reuse` tool is installed by the mise `pipx` backend, which uses uv and a
  mise-managed Python. `mise latest` printed uv 0.14.0, Python 3.15.3, and
  reuse 6.3.0 on 2026-12-21, and those are the pins.

Risks:

- The `lint`, `test`, `docs`, and `devcontainer` workflows ran on GitHub and
  succeeded on 2026-12-22, for the pull request and for the push to `main`,
  and the `docs` workflow published the site. Only the conclusions of those
  runs were read, not their logs. The `renovate` workflow is the fifth. It
  ran once as a dry run on 2026-12-22 and its job succeeded; that run planned
  seven update branches, and the log was read.
- Three licences apply (see `REUSE.toml`). `README.md` ships in the package
  under CC-BY-4.0, while `license` in `PklProject` names Apache-2.0, the
  licence of the code, because the field takes one identifier.
- A code sample copied out of a documentation page carries that page's
  CC-BY-4.0 licence, not Apache-2.0, unless the person copying relies on a
  separate grant.
- Third-party material quoted in the documentation (an excerpt of the hk
  changelog in `docs/reference/hk-behaviour.md`, and the forge and agent
  tables in the README, which are derived from vendor documentation) was not
  checked for a licence that is compatible with CC-BY-4.0.
- Renovate configuration passes the schema validator. Whether its custom
  managers extract the pins they name was not exercised.
- `locked_verify_provenance` makes an install fail when a runner cannot reach
  the GitHub attestation API. That is the safe direction for a supply chain
  control, and it can stop a pipeline during an outage.
- npm provenance verification is off, because the npm registry in use does not
  serve the attestations API. cspell is the only npm tool, and it is still
  installed from the integrity that its sub-lock records.

Constraints:

- ShellSpec stays outside mise, because no ShellSpec release could be confirmed
  or fetched from this environment.
- Markdown prose is wrapped at 80 characters by rumdl, and an inline code span
  longer than the line is moved to a fenced block.

## Not proven

- That mise inside the container verifies the pinned release, or that `mise
  install` completes inside it. The `devcontainer` job built the image and
  succeeded, but no container was started from it.
- That the `renovate` workflow runs. The other four did, and their `test` job,
  including the `mise run test:gates` step, succeeded on a GitHub runner.
- That `rumdl`, `ryl`, and `betterleaks` are the latest releases. The versions
  are the ones that `golang-lambda` pins, and no reliable source for a newer
  one was reachable.
- That `reuse-annotate` is cheap. It starts one or two `reuse` processes for
  each staged file, and about 21 seconds passed for twenty new files while the
  test suite was also running (the final review, 2026-12-21, not repeated
  here).
- The year of a file in a shallow clone. `git log` then reports the graft
  commit, so the header can carry the year of the clone and not of the commit
  that added the file. Reasoned from the code, never run.
- That Renovate watches every pin. The first dry run on 2026-12-22 showed the
  built-in mise manager and the annotated custom manager both reading the same
  pin, and package rules now turn the built-in manager off for those tools. The
  second dry run showed the rules worked. Managers for the hk URLs,
  `min_version`, the ShellSpec pair, and the editor extensions were added after
  it and have not been run by Renovate. Two Microsoft extensions, the lock
  files, and the version of mise named in this page's first step have no
  manager. The `reuse` annotation in `mise.toml` does not match the custom
  regex because its value is a table, and the built-in mise manager reads it.
- That the development container sets its user as intended. The value
  `"${USER}"` in `.devcontainer/devcontainer.json` is not a Dev Container
  variable form (`${localEnv:USER}` is), so it is probably taken literally.
  Unverified, because no container was built.
- That the workflows and the container install with `--locked`. This page tells
  people to run `mise install --locked`, and the workflow and the
  `postCreateCommand` do not pass the flag. Whether `jdx/mise-action` locks by
  itself is unconfirmed.
