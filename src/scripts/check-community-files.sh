#!/bin/sh
# Fails a push when a required community file is missing or empty. Meant for
# pre-push, with forge_dirs from lib/forge-paths.sh in front of it.
#
# Which tree is checked: the working tree at the repository root, as it is on
# disk when the hook runs. It is not the tree of the commits that are pushed,
# and the ref lines that git gives a pre-push hook are not read, so a push
# with nothing to send behaves like any other push. A file that exists on disk
# but is not committed passes the check. That is a documented limit.
#
# Settings arrive as data in the environment, as space-separated lists that
# Pkl has already validated:
#   REPO_POLICY_PACK_REQUIRED   names of the files that must exist and not be empty
#   REPO_POLICY_PACK_FORGES     forges whose locations are searched
#   REPO_POLICY_PACK_INHERITED  names that are skipped because an organization
#                       supplies them
# A list is split by hand, never evaluated, and globbing is switched off, so
# a value cannot run as code or expand as a pattern.
#
# A name NAME is satisfied by a non-empty regular file called NAME, NAME.md,
# NAME.rst, or NAME.txt in any directory that any selected forge honours.
#
# Set HOOKS_DEBUG to a non-empty value to trace the script.
set -eu
set -f

if [ -n "${HOOKS_DEBUG:-}" ]; then set -x; fi

# next_word <list>: print the first space-separated word of the list.
next_word() {
  printf '%s\n' "${1%% *}"
}

# rest_words <list>: print the list without its first word and the space
# after it.
rest_words() {
  rw_first=${1%% *}
  rw_rest=${1#"$rw_first"}
  printf '%s\n' "${rw_rest# }"
}

# in_list <word> <list>: succeed when the word is one of the list words.
in_list() {
  il_rest=$2
  while [ -n "$il_rest" ]; do
    il_word=$(next_word "$il_rest")
    il_rest=$(rest_words "$il_rest")
    if [ "$il_word" = "$1" ]; then return 0; fi
  done
  return 1
}

# has_file <directory> <name>: succeed when a non-empty regular file for the
# name is in the directory.
has_file() {
  for hf_ext in '' .md .rst .txt; do
    if [ -f "$1/$2$hf_ext" ] && [ -s "$1/$2$hf_ext" ]; then return 0; fi
  done
  return 1
}

# is_satisfied <name>: succeed when any selected forge location holds the file.
is_satisfied() {
  is_forges=$cc_forges
  while [ -n "$is_forges" ]; do
    is_forge=$(next_word "$is_forges")
    is_forges=$(rest_words "$is_forges")
    is_dirs=$(forge_dirs "$is_forge")
    while IFS= read -r is_dir; do
      if has_file "$is_dir" "$1"; then return 0; fi
    done <<LIST
$is_dirs
LIST
  done
  return 1
}

cc_required=${REPO_POLICY_PACK_REQUIRED:-}
cc_forges=${REPO_POLICY_PACK_FORGES:-}
cc_inherited=${REPO_POLICY_PACK_INHERITED:-}

if [ -z "$cc_required" ] || [ -z "$cc_forges" ]; then
  echo 'check-community-files: REPO_POLICY_PACK_REQUIRED and REPO_POLICY_PACK_FORGES must not be empty' >&2
  exit 2
fi

# Every forge is checked before any file is, so that an unknown forge fails
# the step even when an earlier forge already finds the files.
cc_rest=$cc_forges
while [ -n "$cc_rest" ]; do
  cc_forge=$(next_word "$cc_rest")
  cc_rest=$(rest_words "$cc_rest")
  if ! forge_dirs "$cc_forge" >/dev/null; then
    printf 'check-community-files: unknown forge "%s"\n' "$cc_forge" >&2
    exit 2
  fi
done

if cc_top=$(git rev-parse --show-toplevel 2>/dev/null); then
  cd "$cc_top"
fi

cc_missing=
cc_rest=$cc_required
while [ -n "$cc_rest" ]; do
  cc_name=$(next_word "$cc_rest")
  cc_rest=$(rest_words "$cc_rest")
  if in_list "$cc_name" "$cc_inherited"; then continue; fi
  if ! is_satisfied "$cc_name"; then
    cc_missing="${cc_missing}  $cc_name
"
  fi
done

if [ -n "$cc_missing" ]; then
  echo 'check-community-files: these community files are missing or empty:'
  printf '%s' "$cc_missing"
  echo
  echo 'Add each file to the repository root, .github, docs, or the directory of your forge, or list its name as inherited when an organization supplies it.'
  exit 1
fi
exit 0
