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
      The line 1 of output should equal 'hk-hooks test'
      The line 2 of output should equal 'hk-hooks-test@example.invalid'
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
End
