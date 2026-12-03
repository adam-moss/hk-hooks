# shellcheck shell=sh

# new_repo: create a throwaway git repository with a fixed identity in a
# temporary directory and print its path.
new_repo() {
  nr_dir=$(mktemp -d) || return 1
  git -C "$nr_dir" init --quiet || return 1
  git -C "$nr_dir" config user.name 'hk-hooks test' || return 1
  git -C "$nr_dir" config user.email 'hk-hooks-test@example.invalid' || return 1
  git -C "$nr_dir" config commit.gpgsign false || return 1
  printf '%s\n' "$nr_dir"
}

# run_hook <script> <args...>: execute the script with the shell that runs the
# spec (not the script's shebang). ShellSpec exports the running shell as
# SHELLSPEC_SHELL, taken from the --shell option.
run_hook() {
  "${SHELLSPEC_SHELL:?SHELLSPEC_SHELL is not set}" "$@"
}
