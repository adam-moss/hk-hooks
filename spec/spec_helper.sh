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

# Safety net: fail loudly when an example changes the project repository.
# The snapshot is the current HEAD (or the branch it names) and every ref with
# its object name. It is taken before each spec file and compared after every
# example and after the file, so the first example that changes the project
# repository is named in the failure. The hooks are registered through
# spec_helper_configure, which ShellSpec runs for sh, bash, and zsh alike.
project_snapshot() {
  ps_head=$(command git -C "$SHELLSPEC_PROJECT_ROOT" symbolic-ref -q HEAD 2>/dev/null ||
    command git -C "$SHELLSPEC_PROJECT_ROOT" rev-parse -q --verify HEAD 2>/dev/null || echo none)
  ps_refs=$(command git -C "$SHELLSPEC_PROJECT_ROOT" for-each-ref 2>/dev/null)
  printf 'HEAD %s\n%s\n' "$ps_head" "$ps_refs"
}

project_snapshot_take() {
  PROJECT_SNAPSHOT=$(project_snapshot)
}

project_snapshot_verify() {
  psv_now=$(project_snapshot)
  if [ "$psv_now" != "$PROJECT_SNAPSHOT" ]; then
    echo "spec isolation: the project repository changed during the run" >&2
    echo "before:" >&2
    printf '%s\n' "$PROJECT_SNAPSHOT" >&2
    echo "after:" >&2
    printf '%s\n' "$psv_now" >&2
    return 1
  fi
}

spec_helper_configure() {
  before_all project_snapshot_take
  after_each project_snapshot_verify
  after_all project_snapshot_verify
}
