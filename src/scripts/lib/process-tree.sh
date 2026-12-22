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
# docs/reference/hk-behaviour.md). Under a rebase reword it is the child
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

# git_trailers <arguments>: run git interpret-trailers with --no-divider, so
# that a line of three dashes in the body of a message is text and not the
# start of a patch. git documents --no-divider from release 2.19 (the 2.18.0
# manual has no such option, and the 2.19.2 manual has it), and --parse from
# 2.15. A git that rejects the option is run without it, so that it reads the
# message as it always did.
git_trailers() {
  if git interpret-trailers --no-divider </dev/null >/dev/null 2>&1; then
    git interpret-trailers --no-divider "$@"
  else
    git interpret-trailers "$@"
  fi
}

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
# or run by a shell or `rebase --exec`, has a non-git parent, so it is not
# matched. A commit run by an alias is a child of the git process that
# expanded the alias, so it is matched.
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

# The long options of git 2.43.0, as `git commit --git-completion-helper-all`
# and `git merge --git-completion-helper-all` print them. A trailing = marks
# an option that takes a value, given after = or as the next argument. git
# accepts any unambiguous prefix of a long option, so the list must be
# complete for the prefix test in gm_long to match git.
gm_commit_longs='quiet verbose file= author= date= message= reedit-message=
reuse-message= fixup= squash= reset-author trailer= signoff template= edit
cleanup= status gpg-sign all include interactive patch only no-verify dry-run
short branch ahead-behind porcelain long null amend no-post-rewrite
untracked-files pathspec-from-file= pathspec-file-nul allow-empty
allow-empty-message verify post-rewrite no-quiet no-verbose no-file no-author
no-date no-message no-reedit-message no-reuse-message no-fixup no-squash
no-reset-author no-signoff no-template no-edit no-cleanup no-status
no-gpg-sign no-all no-include no-interactive no-patch no-only no-dry-run
no-short no-branch no-ahead-behind no-porcelain no-long no-null no-amend
no-untracked-files no-pathspec-from-file no-pathspec-file-nul no-allow-empty
no-allow-empty-message'
gm_merge_longs='stat summary log squash commit edit cleanup= ff ff-only
rerere-autoupdate verify-signatures strategy= strategy-option= message= file=
into-name= verbose quiet abort quit continue allow-unrelated-histories
progress gpg-sign autostash overwrite-ignore signoff no-verify verify no-stat
no-summary no-log no-squash no-commit no-edit no-cleanup no-ff
no-rerere-autoupdate no-verify-signatures no-strategy no-strategy-option
no-message no-into-name no-verbose no-quiet no-abort no-quit no-continue
no-allow-unrelated-histories no-progress no-gpg-sign no-autostash
no-overwrite-ignore no-signoff'

# gm_long <list> <name>: print the long option of the list that git takes for
# the name, which may be an abbreviation, followed by = when it takes a value.
# Print nothing when no option or more than one option matches.
gm_long() {
  gl_found=
  gl_count=0
  for gl_word in $(printf '%s\n' "$1" | tr ' ' '\n'); do
    gl_bare=${gl_word%=}
    if [ "$gl_bare" = "$2" ]; then
      printf '%s\n' "$gl_word"
      return 0
    fi
    case $gl_bare in
      "$2"*)
        gl_found=$gl_word
        gl_count=$((gl_count + 1))
        ;;
    esac
  done
  if [ "$gl_count" -eq 1 ]; then printf '%s\n' "$gl_found"; fi
}

