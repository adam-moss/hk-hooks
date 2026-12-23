# Security policy

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through GitHub, from the **Security** tab of this
repository: choose **Report a vulnerability** to open a draft advisory that
only the maintainers can see. If that option is not offered to you, contact a
maintainer named in [.github/CODEOWNERS](CODEOWNERS) directly and say that the
report is a security one.

Please include what you were doing, what happened, and anything that would help
reproduce it. The step involved, the `hk.pkl` that configures it, and the git
command you ran are usually enough.

## What this repository is

This is a [Pkl](https://pkl-lang.org) package of shell scripts that the
[hk](https://hk.jdx.dev) git hook manager runs on a developer's machine. It
runs no service. Two kinds of problem are in scope, and they are worth telling
apart in a report.

- **A defect in a hook script.** A script that runs a command built from a
  branch name, a commit message, a trailer, a remote URL, or a configuration
  value, a script that writes outside the repository, or one that leaks a
  credential into a log or a trailer. These run on every machine that uses the
  package.
- **A defect in the supply chain.** The pinned tool versions, the lock files,
  the GitHub Actions this repository runs, and the release package that
  consumers import.

## What is not a vulnerability here

- A hook that a person can skip. Hooks are advisory: `git commit --no-verify`,
  removing the hooks, and a hand-typed `Hooks-Config` trailer all bypass them,
  and the README says so. A server-side check is the control that cannot be
  skipped.
- A finding that requires an attacker to already control the machine that runs
  the hooks.
- A weakness in a tool that this package does not reach. Say so if you are
  unsure; a report that turns out to be unreachable is still worth making.

## Supported versions

Until the first release, the tip of the default branch is what is supported.
After it, the latest release is. There are no release branches: a consumer
that wants a fix raises the version in the import of the package.
