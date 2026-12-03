#!/bin/sh
# Blocks a push that carries the push option skip.ci or ci.skip. Meant for
# pre-push. Push options are not visible to a hook in the environment, only
# on the command line of the owning `git push` process, which is read from the
# process tree (see lib/process-tree.sh, which the step command puts in front
# of this script), and in the git configuration that the push reads. The match
# is on whole option values: a remote or branch named skip.ci-mirror or
# ci.skip-notes is allowed. A hook with no git ancestor allows and exits 0.
#
# Configured push options. git sends the values of push.pushOption, which
# includes values given with `git -c`, only when the command line gives no
# push option. An empty value clears the values before it, and
# --no-push-option clears the push options given before it on the command
# line. The script follows the same rules.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

ps_nl='
'

# is_skip_option <value>: succeed when the value is a CI skip push option.
is_skip_option() {
  case $1 in
    skip.ci | ci.skip) return 0 ;;
  esac
  return 1
}

# push_command_line_options: read the arguments after `push` on standard
# input, one per line, and print the push option values that the command line
# gives, one per line, each after the prefix "o ", so that an empty value
# still prints a line.
push_command_line_options() {
  ps_pending=none
  ps_list=
  while IFS= read -r ps_line; do
    case $ps_pending in
      option)
        ps_pending=none
        ps_list="${ps_list}o $ps_line$ps_nl"
        continue
        ;;
      value)
        ps_pending=none
        continue
        ;;
    esac
    case $ps_line in
      --) break ;;
      --push-option=*) ps_list="${ps_list}o ${ps_line#--push-option=}$ps_nl" ;;
      --push-option) ps_pending=option ;;
      --no-push-option) ps_list= ;;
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
            else
              ps_list="${ps_list}o $ps_rest$ps_nl"
            fi
            break
          fi
        done
        ;;
    esac
  done
  printf '%s' "$ps_list"
}

# configured_push_options: print the values of push.pushOption that git
# would send, one per line, each after the prefix "o ". An empty value clears
# the values before it.
configured_push_options() {
  cpo_list=
  # The trailing x keeps an empty last value, which command substitution
  # would otherwise drop with the final newlines.
  cpo_values=$({ git config --get-all push.pushOption 2>/dev/null || true; } && echo x)
  cpo_values=${cpo_values%x}
  cpo_values=${cpo_values%"$ps_nl"}
  [ -n "$cpo_values" ] || return 0
  while IFS= read -r cpo_value; do
    if [ -z "$cpo_value" ]; then
      cpo_list=
    else
      cpo_list="${cpo_list}o $cpo_value$ps_nl"
    fi
  done <<EOF
$cpo_values
EOF
  printf '%s' "$cpo_list"
}

# first_skip_option: read lines with the prefix "o " on standard input and
# print the first value that is a CI skip push option. Fails when none is.
first_skip_option() {
  while IFS= read -r fso_line; do
    fso_value=${fso_line#o }
    if is_skip_option "$fso_value"; then
      printf '%s\n' "$fso_value"
      return 0
    fi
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

ps_options=$(printf '%s\n' "$ps_sub" | sed 1d | push_command_line_options)
if [ -n "$ps_options" ]; then
  ps_source=cmdline
else
  ps_source=config
  ps_options=$(configured_push_options)
fi

if ps_found=$(printf '%s\n' "$ps_options" | first_skip_option); then
  echo "Received: $(printf '%s\n' "$ps_argv" | tr '\n' ' ')"
  echo
  # shellcheck disable=SC2016
  if [ "$ps_source" = cmdline ]; then
    printf 'Using `--push-option=%s` is not allowed in this project\n' "$ps_found"
  else
    printf 'Using the push option `%s` from git config push.pushOption is not allowed in this project\n' "$ps_found"
  fi
  echo
  echo 'If you need to bypass certain hooks please use the HK_SKIP_STEPS environment variable'
  exit 1
fi
exit 0