# git_message_cleanup: print three lines about the owning git commit or git
# merge: the cleanup mode that git applies to the message after commit-msg
# (strip, whitespace, verbatim, or scissors), the commit template file that
# git compares the message with (or an empty line), and yes or no for whether
# that template is known. A template given with -t or --template is relative
# to the directory where the user ran git, which git passes to hooks as
# GIT_PREFIX; commit.template is relative to the repository root, where git
# runs the hook. The template is unknown when -t gives a relative path and
# GIT_PREFIX is unset, and when the ps fallback finds a -t option, whose
# value it cannot read reliably. Only strip removes
# comment lines. The mode comes from --cleanup on the command line, then
# commit.cleanup in the git configuration, then git's default: strip when the
# message is edited, and whitespace when it is not. The message is edited
# unless -m, -F, or -C (or their long forms) gives it, and -e, -c, and
# --no-edit (or their long forms) override that.
#
# It fails safe: whenever it cannot be certain, it prints strip, the mode
# that treats the most messages as empty. That is the case for an owner other
# than git commit or git merge, for a hook with no git ancestor, for the ps
# fallback (which loses argument boundaries), for an option that it does not
# know or that is ambiguous, and for a cleanup mode it does not know.
# GIT_MERGE_AUTOEDIT is not read.
git_message_cleanup() {
  gmc_template=$(git config --type=path commit.template 2>/dev/null || true)
  gmc_known=yes
  gmc_targ=
  gmc_mode=
  if ! gmc_pid=$(git_owner_pid); then
    gmc_mode='strip'
  elif ! pt_have_proc "$gmc_pid"; then
    gmc_mode='strip'
    if pt_args "$gmc_pid" | sed 1d | gm_fallback_has_template; then
      gmc_known=no
    fi
  else
    gmc_argv=$(pt_args "$gmc_pid")
    gmc_sub=$(printf '%s\n' "$gmc_argv" | git_subcommand_args)
    gmc_cmd=$(printf '%s\n' "$gmc_sub" | sed -n 1p)
    case $gmc_cmd in
      commit) gmc_longs=$gm_commit_longs ;;
      merge) gmc_longs=$gm_merge_longs ;;
      *) gmc_mode='strip' ;;
    esac
  fi
  if [ -z "$gmc_mode" ]; then
    gmc_cleanup=
    gmc_given=no
    gmc_edit=
    gmc_unsure=no
    gmc_pending=
    gmc_args=$(printf '%s\n' "$gmc_sub" | sed 1d)
    while IFS= read -r gmc_line; do
      case $gmc_pending in
        cleanup) gmc_cleanup=$gmc_line ;;
        template) gmc_targ=$gmc_line ;;
      esac
      if [ -n "$gmc_pending" ]; then
        gmc_pending=
        continue
      fi
      case $gmc_line in
        --) break ;;
        --*)
          gmc_name=${gmc_line#--}
          gmc_name=${gmc_name%%=*}
          gmc_opt=$(gm_long "$gmc_longs" "$gmc_name")
          case $gmc_line in
            *=*) gmc_value=${gmc_line#*=}; gmc_attached=yes ;;
            *) gmc_value=; gmc_attached=no ;;
          esac
          if [ -z "$gmc_opt" ]; then
            gmc_unsure=yes
            continue
          fi
          gmc_role=
          case $gmc_opt in
            message= | file= | reuse-message=) gmc_given=yes ;;
            reedit-message=) gmc_edit=yes ;;
            edit) gmc_edit=yes ;;
            no-edit) gmc_edit=no ;;
            cleanup=) gmc_role=cleanup ;;
            template=) gmc_role=template ;;
            no-message | no-file | no-reuse-message | no-reedit-message | \
              no-cleanup | no-template)
              gmc_unsure=yes
              ;;
          esac
          case $gmc_opt in
            *=)
              if [ "$gmc_attached" = yes ]; then
                case $gmc_role in
                  cleanup) gmc_cleanup=$gmc_value ;;
                  template) gmc_targ=$gmc_value ;;
                esac
              else
                gmc_pending=${gmc_role:-value}
              fi
              ;;
          esac
          ;;
        - | '') ;;
        -*)
          # A cluster of short options. A value option takes the rest of the
          # cluster as its value, or the next argument when nothing follows.
          gmc_rest=${gmc_line#-}
          while [ -n "$gmc_rest" ]; do
            gmc_char=${gmc_rest%"${gmc_rest#?}"}
            gmc_rest=${gmc_rest#?}
            gmc_kind=unknown
            case $gmc_cmd:$gmc_char in
              commit:[qvaiopnzse] | merge:[nevq]) gmc_kind=flag ;;
              commit:[mFCct] | merge:[mFsX]) gmc_kind=value ;;
              commit:[uS] | merge:S) gmc_kind=attached ;;
            esac
            case $gmc_char in
              e) gmc_edit=yes ;;
              m | F | C) gmc_given=yes ;;
              c) [ "$gmc_cmd" = commit ] && gmc_edit=yes ;;
            esac
            case $gmc_kind in
              unknown) gmc_unsure=yes; break ;;
              attached) break ;;
              value)
                if [ -z "$gmc_rest" ]; then
                  if [ "$gmc_cmd:$gmc_char" = commit:t ]; then gmc_pending=template; else gmc_pending=value; fi
                elif [ "$gmc_cmd:$gmc_char" = commit:t ]; then
                  gmc_targ=$gmc_rest
                fi
                break
                ;;
            esac
          done
          ;;
      esac
    done <<EOF_GMC
