# shellcheck shell=sh

# Shared helpers for every spec. Loaded through --require in .shellspec.
# shellcheck source=spec/support/new_repo.sh
. "${SHELLSPEC_PROJECT_ROOT:?}/spec/support/new_repo.sh"
# shellcheck source=spec/support/pkl_step.sh
. "${SHELLSPEC_PROJECT_ROOT:?}/spec/support/pkl_step.sh"

# Every spec reads no global or system git configuration, so the owner's own
# settings (signing, hooks, aliases, default branch) cannot change a result.
# Each throwaway repository sets its own identity.
GIT_CONFIG_GLOBAL=/dev/null
GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
