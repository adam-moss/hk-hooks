# shellcheck shell=sh

# Shared helpers for every spec. Loaded through --require in .shellspec.
# shellcheck source=spec/support/new_repo.sh
. "${SHELLSPEC_PROJECT_ROOT:?}/spec/support/new_repo.sh"
# shellcheck source=spec/support/pkl_step.sh
. "${SHELLSPEC_PROJECT_ROOT:?}/spec/support/pkl_step.sh"
