#!/usr/bin/env bash
# [MISE] description="Lint all code"
# [MISE] depends=[
# [MISE]   "check",
# [MISE]   "lint:markdown",
# [MISE]   "lint:front-matter",
# [MISE]   "lint:punctuation",
# [MISE]   "lint:spelling",
# [MISE]   "lint:yaml",
# [MISE]   "lint:workflows",
# [MISE]   "lint:reuse",
# [MISE]   "lint:secrets",
# [MISE]   "lint:pins",
# [MISE] ]
#
# The body is empty on purpose: everything this task does is in its
# dependencies. It exists as a file so that every gate is found in the same
# place. `check` evaluates every Pkl module and runs shellcheck.
set -euo pipefail
