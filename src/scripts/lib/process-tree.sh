# shellcheck shell=sh
# Finds the git process that owns the running hook and reads its command line.
#
# hk renders each step command as one script, so this file is concatenated in
# front of each blocking script by src/CommunityHealth.pkl, and of each
# trailer script by src/Trailers.pkl. It defines functions only and changes
# no shell option.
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
# an option, so the fallback can block a commit that Linux would allow. It can
# also allow a commit that Linux would block, because an empty argument
# vanishes: in `git commit --allow-empty-message -m "" -n`, /proc shows that
# -m takes the empty argument and -n blocks, while the fallback reads -n as
# the value of -m and allows.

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

# git_owner_pid: print the pid of the git process that owns this hook. Fails
# with no output when there is no git ancestor.
git_owner_pid() {
  gop_pid=$$
  gop_depth=0
  while [ "$gop_depth" -lt 64 ]; do
    gop_pid=$(pt_parent "$gop_pid")
    case $gop_pid in
      '' | *[!0-9]* | 0 | 1) return 1 ;;
    esac
    if pt_is_git "$gop_pid"; then
      printf '%s\n' "$gop_pid"
      return 0
    fi
    gop_depth=$((gop_depth + 1))
  done
  return 1
}

# git_command_line: print the argument vector of the git process that owns
# this hook, one argument per line, the first being git itself. Fails with no
# output when there is no git ancestor, so that callers can allow.
git_command_line() {
  gcl_pid=$(git_owner_pid) || return 1
  pt_args "$gcl_pid"
}

# git_owner_is_sequencer_child: succeed when the git process that owns this
# hook was itself started directly by another git process. That is how git's
# sequencer (rebase, cherry-pick, revert) runs `git commit -n ...` for a
# conflict continue or an edited squash or fixup. A commit typed by a user,
# or run by a shell, an alias, or `rebase --exec`, has a non-git parent, so
# it is not matched.
git_owner_is_sequencer_child() {
  gos_pid=$(git_owner_pid) || return 1
  gos_parent=$(pt_parent "$gos_pid")
  case $gos_parent in
    '' | *[!0-9]* | 0 | 1) return 1 ;;
  esac
  pt_is_git "$gos_parent"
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

# git_message_cleanup: print the cleanup mode that the owning git commit or
# git merge applies to the message after commit-msg: strip, whitespace,
# verbatim, or scissors. Only strip removes comment lines. The mode comes from
# --cleanup on the command line, then commit.cleanup in the git
# configuration, then git's default: strip when the message is edited, and
# whitespace when it is not. The message is edited unless -m, -F, or -C (or
# their long forms) gives it, and -e, --edit, -c, and --no-edit override
# that. For any other owner, and when no git process owns the hook, it prints
# strip, the mode of an edited message. GIT_MERGE_AUTOEDIT is not read.
git_message_cleanup() {
  gmc_argv=$(git_command_line) || { echo strip; return 0; }
  gmc_sub=$(printf '%s\n' "$gmc_argv" | git_subcommand_args)
  case $(printf '%s\n' "$gmc_sub" | sed -n 1p) in
    commit | merge) ;;
    *) echo strip; return 0 ;;
  esac
  gmc_mode=
  gmc_given=no
  gmc_edit=
  gmc_pending=
  gmc_args=$(printf '%s\n' "$gmc_sub" | sed 1d)
  while IFS= read -r gmc_line; do
    case $gmc_pending in
      cleanup) gmc_mode=$gmc_line; gmc_pending=; continue ;;
      value) gmc_pending=; continue ;;
    esac
    case $gmc_line in
      --) break ;;
      --cleanup=*) gmc_mode=${gmc_line#--cleanup=} ;;
      --cleanup) gmc_pending=cleanup ;;
      --message=* | --file=* | --reuse-message=*) gmc_given=yes ;;
      --message | --file | --reuse-message) gmc_given=yes; gmc_pending=value ;;
      --reedit-message=*) gmc_edit=yes ;;
      --reedit-message) gmc_edit=yes; gmc_pending=value ;;
      --edit) gmc_edit=yes ;;
      --no-edit) gmc_edit=no ;;
      --template | --author | --date | --fixup | --squash | --pathspec-from-file | \
        --trailer | --strategy | --strategy-option | --into-name)
        gmc_pending=value
        ;;
      --*) ;;
      - | '') ;;
      -*)
        # A cluster of short options. A value option takes the rest of the
        # cluster as its value, or the next argument when nothing follows.
        gmc_rest=${gmc_line#-}
        while [ -n "$gmc_rest" ]; do
          gmc_char=${gmc_rest%"${gmc_rest#?}"}
          gmc_rest=${gmc_rest#?}
          case $gmc_char in
            e) gmc_edit=yes ;;
            m | F | C | c | t | s | X)
              case $gmc_char in
                m | F | C) gmc_given=yes ;;
                c) gmc_edit=yes ;;
              esac
              if [ -z "$gmc_rest" ]; then gmc_pending=value; fi
              break
              ;;
            u | S) break ;;
          esac
        done
        ;;
    esac
  done <<EOF_GMC
$gmc_args
EOF_GMC
  if [ -z "$gmc_mode" ]; then
    gmc_mode=$(git config commit.cleanup 2>/dev/null || true)
  fi
  case $gmc_mode in
    strip | whitespace | verbatim | scissors) echo "$gmc_mode" ;;
    *)
      if [ -z "$gmc_edit" ]; then
        if [ "$gmc_given" = yes ]; then gmc_edit=no; else gmc_edit=yes; fi
      fi
      if [ "$gmc_edit" = yes ]; then echo strip; else echo whitespace; fi
      ;;
  esac
}
