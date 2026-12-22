# shellcheck shell=sh

Describe 'support helpers'
  Describe 'new_repo'
    check_repo() {
      repo=$(new_repo) || return 1
      git -C "$repo" rev-parse --git-dir >/dev/null || return 1
      git -C "$repo" config user.name
      git -C "$repo" config user.email
      rm -rf "$repo"
    }
    It 'creates a git repository with a committer identity'
      When call check_repo
      The status should be success
      The line 1 of output should equal 'repo-policy-pack test'
      The line 2 of output should equal 'repo-policy-pack-test@example.invalid'
    End
  End

  Describe 'git configuration isolation'
    isolation() {
      printf 'global=%s nosystem=%s\n' "${GIT_CONFIG_GLOBAL:-unset}" "${GIT_CONFIG_NOSYSTEM:-unset}"
      git config --global --list 2>/dev/null | wc -l | tr -d ' '
    }
    It 'reads no global or system git configuration'
      When call isolation
      The line 1 of output should equal 'global=/dev/null nosystem=1'
      The line 2 of output should equal 0
    End
  End

  Describe 'run_hook'
    script_file() {
      tmp=$(mktemp)
      # shellcheck disable=SC2016
      printf '%s\n' 'printf "%s\n" "$0"' 'if [ -n "${BASH_VERSION:-}" ]; then echo bash; elif [ -n "${ZSH_VERSION:-}" ]; then echo zsh; else echo sh; fi' >"$tmp"
      printf '%s' "$tmp"
    }
    show() {
      s=$(script_file)
      run_hook "$s"
      rc=$?
      rm -f "$s"
      return "$rc"
    }
    expected_kind() {
      case $SHELLSPEC_SHELL in
        *bash*) printf 'bash' ;;
        *zsh*) printf 'zsh' ;;
        *) printf 'sh' ;;
      esac
    }
    It 'runs the script with the shell that runs the spec'
      When call show
      The status should be success
      The line 1 of output should start with '/'
      The line 2 of output should equal "$(expected_kind)"
    End
  End

  Describe 'project repository protection'
    EMPTY_REPO=
    guard_empty() { require_scratch_repo "$EMPTY_REPO"; }
    guard_unset() { unset UNSET_REPO_VAR; require_scratch_repo "${UNSET_REPO_VAR-}"; }
    guard_project() { require_scratch_repo "$SHELLSPEC_PROJECT_ROOT"; }
    guard_plain_dir() { d=$(mktemp -d) && require_scratch_repo "$d"; rc=$?; rm -rf "$d"; return "$rc"; }
    guard_scratch() { d=$(new_repo) && require_scratch_repo "$d"; rc=$?; rm -rf "$d"; return "$rc"; }
    git_empty_dir() { git -C "" rev-parse --git-dir; }
    git_project_dir() { git -C "$SHELLSPEC_PROJECT_ROOT" checkout --quiet -b never_created; }
    git_bare_mutation() { git checkout --quiet -b never_created; }
    git_scratch() { d=$(new_repo) && git -C "$d" rev-parse --git-dir; rc=$?; rm -rf "$d"; return "$rc"; }

    It 'rejects an empty repository variable'
      When run guard_empty
      The status should be failure
      The stderr should include 'empty or unset'
    End
    It 'rejects an unset repository variable'
      When run guard_unset
      The status should be failure
      The stderr should include 'empty or unset'
    End
    It 'rejects the project repository'
      When run guard_project
      The status should be failure
      The stderr should include 'refusing'
    End
    It 'rejects a directory without a .git entry'
      When run guard_plain_dir
      The status should be failure
      The stderr should include 'not a directory with a .git entry'
    End
    It 'accepts a scratch repository'
      When run guard_scratch
      The status should be success
    End
    It 'refuses git -C with an empty path'
      When run git_empty_dir
      The status should be failure
      The stderr should include 'empty path'
    End
    It 'refuses git -C on the project repository'
      When run git_project_dir
      The status should be failure
      The stderr should include 'project repository'
    End
    It 'refuses a mutating git command without -C in the project repository'
      When run git_bare_mutation
      The status should be failure
      The stderr should include 'without -C'
    End
    It 'lets git -C on a scratch repository through'
      When run git_scratch
      The status should be success
      The output should equal '.git'
    End
  End
End
