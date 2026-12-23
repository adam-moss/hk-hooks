#!/usr/bin/env bash
# [MISE] description="Lint the prose and style of the documents: Markdown, front matter, punctuation, and spelling"
# [MISE] depends=[
# [MISE]   "lint:markdown",
# [MISE]   "lint:front-matter",
# [MISE]   "lint:punctuation",
# [MISE]   "lint:spelling",
# [MISE] ]
#
# The body is empty on purpose: everything this task does is in its
# dependencies. The `style` job of the lint workflow runs it, and that job is
# advisory: it reports a prose defect on a pull request without being a
# required status check, so a wording fix never blocks a change to a hook.
set -euo pipefail
