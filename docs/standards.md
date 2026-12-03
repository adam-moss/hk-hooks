---
title: Standards
subtitle: OWASP and NIST SSDF controls that hk-hooks meets, with evidence
description: The OWASP and NIST SSDF controls that the hk-hooks package meets, each tied to a test or a source file, and the controls that are not claimed.
owner: Adam Moss
diataxis_type: reference
---

# Standards

This document lists the controls that the package meets, and the file that shows each one. A control appears only when a test or a source file shows it. No wider compliance is claimed. In particular, no claim is made against CIS benchmarks, ISO standards, SOC 2, or HIPAA, and the package has not been audited by a third party.

The list reflects the repository at the time of writing. A control that rests on source review alone, with no test, says so.

## OWASP

| Control | How the package meets it | Evidence |
|---|---|---|
| Injection prevention (OWASP Top 10 2021, A03): pass no untrusted value to a shell as code | The commit message file path is passed to the trailer scripts through an environment variable and expanded inside double quotes, so the path never passes through the shell parser. | `src/Trailers.pkl` (the `env` entry and `argument`). `spec/trailers_spec.sh`, test "runs under sh -o errexit -c with a hostile message file path and injects nothing". `docs/hk-behaviour.md`, section "Passing the message file path to a step safely", with real hk output. |
| Injection prevention: treat the signing key as data | The key is matched with `grep -F -e` as a fixed string and is never evaluated. Every expansion is quoted. | `src/scripts/add-ssh-signing-key.sh` and `src/scripts/remove-ssh-signing-key.sh`. `spec/ssh_spec.sh`, tests "treats a key with shell metacharacters as data" and "treats a loaded key with shell metacharacters as data". |
| Injection prevention: no template injection into step commands | `Script.load` fails evaluation when a script holds `{{` or `{%`, which hk would render as a template. | `src/Script.pkl`. `tests/pkl/Script.test.pkl`. `spec/trailers_spec.sh` and `spec/ssh_spec.sh`, tests "holds no template marker". |
| Safe failure on bad input | The trailer scripts refuse a message file that is not a regular file, and `add-config-trailer` fails with a message when the repository root holds no `hk.pkl`. All scripts run with `set -eu`. | `src/scripts/*.sh`. `spec/trailers_spec.sh`, tests "fails on a message file that does not exist" and "fails with a clear message when hk.pkl is missing at the repository root". |
| Detection accuracy: match options by whole argument, not by substring (not an injection control) | The blocking scripts compare whole arguments of the owning git command, so a message or a remote name that holds an option text is not read as an option. | `src/scripts/block-no-verify.sh`, `src/scripts/block-skip-ci-push.sh`. `spec/community_health_spec.sh`, tests such as "allows a message that merely contains --no-verify" and "allows a remote named skip.ci-mirror". |
| Static analysis of shell code | `shellcheck` runs on every shell file. | `mise.toml`, task `check`. |

## Source review, not tested

These two properties were checked by reading `src/scripts/`, and no test asserts them. They are not claimed as met controls.

- No network access. The scripts contain no network client, and a search for `curl` and `wget` found none. The only external commands are `git`, `hk config get`, `ssh-add`, a SHA-256 tool, and utilities that Linux and macOS provide. Not all of those are strictly POSIX: `grep -r --include` and `ps -ww` are not.
- Writes limited to what is needed. The trailer scripts write only the commit message file, the signing key scripts change only the state of `ssh-agent`, and the blocking scripts write nothing.

## NIST SSDF

The practice identifiers are those of NIST SP 800-218, Secure Software Development Framework version 1.1. Only the practices below are claimed, and each is claimed for the scope that the evidence covers.

| Practice | How the package meets it | Evidence |
|---|---|---|
| PO.3 Implement supporting toolchains (partially met) | `pkl`, `hk`, and `shellcheck` are declared with pinned versions in one file, and tasks run through it. ShellSpec is not pinned in `mise.toml`. It is supplied from a checkout of a recorded tag, as the comment in `mise.toml` explains. | `mise.toml`. |
| PW.5 Create source code by adhering to secure coding practices | Expansions are quoted, untrusted values are treated as data, and scripts run with `set -eu`. | `src/scripts/add-ssh-signing-key.sh`, `src/scripts/remove-ssh-signing-key.sh`, `src/scripts/add-config-trailer.sh`, `src/scripts/add-skipped-trailer.sh`, and `src/Trailers.pkl`. The matching tests are named in the OWASP table. |
| PW.7 "Review and/or Analyze Human-Readable Code to Identify Vulnerabilities and Verify Compliance with Security Requirements" (partially met) | The scripts are plain text in the repository and are inlined, unencoded, into the command that hk prints, so a person can read what runs. `shellcheck` analyses them. | `src/scripts/`, `docs/decisions/0001-inline-scripts.md`, `mise.toml` task `check`. Independent human review by someone other than the author is not evidenced here. |
| PW.8 Test executable code (functional testing only) | The Pkl tests and ShellSpec tests are mainly functional tests, run under `sh`, `bash`, and `zsh`, and an end-to-end spec runs real git and real hk 2.15.0 against the built package. Injection is covered by specific tests only: the hostile message file path test in `spec/trailers_spec.sh`, the shell metacharacter tests in `spec/ssh_spec.sh`, and the template marker guard test in `tests/pkl/Script.test.pkl`. No fuzzing, penetration testing, or dynamic security testing is claimed. | `tests/pkl/`, `spec/`, `spec/e2e_spec.sh`, `mise.toml` tasks `test:pkl` and `test:shell`. |
| Recorded licence (a design commitment, not a numbered SSDF practice) | The licence is Apache-2.0 and is recorded in three places. | `LICENSE`, `NOTICE`, and `license` in `PklProject`. |

## Controls not claimed

- PS.2 (a mechanism to verify the integrity of a release). `pkl project package` writes SHA-256 checksum files, but whether hk 2.15.0 verifies a downloaded ZIP against the published checksum is not proven (`docs/hk-behaviour.md`), and no release is signed or published.
- Any vulnerability disclosure or response practice (RV).
- Any supply-chain attestation, software bill of materials, or signed provenance.
- Any claim that the package is free of vulnerabilities. The blocking hooks can be bypassed (see the README), and the package has had no security audit.