$gmc_args
EOF_GMC
    if [ -z "$gmc_cleanup" ]; then
      gmc_cleanup=$(git config commit.cleanup 2>/dev/null || true)
    fi
    if [ -z "$gmc_edit" ]; then
      if [ "$gmc_given" = yes ]; then gmc_edit=no; else gmc_edit=yes; fi
    fi
    case $gmc_unsure:$gmc_cleanup in
      yes:*) gmc_mode='strip' ;;
      *:strip | *:whitespace | *:verbatim | *:scissors) gmc_mode=$gmc_cleanup ;;
      *:default | *:)
        if [ "$gmc_edit" = yes ]; then gmc_mode='strip'; else gmc_mode=whitespace; fi
        ;;
      *) gmc_mode='strip' ;;
    esac
    if [ -n "$gmc_targ" ]; then
      case $gmc_targ in
        /*) gmc_template=$gmc_targ ;;
        *)
          if [ -n "${GIT_PREFIX+set}" ]; then
            gmc_template="$GIT_PREFIX$gmc_targ"
          else
            gmc_template=$gmc_targ
            gmc_known=no
          fi
          ;;
      esac
    fi
    [ "$gmc_cmd" = commit ] || gmc_template=
  fi
  # A relative path is now relative to the repository root.
  case $gmc_template in
    '' | /*) ;;
    *) gmc_template="$(git rev-parse --show-toplevel)/$gmc_template" ;;
  esac
  printf '%s\n%s\n%s\n' "$gmc_mode" "$gmc_template" "$gmc_known"
}

# gm_fallback_has_template: read the arguments of the owning git process as
# the ps fallback splits them, one per line, and succeed when git commit may
# have been given -t or --template. The fallback loses argument boundaries, so
# every word is read, the subcommand is not trusted, and a word of a message
# or a path that looks like the option also succeeds, which can only make the
# template unknown.
gm_fallback_has_template() {
  while IFS= read -r gfh_line; do
    case $gfh_line in
      --*)
        gfh_name=${gfh_line#--}
        case $(gm_long "$gm_commit_longs" "${gfh_name%%=*}") in
          template=) return 0 ;;
        esac
        ;;
      -*)
        gfh_rest=${gfh_line#-}
        while [ -n "$gfh_rest" ]; do
          gfh_char=${gfh_rest%"${gfh_rest#?}"}
          gfh_rest=${gfh_rest#?}
          case $gfh_char in
            t) return 0 ;;
            m | F | C | c | u | S) break ;;
          esac
        done
        ;;
    esac
  done
  return 1
}

# gm_cut <file>: print the file up to the scissors line. git cuts there for
# the scissors mode and for `git commit -v` in any mode. The verbose flag is
# not tracked, so the cut is always made, which can only treat more messages
# as empty.
gm_cut() {
  sed '/ ------------------------ >8 ------------------------$/,$d' "$1"
}

# gm_clean <mode> <file>: print the file as git cleans it in that mode, with
# comment lines removed only for strip. With core.commentChar set to auto,
# git picks the comment character for each commit, so a line that starts
# with any character git may pick counts as a comment.
gm_clean() {
  case $1 in
    strip)
      if [ "$(git config core.commentChar 2>/dev/null || true)" = auto ]; then
        gm_cut "$2" | sed '/^[#;@!$%^&|:]/d' | git stripspace
      else
        gm_cut "$2" | git stripspace --strip-comments
      fi
      ;;
    *) gm_cut "$2" | git stripspace ;;
  esac
}

# git_message_is_empty <file>: succeed when git would abort the commit
# because the message is empty, so that a trailer step leaves it alone. As
# in git, a message is empty after cleanup when it holds only blank lines and
# Signed-off-by: lines, a message that starts with the cleaned commit
# template is empty when the rest is, and a verbatim message is empty only
# when nothing comes before the scissors line.
git_message_is_empty() {
  gmie_rules=$(git_message_cleanup)
  gmie_mode=$(printf '%s\n' "$gmie_rules" | sed -n 1p)
  gmie_template=$(printf '%s\n' "$gmie_rules" | sed -n 2p)
  # An unknown template might be one that git compares with, so the message
  # is treated as empty and gets no trailer.
  [ "$(printf '%s\n' "$gmie_rules" | sed -n 3p)" = yes ] || return 0
  if [ "$gmie_mode" = verbatim ]; then
    [ "$(gm_cut "$1" | wc -c | tr -d ' ')" -eq 0 ]
    return
  fi
  gmie_text=$(gm_clean "$gmie_mode" "$1")
  if [ -n "$gmie_template" ] && [ -s "$gmie_template" ]; then
    gmie_tmpl=$(gm_clean "$gmie_mode" "$gmie_template")
    case "$gmie_text
" in
      "$gmie_tmpl
"*) gmie_text=${gmie_text#"$gmie_tmpl"} ;;
    esac
  fi
  printf '%s\n' "$gmie_text" | awk '
    index($0, "Signed-off-by: ") == 1 { next }
    /[^ \t\r\v\f]/ { found = 1; exit }
    END { exit found }'
}
