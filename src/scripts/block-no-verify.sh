#!/bin/sh
# Blocks a commit made with --no-verify or -n, and a merge made with
# --no-verify by `git merge` or `git pull`. Meant for prepare-commit-msg,
# which git still runs under --no-verify. The owning `git commit` or
# `git merge` command line is read from the process tree (see
# lib/process-tree.sh, which the step command puts in front of this script)
# and matched by whole arguments: a commit message that merely contains the
# text --no-verify is allowed. A hook with no git ancestor allows and exits 0.
#
# Merges. Only the long form --no-verify is matched, because `git merge -n`
# means --no-stat. `git pull` runs a child `git merge` and passes
# --no-verify on to it, so that child owns the hook. A fast-forward makes no
# commit and runs no hook, so there is nothing to block.
#
# Sequencer commits. git's sequencer runs a child `git commit -n ...` for a
# `rebase --continue` after a conflict and for an edited squash or fixup. The
# rule: when the owning git process was started directly by another git
# process, the commit is the sequencer's own and is allowed. A commit typed
# by a user (parent is a shell), run by `rebase --exec` (parent is a shell),
# or made at an edit stop is still blocked. Remaining false allows: a git
# process that runs `git commit -n` as its direct child without being the
# sequencer, for example an alias of commit (git runs it as a child
# `git commit`), or a git subcommand or wrapper that is itself named git and
# spawns `git commit -n`.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

# commit_bypasses_hooks: read the arguments after `commit` on standard input,
# one per line, and succeed when -n or --no-verify is an option.
commit_bypasses_hooks() {
  cb_pending=no
  while IFS= read -r cb_line; do
    if [ "$cb_pending" = yes ]; then
      cb_pending=no
      continue
    fi
    case $cb_line in
      --) return 1 ;;
      --no-verify) return 0 ;;
      --message | --file | --reuse-message | --reedit-message | --template | \
        --author | --date | --cleanup | --fixup | --squash | \
        --pathspec-from-file | --trailer)
        cb_pending=yes
        ;;
      --*) ;;
      - | '') ;;
      -*)
        # A cluster of short options. A value option takes the rest of the
        # cluster as its value, or the next argument when nothing follows.
        cb_rest=${cb_line#-}
        while [ -n "$cb_rest" ]; do
          cb_char=${cb_rest%"${cb_rest#?}"}
          cb_rest=${cb_rest#?}
          case $cb_char in
            n) return 0 ;;
            m | F | C | c | t)
              if [ -z "$cb_rest" ]; then cb_pending=yes; fi
              break
              ;;
            u | S) break ;;
          esac
        done
        ;;
    esac
  done
  return 1
}

# merge_bypasses_hooks: read the arguments after `merge` on standard input,
# one per line, and succeed when --no-verify is an option. -n is not matched,
# because it means --no-stat for a merge.
merge_bypasses_hooks() {
  mb_pending=no
  while IFS= read -r mb_line; do
    if [ "$mb_pending" = yes ]; then
      mb_pending=no
      continue
    fi
    case $mb_line in
      --) return 1 ;;
      --no-verify) return 0 ;;
      --message | --file | --strategy | --strategy-option | --into-name | \
        --cleanup)
        mb_pending=yes
        ;;
      --*) ;;
      - | '') ;;
      -*)
        # A cluster of short options. A value option takes the rest of the
        # cluster as its value, or the next argument when nothing follows.
        mb_rest=${mb_line#-}
        while [ -n "$mb_rest" ]; do
          mb_char=${mb_rest%"${mb_rest#?}"}
          mb_rest=${mb_rest#?}
          case $mb_char in
            m | F | s | X)
              if [ -z "$mb_rest" ]; then mb_pending=yes; fi
              break
              ;;
            S) break ;;
          esac
        done
        ;;
    esac
  done
  return 1
}

if ! cb_argv=$(git_command_line); then
  echo 'block-no-verify: no git process owns this hook, so nothing to check' >&2
  exit 0
fi

# Only `git commit` and `git merge` are checked. Any other owner, such as
# `git rebase` replaying commits, is allowed. The sequencer rule applies to
# commits only: the `git merge` that `git pull` starts is a child of a git
# process too, and it carries the user's --no-verify.
cb_sub=$(printf '%s\n' "$cb_argv" | git_subcommand_args)
case $(printf '%s\n' "$cb_sub" | sed -n 1p) in
  commit)
    if git_owner_is_sequencer_child; then exit 0; fi
    cb_kind=commit
    ;;
  merge) cb_kind=merge ;;
  *) exit 0 ;;
esac

# cb_bypasses: read the arguments after the subcommand and succeed when they
# skip the hooks, by the rules of that subcommand.
cb_bypasses() {
  if [ "$cb_kind" = commit ]; then commit_bypasses_hooks; else merge_bypasses_hooks; fi
}

if printf '%s\n' "$cb_sub" | sed 1d | cb_bypasses; then
  echo "Received: $(printf '%s\n' "$cb_argv" | tr '\n' ' ')"
  echo
  # shellcheck disable=SC2016
  echo 'Using `--no-verify` is not allowed in this project'
  echo
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable'
  exit 1
fi
exit 0
