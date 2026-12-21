---
title: Develop hk-hooks
subtitle: Set up the tools, run the gates, and use the development container
description: How to install the pinned tools, run the lint gates and the tests, and open the development container for the hk-hooks repository, with the limits of what was proven.
owner: Adam Moss
diataxis_type: how-to
---

# Develop hk-hooks

This page shows how to set up a working copy, run every check, and use the
development container. The pins and gates follow the pattern of the sibling
`golang-lambda` template, cut down to what a Pkl package with shell scripts
needs.

## Set up

1. Install [mise](https://mise.jdx.dev/) at release 2026.12.14 or later.
   `min_version` in `mise.toml` makes an older mise refuse to read the
   repository, because the lockfile format needs the newer release.
2. Run `mise install --locked`. It installs the thirteen tools that `mise.toml`
   pins, from the checksums and provenance records in `mise.lock`.
3. Supply ShellSpec. It is not a mise tool here. Check out tag 0.28.1, which is
   commit `90e48c950239f3b8a9fdfa3e869592872c77b981`, and set
   `HK_HOOKS_SHELLSPEC` to the `shellspec` executable in that checkout.

## Run the checks

| Command               | What it does                                                           |
| --------------------- | ---------------------------------------------------------------------- |
| `mise run lint`       | Runs `check` and every gate below, and reports each failure            |
| `mise run test`       | Runs the Pkl tests, the ShellSpec suite, and the tests of the gates    |
| `mise run test:pkl`   | Runs the Pkl tests                                                     |
| `mise run test:shell` | Runs the ShellSpec suite under `sh`, `bash`, and `zsh`                 |
| `mise run test:gates` | Plants the defect each gate exists to catch and requires it to fail    |
| `mise run package`    | Builds the package locally, skipping the publish check                 |

In a pipeline, use `mise run --continue-on-error lint`, so that one run reports
every failing gate and not only the first.

## The gates

Each gate prints how many units it examined, and each proves that it can fail
before its pass is believed. `tests/gates/gates_spec.sh` goes further: it copies
the tree to a scratch repository, plants one defect per gate, and requires the
gate to fail with the expected message.

| Gate                 | What it checks                                                                                          |
| -------------------- | ------------------------------------------------------------------------------------------------------- |
| `check`              | Every Pkl module evaluates, and shellcheck accepts every shell file                                     |
| `lint:markdown`      | rumdl accepts every Markdown file, and its opt-in rules are shown to be in force                        |
| `lint:front-matter`  | Every Markdown file carries title, subtitle, description, owner, and diataxis_type                      |
| `lint:punctuation`   | No Unicode dash, quote, ellipsis, arrow, or non-breaking space, no ruled divider, and paired regions    |
| `lint:spelling`      | cspell accepts British spelling, its dictionaries exist, and every project word is used                 |
| `lint:yaml`          | ryl accepts every YAML file and refuses one with no document start                                      |
| `lint:workflows`     | zizmor and arbitre accept every workflow and each refuses a planted defect                              |
| `lint:reuse`         | reuse reports the tree compliant, reports a planted uncovered file, and examined every file git lists   |
| `lint:secrets`       | betterleaks finds no secret in the tracked files and reports every planted credential                   |
| `lint:pins`          | Tools, actions, and images are pinned exactly, and the pins that must agree do agree                    |

`lint:pins` also holds every hk package URL in `src`, `spec`, `tests`, and
`README.md` to the hk release that `mise.toml` pins. Raising the hk pin is
therefore a change in many files, and the end-to-end spec carries a second
record: the cache file name that hk derives from the package URL. The new name
must be read from the cache that hk itself writes, as
`docs/hk-behaviour.md` shows for 2.18.0, and never only computed.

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

- The development container and the three workflows were written and linted but
  never built or run. A defect in either appears only on the first real run.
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

- That the container image builds, that mise inside it verifies the pinned
  release, or that `mise install` completes inside it.
- That the workflows pass on a GitHub runner.
- That `rumdl`, `ryl`, and `betterleaks` are the latest releases. The versions
  are the ones that `golang-lambda` pins, and no reliable source for a newer
  one was reachable.
