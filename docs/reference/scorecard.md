---
title: Scorecard workflow
subtitle: What the OpenSSF Scorecard workflow runs, with which permissions, and what it proves
description: Reference for the scorecard workflow of repo-policy-pack, covering its triggers, permissions, pinned actions, outputs, and the limits of what a run shows.
owner: Adam Moss
diataxis_type: reference
icon: lucide/shield-check
---

# Scorecard workflow

The `scorecard` workflow runs [OpenSSF Scorecard][scorecard-action] against this
repository. Scorecard scores a repository on supply chain practices, such as
pinned dependencies, token permissions, and branch protection. The workflow is
`.github/workflows/scorecard.yml`.

## What it does

| Property       | Value                                                                                     |
| -------------- | ----------------------------------------------------------------------------------------- |
| Triggers       | A push to `main`, and a weekly schedule on Tuesday at 04:41 UTC                           |
| Runner         | `ubuntu-24.04`, written literally, because publishing needs a GitHub-hosted Ubuntu runner |
| Outputs        | A SARIF file, kept as an artifact for five days and uploaded to code scanning             |
| Published      | The result goes to the Scorecard service, with `publish_results: true`                    |
| Workflow level | `permissions: {}`                                                                         |

The job holds these permissions, and no others.

| Permission               | Reason                                                     |
| ------------------------ | ---------------------------------------------------------- |
| `security-events: write` | Code scanning accepts the SARIF file only with it.         |
| `id-token: write`        | Publishing the result signs it with the workflow identity. |
| `contents: read`         | Scorecard reads the repository.                            |
| `issues: read`           | A check reads issues.                                      |
| `pull-requests: read`    | A check reads pull requests.                               |
| `checks: read`           | A check reads check runs.                                  |

## Pinned actions

| Action                                  | Release | Note                                                         |
| --------------------------------------- | ------- | ------------------------------------------------------------ |
| `ossf/scorecard-action`                 | v2.6.0  | Pinned to the commit that the tag points at.                 |
| `actions/checkout`                      | v7.0.1  | The pin that the other workflows use.                        |
| `actions/upload-artifact`               | v7.0.2  |                                                              |
| `github/codeql-action/upload-sarif`     | v4.39.7 | The tag is annotated, so the pin is the commit it points at. |

`lint:pins` requires every action to be pinned by full commit, and Renovate
proposes new releases.

## Authentication

The workflow uses the default `GITHUB_TOKEN` and no personal access token. The
Scorecard documentation asks for a fine-grained token only for the classic
branch protection checks, and says the default token can read repository
rules. This repository uses rulesets, not classic branch protection. The
documentation was read from a stored copy dated 2026-11-02, so the first run
decides whether the Branch-Protection check reads the rulesets.

## Limits of a run

- A score shows which practices Scorecard can detect. It does not show that the
  repository is secure.
- The workflow has not run yet at the time of writing, so no score is claimed.
- The publishing rules of Scorecard restrict the workflow: no top-level `env`
  or `defaults`, no containers or services, and only four named actions. A
  change to the workflow can stop publishing, and the run then fails.
- The Scorecard documentation lists forks and the `pull_request` trigger as
  unsupported or experimental, so the workflow does not use them.

## Assumptions, risks, and constraints

### Assumptions

- The repository stays public, because publishing a result needs it.

### Risks

- Publishing makes the result public, including any practice it scores poorly.
- The SARIF upload adds Scorecard alerts to code scanning, which a person must
  triage.

### Constraints

- Only the four actions named above may run in the job.

[scorecard-action]: https://github.com/ossf/scorecard-action
