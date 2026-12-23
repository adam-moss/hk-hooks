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

| Command                   | What it does                                                            |
| ------------------------- | ----------------------------------------------------------------------- |
| `mise run lint`           | Runs `check` and every gate below, and reports each failure             |
| `mise run lint:mandatory` | Runs the gates that a pull request must pass, as the `lint` job does    |
| `mise run lint:optional`  | Runs the prose and style gates, as the advisory `style` job does        |
| `mise run test`           | Runs the Pkl tests, the ShellSpec suite, and the tests of the gates     |
| `mise run test:pkl`       | Runs the Pkl tests                                                      |
| `mise run test:shell`     | Runs the ShellSpec suite under `sh`, `bash`, and `zsh`                  |
| `mise run test:gates`     | Plants a defect for each gate in the spec and requires the gate to fail |
| `mise run package`        | Builds the package locally, skipping the publish check                  |

In a pipeline, use `mise run --continue-on-error`, so that one run reports
every failing gate and not only the first.

`lint` is three groups. `lint:mandatory` is `check`, `lint:yaml`,
`lint:workflows`, `lint:reuse`, and `lint:pins`. `lint:optional` is
`lint:markdown`, `lint:front-matter`, `lint:punctuation`, and `lint:spelling`.
The third group is `lint:secrets` alone. The pipelines run the groups as
separate jobs, so a repository ruleset can require some and leave the others
advisory; see [What runs on a pull request](#what-runs-on-a-pull-request).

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

## Other tasks

| Task                          | What it does                                                                                   |
| ----------------------------- | ---------------------------------------------------------------------------------------------- |
| `security:secrets-history`    | Scans every commit of every ref for secrets, including merge patches and commit messages       |
| `tree:unchanged`              | Fails when a task changed a tracked file, or left a file that the ignore file does not deny    |
| `devcontainer:extensions`     | Compares each editor extension pin with the marketplace; `--write` raises the pins that lag    |

`security:secrets-history` fails on a shallow clone, because a scan of part of
the history passes over every commit it was never given. `tree:unchanged`
compares the working tree with the index, so stage what you meant to change
before running the gates and it reports only what they changed.
`lint:workflows` requires every job that runs a task to end with it.

## What runs on a pull request

| Workflow and job                                                | Status check name                                              | Runs                                                 | Intended as |
| --------------------------------------------------------------- | -------------------------------------------------------------- | ---------------------------------------------------- | ----------- |
| `lint`, job `lint`                                              | `lint`                                                         | `lint:mandatory`                                     | Required    |
| `lint`, job `style`                                             | `style (advisory)`                                             | `lint:optional`                                      | Advisory    |
| `security`, job `secrets`                                       | `secret scanning`                                              | `lint:secrets`                                       | Required    |
| `test`, job `test`                                              | `pkl tests, shellspec under sh, bash, and zsh, and gate tests` | Pkl tests, ShellSpec, and the tests of the gates     | Required    |
| `docs`, job `build`                                             | `the site builds`                                              | `docs:build`                                         | Advisory    |
| `devcontainer`, jobs `extensions` and `build`, on a change only | the two job names                                              | Image build, start, privilege check, and lint inside | Advisory    |

The "Intended as" column is a recommendation. Which checks are required is set
by the repository ruleset, which no workflow can change, so a new check name
becomes required only when someone adds it there.

These run on a schedule, and `scheduled-watchdog` fails when any of them has
not succeeded on `main` within eight days:

| Workflow                    | When           | What it proves                                                          |
| --------------------------- | -------------- | ----------------------------------------------------------------------- |
| `scheduled-secrets`         | Mondays        | No secret in any commit of any ref                                      |
| `scheduled-mise-latest`     | Tuesdays       | The gates pass under the newest mise release, which no other job uses   |
| `devcontainer`              | Mondays        | The container builds, and the extension pins are current                |
| `renovate`                  | Weekdays       | Renovate runs, in the mode that `RENOVATE_DRY_RUN` sets                 |
| `scheduled-watchdog`        | Daily          | Every other scheduled workflow succeeded within eight days              |

A scheduled workflow that has never run on `main` fails the watchdog until it
has. Run each new one once with `workflow_dispatch` after adding it.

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

To build and start it from a terminal as the `devcontainer` workflow does,
install the Dev Containers command line interface with
`MISE_ENV=devcontainer mise install`. It is pinned in `mise.devcontainer.toml`
and locked in `mise.devcontainer.lock`, apart from `mise.toml` so that nobody
who only runs the gates installs it. Then run
`devcontainer up --workspace-folder .`.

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

- That the `security`, `scheduled-secrets`, `scheduled-mise-latest`, and
  `scheduled-watchdog` workflows run on GitHub, and that the secret scan
  works with only betterleaks installed. The gates that they call pass here,
  and the history scan found no secret in the 119 commits of every local ref
  on 2026-12-23, but no workflow has run.
- That the extended `devcontainer` workflow succeeds. No Docker daemon was
  reachable where it was written, so no container was built or started.
  `mise install` inside the container may refuse a configuration that mise does
  not trust, which no earlier run tested.
- That the marketplace query of `devcontainer:extensions` works against the
  real marketplace. The tests ask a local stand-in, which answers the query
  that the task was ported with; the real service was not reached.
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
- That Renovate watches every pin. `SHELLSPEC_COMMIT` in the test workflow and
  the editor extensions have no manager, the `reuse` annotation in `mise.toml`
  does not match the custom regex because its value is a table, and a tool that
  the built-in mise manager also reads may be extracted twice. The first three
  were established by the final review and the third by running the regex. The
  last was confirmed by the first Renovate dry run on 2026-12-22, which planned
  two branches for `rumdl`; a package rule now turns the built-in manager off
  for it, and no dry run has yet shown that the rule works.
- That the development container sets its user as intended. The value
  `"${USER}"` in `.devcontainer/devcontainer.json` is not a Dev Container
  variable form (`${localEnv:USER}` is), so it is probably taken literally.
  Unverified, because no container was built.
- That the workflows and the container install with `--locked`. This page tells
  people to run `mise install --locked`, and the workflow and the
  `postCreateCommand` do not pass the flag. Whether `jdx/mise-action` locks by
  itself is unconfirmed.
