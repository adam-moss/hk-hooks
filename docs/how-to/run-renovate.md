---
title: Run Renovate
subtitle: Set up the scheduled Renovate workflow and make its first run a dry run
description: Create the GitHub App that the renovate workflow signs in as, store its credentials, and run Renovate first without changing anything.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/refresh-cw
---

# Run Renovate

This guide sets up the `renovate` workflow, which runs Renovate inside this
repository and proposes updates to every pin that `renovate.json` describes.
Nothing here uses the hosted Renovate app.

## What the workflow does

The workflow in `.github/workflows/renovate.yml` runs on weekdays at 05:17
Coordinated Universal Time, and on demand from the Actions tab. Each run does
two things:

1. It exchanges the credentials of a GitHub App for a token that lives for the
   job and covers this repository only.
2. It runs Renovate with that token. Renovate reads `renovate.json` from the
   default branch, and opens or updates one pull request for each update.

The job has no checkout and `permissions: {}`, so the job's own token can do
nothing. All writing happens with the App's token.

The Renovate release is pinned in the workflow as `renovate-version`, because
the action's own default is a major version number that moves. Renovate's
built-in github-actions manager reads that input as the image
`ghcr.io/renovatebot/renovate` and proposes new releases of it. A package rule
in `renovate.json` stops it pinning that tag to a digest, because an input
cannot hold one. The first dry run showed that a custom manager for the same
line would only have produced a second, conflicting update.

## What Renovate watches and how it groups updates

Renovate reads every pin that `lint:pins` counts, apart from two extensions
noted below. Updates that must change together share one pull request, and a
new major release of a grouped dependency opens its own pull request.

| Group                | Covers                                                                                   |
| -------------------- | ---------------------------------------------------------------------------------------- |
| `hk release`         | The hk pin in `mise.toml` and every hk package URL in `src`, `spec`, and the README      |
| `mise release`       | `min_version` in `mise.toml`, `MISE_TAG` in the Dockerfile, and the workflows' `version` |
| `mise tools`         | The other tools in `mise.toml`                                                           |
| `github actions`     | Every action in the workflows except the two in the `renovate` group                     |
| `renovate`           | The Renovate action and the Renovate release the workflow runs                           |
| `devcontainer image` | The Dockerfile's images and its packages                                                 |
| `editor extensions`  | The eight extensions in `devcontainer.json` that Open VSX serves accurately              |

Two pins have a pull request of their own. The ShellSpec tag and the commit it
names in `test.yml` are raised together, and the runner label is raised as a
major release when GitHub offers a newer one.

Renovate does not write these, so a person completes the pull request:

- `mise.lock` and the files under `.mise/locks`. Run `mise run lock`.
- The cache file name that the end-to-end spec records for the hk package URL.
- The two Microsoft extensions, `ms-vscode-remote.remote-containers` and
  `ms-azuretools.vscode-containers`. Open VSX does not carry the first and holds
  an older release of the second than the pin, so Renovate would never see an
  update.

## Before you start

- `renovate.json` is on the default branch. Renovate reads it from there, so
  nothing runs until the change that added the workflow has merged.
- You can create a GitHub App on your account and change this repository's
  settings.

## Create the GitHub app

1. In your account settings, open Developer settings, then GitHub Apps, and
   choose New GitHub App.
2. Name it, and give it any homepage address. Turn webhooks off.
3. Set the repository permissions in the table below. Set no other permission.
4. Allow the App to be installed on your account only.
5. Create the App, then note its Client ID from the App's settings page.
6. Generate a private key, which downloads a file in PEM format.
7. Install the App on this repository only.

| Permission        | Access         | Why Renovate needs it                             |
| ----------------- | -------------- | ------------------------------------------------- |
| Administration    | Read           | Read branch protection                            |
| Checks            | Read and write | Read and write status checks                      |
| Commit statuses   | Read and write | Read and write statuses on its pull requests      |
| Contents          | Read and write | Read the repository and create branches           |
| Dependabot alerts | Read           | Open pull requests that fix known vulnerabilities |
| Issues            | Read and write | Create the Dependency Dashboard issue             |
| Metadata          | Read           | Required of every App                             |
| Pull requests     | Read and write | Open and update its pull requests                 |
| Workflows         | Read and write | Update the workflow files that it pins            |

[Renovate documents these permissions][renovate-app] for a self-hosted App. The
workflow asks for exactly this set, so a permission missing from the App makes
the token step fail.

## Store the credentials

In the repository settings, under Secrets and variables, then Actions:

