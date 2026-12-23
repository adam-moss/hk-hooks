---
title: Release workflow
subtitle: How a merge to main becomes a versioned release, and what the owner sets up
description: Reference for the release workflow of repo-policy-pack, covering the release pull request, the version rules, the package assets, the GitHub App it needs, and what is not yet proven.
owner: Adam Moss
diataxis_type: reference
icon: lucide/tag
---

# Release workflow

The `release` workflow, in `.github/workflows/release.yml`, turns Conventional
Commits on `main` into a version bump, a tag, a GitHub release, and an attached
package. It uses [release-please][release-please], configured in
`release-please-config.json` and `.release-please-manifest.json`.

## Flow

The `main` ruleset requires a pull request and signed commits and has no bypass
for automation, so the workflow never pushes to `main`. It opens a release pull
request, and a person merges it.

```mermaid
flowchart TD
    mergeToMain["Pull request merged to main"] --> releasePleaseRuns["release-please runs"]
    releasePleaseRuns --> releasePrOpen["Release pull request opened or updated"]
    releasePrOpen --> ownerMerges["Owner merges the release pull request"]
    ownerMerges --> tagAndRelease["Tag vX.Y.Z and GitHub release created"]
    tagAndRelease --> packageJob["package job builds and attaches the package"]
```

A merge to `main` starts release-please. It keeps one release pull request
open, which raises the version in `PklProject` from the commits since the last
release. Merging that pull request creates the tag and the release, and the
`package` job then builds the package at the tag and uploads its four files.

## Version rules

| Commit                              | Effect while the version is below 1.0.0 | Effect from 1.0.0 |
| ----------------------------------- | --------------------------------------- | ----------------- |
| `fix:`                              | Patch                                   | Patch             |
| `feat:`                             | Minor                                   | Minor             |
| `!` or a `BREAKING CHANGE:` footer  | Minor                                   | Major             |

Other types, such as `docs:` and `chore:`, do not raise the version.

To choose a version, merge a commit whose body holds `Release-As: 1.0.0`. The
release pull request then proposes that version. This is how the first release
is set to 1.0.0, when the owner decides to cut it. Check that the line reached
the body of the squash commit on `main`, because GitHub builds that body from
the pull request settings.

## What is versioned

| File                            | Version                                                   |
| ------------------------------- | --------------------------------------------------------- |
| `PklProject`                    | `version`, on the line marked `x-release-please-version`. |
| `.release-please-manifest.json` | The last released version, which release-please writes.   |

`baseUri` and `packageZipUrl` in `PklProject` read the version, so they follow
it. The README examples write `<version>` in each import, because
release-please replaces only the first version on an annotated line, and a
package URI holds two. The replacement was tested with release-please's own
updater on a sample import line, and only the first version changed.

## Package assets

The `package` job runs `mise run package` and uploads the files it writes to
the release.

| File                                | Content                                   |
| ----------------------------------- | ----------------------------------------- |
| `repo-policy-pack@X.Y.Z.zip`        | The package, with the contents of `src/`. |
| `repo-policy-pack@X.Y.Z.zip.sha256` | The checksum of the ZIP.                  |
| `repo-policy-pack@X.Y.Z`            | The package metadata that hk reads.       |
| `repo-policy-pack@X.Y.Z.sha256`     | The checksum of the metadata.             |

The names were produced by `pkl project package` on 2026-12-23 for version
0.2.0, and the package URI in the metadata was
`package://github.com/adam-moss/repo-policy-pack/releases/download/v0.2.0/repo-policy-pack@0.2.0`.
That build passed the publish check, which holds before the release exists. The
workflow skips the check, because the release exists when it runs.

## What the owner sets up

The proxy of the agent session blocks these changes, so the owner makes them.

1. Create a GitHub App with the repository permissions Contents (write), Issues
   (write), and Pull requests (write), and install it on this repository.
2. Add the repository variable `RELEASE_APP_CLIENT_ID` and the repository secret
   `RELEASE_APP_PRIVATE_KEY`.
3. Add the App as a bypass actor on the `release tags` ruleset, which restricts
   the creation of `v*` tags to the admin role.

The workflow uses an App token and not the default token, because a pull
request opened with the default token does not start the required checks, and
the release pull request could not be merged.

## Not proven

- No run has happened. Nothing shows that release-please opens a pull request
  that passes the `lint` and test checks, or that GitHub marks its commits as
  verified under the signed commits rule.
- Whether the `main` ruleset accepts the release pull request without a change
  is not known. The squash-only rule applies to it like any other.
- No tag exists, so the first release pull request lists every commit in the
  history, and its notes can be long.
- The upload of the four files, and the resolution of the released package by
  hk, are untested. The package build was tested locally.

## Assumptions, risks, and constraints

### Assumptions

- Commits reach `main` through squashed pull requests whose titles are
  Conventional Commits, so the title becomes the commit subject.
- The release tag is `v` followed by the version, with no component prefix.

### Risks

- A pull request title that is not a Conventional Commit is ignored by
  release-please, so its change does not raise the version.
- The App private key is a long-lived credential. Rotate it by creating a new
  key in the App settings and replacing the secret.

### Constraints

- A workflow must not push to `main`, because the `main` ruleset has no bypass
  for automation.
- A released package is immutable, so a mistake needs a new version.

[release-please]: https://github.com/googleapis/release-please
