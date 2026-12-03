#!/bin/sh
# Blocks a commit made with --no-verify or -n. Meant for prepare-commit-msg,
# which git still runs under --no-verify. The owning `git commit` command line
# is read from the process tree (see lib/process-tree.sh, which the step
# command puts in front of this script) and matched by whole arguments:
# a commit message that merely contains the text --no-verify is allowed. A
# hook with no git ancestor allows and exits 0.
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

if ! cb_argv=$(git_command_line); then
  echo 'block-no-verify: no git process owns this hook, so nothing to check' >&2
  exit 0
fi

# Only `git commit` takes -n as --no-verify. Any other owner, such as
# `git rebase` replaying commits, is allowed.
cb_sub=$(printf '%s\n' "$cb_argv" | git_subcommand_args)
case $(printf '%s\n' "$cb_sub" | sed -n 1p) in
  commit) ;;
  *) exit 0 ;;
esac

if printf '%s\n' "$cb_sub" | sed 1d | commit_bypasses_hooks; then
  echo "Received: $(printf '%s\n' "$cb_argv" | tr '\n' ' ')"
  echo
  # shellcheck disable=SC2016
  echo 'Using `--no-verify` is not allowed in this project'
  echo
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable'
  exit 1
fi
exit 0