| Kind     | Name                       | Value                                       |
| -------- | -------------------------- | ------------------------------------------- |
| Variable | `RENOVATE_APP_CLIENT_ID`   | The Client ID of the App                    |
| Secret   | `RENOVATE_APP_PRIVATE_KEY` | The whole contents of the private key file  |
| Variable | `RENOVATE_DRY_RUN`         | `full`, until the dry run has been reviewed |

Delete the downloaded key file once the secret holds it. Setting
`RENOVATE_DRY_RUN` to `full` before anything else keeps scheduled runs from
changing the repository until you have read a dry run.

## Make the first run a dry run

1. In the Actions tab, open the `renovate` workflow and choose Run workflow.
   Leave the dry run box ticked.
2. Read the job log, which a dry run writes at debug level. Check that
   Renovate extracted the pins in `mise.toml`, the workflows, and the container
   files, and that it reports no authentication or configuration error.
3. Fix anything it reports in `renovate.json`, then run it again.

[Renovate documents][renovate-dry-run] a full dry run as logging what it would
do instead of creating, updating, or deleting branches and pull requests.

## Go live

Delete the `RENOVATE_DRY_RUN` variable, then wait for the next scheduled run or
run the workflow with the dry run box unticked. Renovate opens at most five
pull requests at once, as `renovate.json` sets.

Expect some of them to fail on purpose. A pull request that raises the hk pin
or a tool in `mise.lock` fails `mise run lint:pins` or a test until a person
completes the second record that Renovate does not write, and `renovate.json`
says so. Finish those on the pull request's branch before merging.

Renovate makes its commits through the GitHub API, because the workflow sets
`RENOVATE_PLATFORM_COMMIT` to `enabled`. [Renovate documents][renovate-commit]
that this lets GitHub sign commits for an App, and that GitHub then chooses the
commit author.

## Pause, change, or rotate

- To pause, disable the workflow in the Actions tab, or set `RENOVATE_DRY_RUN`
  to `full`.
- To change the schedule, edit the `cron` line in the workflow. Keep the minute
  off the hour.
- To rotate the key, generate a new private key in the App's settings, replace
  the secret, then delete the old key from the App.

## Assumptions

- The repository stays public, and the account owns it, so the App is installed
  on the account and not on an organisation.
- The menu names above for creating an App and storing secrets are written from
  knowledge of GitHub's interface and were not checked against a current page.
  If a name differs, follow the linked Renovate page.

## Risks

- A defect in the workflow, in the permissions of the App, or in the
  configuration appears on a run. That is why the first run is a dry run. Two
  dry runs have succeeded; a live run has not happened.
- The private key is a secret that can write to this repository's contents and
  workflows. The workflow keeps it out of any step except the one that
  exchanges it for a token, and both actions that handle it are pinned by
  commit.
- Renovate's commits may not carry a sign-off line. No gate in this repository
  checks for one.
- `mise.lock`, the lock files under `.mise/locks`, and the end-to-end spec's
  cache file name are not written by Renovate, so those updates need a person,
  as described above.
- The Open VSX data for an extension can lag the Microsoft marketplace, which is
  what the development container installs from. A version that Renovate
  proposes may not exist there yet.

## Constraints

- No credential enters the repository.
- Every action is pinned by commit, and the Renovate release is pinned by
  version, as the rest of the repository is.
- The workflow cannot be tested before it merges. The local checks prove that
  it passes the workflow linters, and no more. The first dry run showed how
  Renovate reads the pins; a second dry run is needed to show that the package
  rules in `renovate.json` take effect.

## Not proven

- That the workflow runs, that the token step accepts these permission names
  with the App as created, and that Renovate extracts every pin and opens pull
  requests.
- That the commits Renovate makes show as verified on GitHub.
- That the package rules in `renovate.json` remove the duplicate branches for
  Renovate and rumdl. The second dry run showed they did.
- That the new managers extract every hk URL, `min_version`, the ShellSpec pair,
  and the eight extensions, and that the groups form. The patterns were run
  against the files with a regular expression engine and matched 24 hk URLs, one
  `min_version`, one ShellSpec pair, and ten extensions, two of which a package
  rule turns off. `renovate-config-validator --strict` from Renovate 45.49.2
  accepted the file on 2026-12-22, after it rejected an earlier pattern that
  used a lookahead. Renovate has not run the managers, so a dry run is the
  test.
- That the custom datasource for Open VSX returns the versions of an extension.
  The JSONata template was not run, and no extension has been proposed.
- That Renovate rewrites both numbers in an hk URL, and both the tag and the
  commit of the ShellSpec pair, from one update.

[renovate-app]: https://docs.renovatebot.com/modules/platform/github/
[renovate-commit]: https://docs.renovatebot.com/configuration-options/
[renovate-dry-run]: https://docs.renovatebot.com/self-hosted-configuration/
