# shellcheck shell=sh
# Finds the git process that owns the running hook and reads its command line.
#
# hk renders each step command as one script, so this file is concatenated in
# front of each blocking script by src/CommunityHealth.pkl. It defines
# functions only and changes no shell option.
#
# The walk starts at the shell running the script and goes up one parent at a
# time. It stops at the first ancestor whose executable is named git. That is
# the process git started to run the hook (the parent of `hk run`, per
# docs/hk-behaviour.md). Under a rebase reword it is the child
# `git commit --amend`, otherwise `git rebase`. It never matches by substring:
# only the base name of the executable counts.
#
# Argument boundaries. On Linux the command line comes from
# /proc/<pid>/cmdline, whose arguments are NUL separated, so an argument that
# holds spaces stays one argument. A newline inside an argument is replaced by
# a space so that the output stays one argument per line. Where /proc is not
# available (macOS), the fallback is `ps -o args=`, which prints the
# arguments as one string. The fallback splits that string on blanks, so it
# LOSES ARGUMENT BOUNDARIES: `git commit -m "a b"` becomes the arguments
# `-m`, `a`, and `b`. A message that contains a blocked word is then read as
# an option, so the fallback can block a commit that Linux would allow. It
# never allows one that Linux would block.

# pt_have_proc <pid>: succeed when /proc describes the process.
pt_have_proc() {
  [ -r "/proc/$1/cmdline" ] && [ -r "/proc/$1/status" ]
}

# pt_parent <pid>: print the parent pid, or nothing when it is unknown.
pt_parent() {
  if pt_have_proc "$1"; then
    while IFS=: read -r pt_key pt_value; do
      if [ "$pt_key" = PPid ]; then
        printf '%s\n' "$pt_value" | tr -d ' \t'
        return 0
      fi
    done <"/proc/$1/status"
    return 0
  fi
  ps -o ppid= -p "$1" 2>/dev/null | tr -d ' \t'
}

# pt_args <pid>: print the argument vector, one argument per line.
pt_args() {
  if pt_have_proc "$1"; then
    tr '\0\n' '\n ' <"/proc/$1/cmdline"
    return 0
  fi
  ps -ww -o args= -p "$1" 2>/dev/null | tr -s ' \t' '\n'
}

# pt_is_git <pid>: succeed when the executable of the process is named git.
pt_is_git() {
  if pt_have_proc "$1"; then
    pt_exe=$(tr '\0' '\n' <"/proc/$1/cmdline" | sed -n 1p)
  else
    pt_exe=$(ps -o comm= -p "$1" 2>/dev/null | sed -n 1p)
  fi
  [ "${pt_exe##*/}" = git ]
}

# git_command_line: print the argument vector of the git process that owns
# this hook, one argument per line, the first being git itself. Fails with no
# output when there is no git ancestor, so that callers can allow.
git_command_line() {
  gcl_pid=$$
  gcl_depth=0
  while [ "$gcl_depth" -lt 64 ]; do
    gcl_pid=$(pt_parent "$gcl_pid")
    case $gcl_pid in
      '' | *[!0-9]* | 0 | 1) return 1 ;;
    esac
    if pt_is_git "$gcl_pid"; then
      pt_args "$gcl_pid"
      return 0
    fi
    gcl_depth=$((gcl_depth + 1))
  done
  return 1
}

# git_subcommand_args: read an argument vector on standard input, one argument
# per line, and print the git subcommand and its arguments. The program name
# and the global options before the subcommand are dropped. Options that take
# a value (-C, -c, --git-dir, and so on) consume the next argument. An alias
# is not expanded, so `git ci` prints `ci`.
git_subcommand_args() {
  gsa_state=program
  while IFS= read -r gsa_line; do
    case $gsa_state in
      program) gsa_state=global ;;
      value) gsa_state=global ;;
      global)
        case $gsa_line in
          -C | -c | --git-dir | --work-tree | --namespace | --super-prefix | --config-env)
            gsa_state=value
            ;;
          -*) ;;
          *)
            gsa_state=rest
            printf '%s\n' "$gsa_line"
            ;;
        esac
        ;;
      *) printf '%s\n' "$gsa_line" ;;
    esac
  done
}
