# shellcheck shell=sh

# pkl_step_check <module file name> <step id>: print the `check` command that
# src/<module> generates for the step, evaluated with pkl. A CA bundle is
# used when REPO_POLICY_PACK_PKL_CA is set or the agent proxy bundle exists; TLS
# verification stays on.
pkl_step_check() {
  ca="${REPO_POLICY_PACK_PKL_CA:-}"
  if [ -z "$ca" ] && [ -f /root/.ccr/ca-bundle.crt ]; then ca=/root/.ccr/ca-bundle.crt; fi
  if [ -n "$ca" ]; then
    pkl eval --ca-certificates "$ca" -f plain -x "steps[\"$2\"].check" \
      "$SHELLSPEC_PROJECT_ROOT/src/$1"
  else
    pkl eval -f plain -x "steps[\"$2\"].check" "$SHELLSPEC_PROJECT_ROOT/src/$1"
  fi
}
