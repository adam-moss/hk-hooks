# shellcheck shell=sh
# The directories in which each forge looks for community files.
#
# This file defines functions only and changes no shell option. The step
# command puts it in front of check-community-files.sh, see
# src/CommunityHealth.pkl.
#
# The directories are relative to the repository root, and "." is the root.
# Sources and the evidence behind each entry are in docs/reference/hk-behaviour.md under
# "Forge file locations". Documented facts are:
#   github   root, .github, and docs for CODE_OF_CONDUCT, CONTRIBUTING,
#            SECURITY, and SUPPORT.
#   gitlab   root for README and LICENSE, and root, docs, and .gitlab for
#            CODEOWNERS.
#   forgejo  .forgejo, .gitea, .github, and docs for templates, and the root
#            for README and LICENSE.
# GitLab documents no location for CONTRIBUTING, CODE_OF_CONDUCT, or
# SECURITY, and Forgejo documents none either. For those names this table
# applies a documented assumption: the root and docs are accepted for both
# forges, together with each forge's own configuration directory. A file that
# a forge ignores can therefore pass the check, a risk that the design accepts
# so that a repository that is correct for its own forge does not fail. The
# `.github` directory is accepted for Forgejo because Forgejo documents it for
# templates and funding files, and it is not accepted for GitLab alone.

# forge_dirs <forge>: print the directories for a forge, one per line.
# Fails, printing nothing, for a forge that is not known.
forge_dirs() {
  case $1 in
    github) printf '%s\n' . .github docs ;;
    gitlab) printf '%s\n' . docs .gitlab ;;
    forgejo) printf '%s\n' . docs .forgejo .gitea .github ;;
    *) return 1 ;;
  esac
}
