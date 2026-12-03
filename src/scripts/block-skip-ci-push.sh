#!/bin/sh
# Blocks a push that carries the push option skip.ci or ci.skip. Meant for
# pre-push. Push options are not visible to a hook in the environment, only
# on the command line of the owning `git push` process, which is read from the
# process tree (see lib/process-tree.sh, which the step command puts in front
# of this script). The match is on whole option values: a remote or branch
# named skip.ci-mirror or ci.skip-notes is allowed. A hook with no git
# ancestor allows and exits 0.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

# is_skip_option <value>: succeed when the value is a CI skip push option.
is_skip_option() {
  case $1 in
    skip.ci | ci.skip) return 0 ;;
  esac
  return 1
}

# push_skips_ci: read the arguments after `push` on standard input, one per
# line, and succeed when a push option value is skip.ci or ci.skip.
push_skips_ci() {
  ps_pending=none
  while IFS= read -r ps_line; do
    case $ps_pending in
      option)
        ps_pending=none
        if is_skip_option "$ps_line"; then return 0; fi
        continue
        ;;
      value)
        ps_pending=none
        continue
        ;;
    esac
    case $ps_line in
      --) return 1 ;;
      --push-option=*)
        if is_skip_option "${ps_line#--push-option=}"; then return 0; fi
        ;;
      --push-option) ps_pending=option ;;
      --repo | --receive-pack | --exec) ps_pending=value ;;
      --*) ;;
      - | '') ;;
      -*)
        # A cluster of short options. Only -o takes a value, which is the
        # rest of the cluster or, when nothing follows, the next argument.
        ps_rest=${ps_line#-}
        while [ -n "$ps_rest" ]; do
          ps_char=${ps_rest%"${ps_rest#?}"}
          ps_rest=${ps_rest#?}
          if [ "$ps_char" = o ]; then
            if [ -z "$ps_rest" ]; then
              ps_pending=option
            elif is_skip_option "$ps_rest"; then
              return 0
            fi
            break
          fi
        done
        ;;
    esac
  done
  return 1
}

if ! ps_argv=$(git_command_line); then
  echo 'block-skip-ci-push: no git process owns this hook, so nothing to check' >&2
  exit 0
fi

ps_sub=$(printf '%s\n' "$ps_argv" | git_subcommand_args)
case $(printf '%s\n' "$ps_sub" | sed -n 1p) in
  push) ;;
  *) exit 0 ;;
esac

if printf '%s\n' "$ps_sub" | sed 1d | push_skips_ci; then
  echo "Received: $(printf '%s\n' "$ps_argv" | tr '\n' ' ')"
  echo
  # shellcheck disable=SC2016
  echo 'Using `--push-option=skip.ci` is not allowed in this project'
  echo
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable'
  exit 1
fi
exit 0
