#!/usr/bin/env bash
# [MISE] description="Lint the checks a pull request must pass: Pkl and shell, YAML, workflows, licences, and pins"
# [MISE] depends=[
# [MISE]   "check",
# [MISE]   "lint:yaml",
# [MISE]   "lint:workflows",
# [MISE]   "lint:reuse",
# [MISE]   "lint:pins",
# [MISE] ]
#
# The body is empty on purpose: everything this task does is in its
# dependencies. The `lint` job of the lint workflow runs it, and that job is
# a required status check. The secret scan is the other mandatory gate and is
# run by the security workflow, so it has its own status check.
set -euo pipefail
