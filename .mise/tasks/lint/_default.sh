#!/usr/bin/env bash
# [MISE] description="Lint all code"
# [MISE] depends=[
# [MISE]   "lint:mandatory",
# [MISE]   "lint:optional",
# [MISE]   "lint:secrets",
# [MISE] ]
#
# The body is empty on purpose: everything this task does is in its
# dependencies. It exists as a file so that every gate is found in the same
# place. The CI jobs run the parts separately: `lint:mandatory` and
# `lint:optional` in the lint workflow, and `lint:secrets` in the security
# workflow. Locally this runs all of them.
set -euo pipefail
