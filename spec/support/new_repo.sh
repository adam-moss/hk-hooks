# shellcheck shell=sh

# new_repo: create a throwaway git repository with a fixed identity in a
# temporary directory and print its path.
new_repo() {
  nr_dir=$(mktemp -d) || return 1
  git -C "$nr_dir" init --quiet || return 1
  git -C "$nr_dir" config user.name 'repo-policy-pack test' || return 1
  git -C "$nr_dir" config user.email 'repo-policy-pack-test@example.invalid' || return 1
  git -C "$nr_dir" config commit.gpgsign false || return 1
  printf '%s\n' "$nr_dir"
}

# run_hook <script> <args...>: execute the script with the shell that runs the
# spec (not the script's shebang). ShellSpec exports the running shell as
# SHELLSPEC_SHELL, taken from the --shell option.
run_hook() {
  "${SHELLSPEC_SHELL:?SHELLSPEC_SHELL is not set}" "$@"
}

# ---- project repository protection ---------------------------------------
#
# `git -C ""` is a no-op, so a helper of the form `git -C "$REPO" "$@"` runs
# against the current directory, which is the PROJECT repository, whenever
# $REPO is empty or unset at call time. The functions below make that fail
# closed. They are loaded for every spec through spec_helper.sh.

# scratch_physical <dir>: print the physical path of an existing directory.
scratch_physical() {
  (cd "$1" 2>/dev/null && pwd -P)
}

# project_path <path>: succeed when the path is, or is inside, the project
# repository (the directory that holds .shellspec).
project_path() {
  pp_root=${SHELLSPEC_PROJECT_ROOT:?}
  pp_phys=$(scratch_physical "$pp_root") || pp_phys=$pp_root
  pp_path=$1
  case $pp_path in
    /*) ;;
    *) pp_path=$PWD/$pp_path ;;
  esac
  pp_real=$(scratch_physical "$pp_path") || pp_real=$pp_path
  case $pp_path in "$pp_root" | "$pp_root"/* | "$pp_phys" | "$pp_phys"/*) return 0 ;; esac
  case $pp_real in "$pp_phys" | "$pp_phys"/*) return 0 ;; esac
  return 1
}

# require_scratch_repo <path>: abort the running example with a clear message
# unless the path names a directory with a .git entry that is not the project
# repository. An empty path is the case that matters: git -C "" would act on
# the project repository.
require_scratch_repo() {
  if [ -z "${1:-}" ]; then
    echo "spec isolation: the scratch repository variable is empty or unset; refusing to run git in the project repository" >&2
    exit 1
  fi
  if [ ! -d "$1" ] || [ ! -e "$1/.git" ]; then
    echo "spec isolation: '$1' is not a directory with a .git entry; refusing to run git" >&2
    exit 1
  fi
  if project_path "$1"; then
    echo "spec isolation: '$1' is inside the project repository; refusing to run git" >&2
    exit 1
  fi
}

# git: a guard around the real git for every spec. It refuses -C with an empty
# path or a path inside the project repository, and refuses a history or
# configuration changing subcommand that has no -C while the current directory
# is inside the project repository. Everything else passes through unchanged.
# Hooks and other child processes use the real git, since a function is not
# inherited by them.
git() {
  git_guard "$@" || exit 1
  command git "$@"
}

# git_guard <git args>: the checks for the git function.
git_guard() {
  gg_seen_dir=0
  while [ $# -gt 0 ]; do
    case $1 in
      -C)
        shift
        [ $# -gt 0 ] || return 0
        gg_seen_dir=1
        if [ -z "$1" ]; then
          echo "spec isolation: git -C with an empty path would act on the project repository" >&2
          return 1
        fi
        if project_path "$1"; then
          echo "spec isolation: git -C '$1' would act on the project repository" >&2
          return 1
        fi
        shift
        ;;
      -c)
        shift
        [ $# -gt 0 ] && shift
        ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ "$gg_seen_dir" -eq 0 ] || return 0
  [ -z "${GIT_DIR:-}" ] || return 0
  case ${1:-} in
    add | am | apply | branch | checkout | cherry-pick | clean | commit | config | fetch | gc | merge | mv | notes | pull | push | rebase | remote | reset | restore | revert | rm | stash | switch | tag | update-ref | symbolic-ref | worktree) ;;
    *) return 0 ;;
  esac
  if project_path "$PWD"; then
    echo "spec isolation: 'git ${1}' without -C in the project repository; refusing" >&2
    return 1
  fi
  return 0
}
