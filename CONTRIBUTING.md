# Contributing

Thank you for considering a contribution to this project. This document
explains how to set up your environment, make changes, and submit them for
review. The [code of conduct](CODE_OF_CONDUCT.md) applies to every space this
project uses.

## Prerequisites

- [mise][mise] 2026.12.14 or newer, for tool and task management. The floor is
  declared as `min_version` in `mise.toml`; an older mise cannot read the tool
  lockfile and refuses to run rather than installing unpinned versions.
- ShellSpec 0.28.1, which is not a mise tool here. The
  [development guide][development] says where to get it and which variable
  names it.

## Getting started

```sh
# Install the pinned toolchain
mise install --locked

# Run every gate over the repository
mise run lint

# Run the Pkl tests, the ShellSpec suite, and the tests of the gates
mise run test
```

The [development guide][development] explains each gate, the tests, and the
development container in `.devcontainer/`, which runs as a non-root user with
every Linux capability dropped.

## Making changes

1. Fork this repository, then create a branch in your fork named
   `<type>/<short-description>`, such as `fix/trailer-empty-message` or
   `docs/migration-example`. Nobody outside the maintainer group can push a
   branch here, so the fork is the path for everyone else.
2. Make your changes, with a test for any behaviour you change. A hook script
   has a ShellSpec example under `spec/`, run under `sh`, `bash`, and `zsh`.
3. Run `mise run lint` and `mise run test`.
4. Commit your changes, following the rules below.

## Commit messages

Every commit follows [Conventional Commits][conventional]:

```text
<type>(<scope>): <description>

[optional body]

[optional footer(s)]
```

The type matters, because tooling chooses version numbers from it: `fix` is a
patch change, `feat` is a minor change, and a `!` after the type, with a
`BREAKING CHANGE:` footer, marks a breaking change.

Every commit carries a `Signed-off-by` trailer (`git commit --signoff`), which
is a [Developer Certificate of Origin][dco] sign-off: by adding it you state
that you wrote the contribution, or otherwise have the right to submit it under
this project's licence. The address in the trailer is published permanently in
the commit message, so use a no-reply address if you do not want yours public.

The branch rule for `main` also requires commits to be signed, so a commit that
GitHub cannot verify blocks the pull request.

## Documentation

- Pages live under `docs/` in the directory for their kind (`tutorials`,
  `how-to`, `reference`, or `explanation`) and carry the front matter that
  `mise run lint:front-matter` checks.
- Prose is British English, with the Oxford comma, and Markdown is wrapped at
  80 characters. `mise run lint:markdown`, `lint:spelling`, and
  `lint:punctuation` check this.
- State each fact once. Link to the page that holds a fact rather than copying
  its table into another page.

## Pull requests

- All changes to `main` go through a pull request; nothing is pushed to it
  directly, and it is merged by squash.
- The title must follow the Conventional Commits format, because it becomes the
  squash commit's subject.
- Fill in `.github/PULL_REQUEST_TEMPLATE.md`.
- The `lint` and `test` checks must pass. The `security` workflow scans for
  secrets and `style` checks prose; see the [development guide][development]
  for which checks are required and which are advisory.

## Reporting issues

Use one of the [issue forms][issues]. For a security problem, do not open an
issue; follow the [security policy](.github/SECURITY.md).

When reporting a bug, please include the versions of this package, hk, Pkl, and
git, the operating system and shell, and the smallest `hk.pkl` that reproduces
the problem.

[conventional]: https://www.conventionalcommits.org/en/v1.0.0/
[dco]: https://developercertificate.org/
[development]: docs/how-to/development.md
[issues]: https://github.com/adam-moss/repo-policy-pack/issues/new/choose
[mise]: https://mise.jdx.dev/
