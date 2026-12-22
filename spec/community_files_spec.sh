# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks need literal single-quoted code.
# SC2034: the variables are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# Specs for check-community-files. The script under test is the generated step
# command, the forge-paths library followed by the script, as hk runs it. The
# settings reach it in REPO_POLICY_PACK_* environment variables, as in the real step.
# The check inspects the working tree, so the examples create files on disk.

# build_check: write the generated step command to a temporary directory.
build_check() {
  CF_DIR=$(mktemp -d)
  cf_ca="${REPO_POLICY_PACK_PKL_CA:-}"
  if [ -z "$cf_ca" ] && [ -f /root/.ccr/ca-bundle.crt ]; then cf_ca=/root/.ccr/ca-bundle.crt; fi
  if [ -n "$cf_ca" ]; then
    pkl eval --ca-certificates "$cf_ca" -f plain \
      -x 'checkCommunityFiles(new Options.CommunityFilesOptions {}).check' \
      "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl" >"$CF_DIR/check.sh" 2>"$CF_DIR/pkl.err" || true
  else
    pkl eval -f plain \
      -x 'checkCommunityFiles(new Options.CommunityFilesOptions {}).check' \
      "$SHELLSPEC_PROJECT_ROOT/src/CommunityHealth.pkl" >"$CF_DIR/check.sh" 2>"$CF_DIR/pkl.err" || true
  fi
  CF_SCRIPT="$CF_DIR/check.sh"
}
drop_check() { rm -rf "$CF_DIR"; }

prepare() {
  CF_BASE=$(mktemp -d)
  CF_REPO="$CF_BASE/repo"
  mkdir "$CF_REPO"
  git -C "$CF_REPO" init --quiet
}
cleanup() { rm -rf "$CF_BASE"; }

# put <path>: a non-empty file at the path inside the repository.
put() {
  mkdir -p "$(dirname "$CF_REPO/$1")"
  echo content >"$CF_REPO/$1"
}

# put_all <names...>: a non-empty root file, with the .md extension, for each name.
put_all() {
  for pa_name in "$@"; do put "$pa_name.md"; done
}

ALL="README LICENSE CODE_OF_CONDUCT CONTRIBUTING SECURITY"

# check <required> <forges> <inherited>: run the step command in the
# repository, with the same shell that runs the spec.
check() {
  (
    cd "$CF_REPO" || exit 9
    REPO_POLICY_PACK_REQUIRED=$1 REPO_POLICY_PACK_FORGES=$2 REPO_POLICY_PACK_INHERITED=$3 \
      "${SHELLSPEC_SHELL:?SHELLSPEC_SHELL is not set}" "$CF_SCRIPT" </dev/null
  )
}

# check_default: the default required names and forges, nothing inherited.
check_default() { check "$ALL" 'github gitlab forgejo' ''; }

Describe 'check-community-files'
  BeforeAll build_check
  AfterAll drop_check
  BeforeEach prepare
  AfterEach cleanup

  It 'generates a step command'
    The path "$CF_SCRIPT" should be file
    The contents of file "$CF_DIR/pkl.err" should equal ''
  End

  Describe 'locations'
    It 'passes when every required file is in the root'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING SECURITY
      When call check_default
      The status should be success
    End

    It 'passes with CODE_OF_CONDUCT in .github'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .github/CODE_OF_CONDUCT.md
      When call check_default
      The status should be success
    End

    It 'passes with CODE_OF_CONDUCT in docs'
      put_all README LICENSE CONTRIBUTING SECURITY
      put docs/CODE_OF_CONDUCT.md
      When call check_default
      The status should be success
    End

    It 'passes with CODE_OF_CONDUCT in .forgejo'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .forgejo/CODE_OF_CONDUCT.md
      When call check_default
      The status should be success
    End

    It 'passes with CODE_OF_CONDUCT in .gitlab for gitlab alone'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .gitlab/CODE_OF_CONDUCT.md
      When call check "$ALL" gitlab ''
      The status should be success
    End

    It 'rejects a file found only in a GitHub-only location when forges is gitlab'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .github/CODE_OF_CONDUCT.md
      When call check "$ALL" gitlab ''
      The status should be failure
      The output should include 'CODE_OF_CONDUCT'
    End

    It 'accepts the same file when forges is github'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .github/CODE_OF_CONDUCT.md
      When call check "$ALL" github ''
      The status should be success
    End

    It 'rejects a file found only in a Forgejo-only location when forges is github'
      put_all README LICENSE CONTRIBUTING SECURITY
      put .forgejo/CODE_OF_CONDUCT.md
      When call check "$ALL" github ''
      The status should be failure
      The output should include 'CODE_OF_CONDUCT'
    End
  End

  Describe 'extensions'
    It 'passes for each of .md, .rst, .txt, and none'
      put README.md
      put LICENSE.txt
      put CODE_OF_CONDUCT.rst
      put CONTRIBUTING
      put SECURITY.md
      When call check_default
      The status should be success
    End
  End

  Describe 'failures'
    It 'fails when SECURITY is missing and names it'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      When call check_default
      The status should equal 1
      The output should include 'SECURITY'
    End

    It 'names every missing file in one message'
      put_all README LICENSE
      When call check_default
      The status should equal 1
      The output should include 'CODE_OF_CONDUCT'
      The output should include 'CONTRIBUTING'
      The output should include 'SECURITY'
    End

    It 'fails for an empty file'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      : >"$CF_REPO/SECURITY.md"
      When call check_default
      The status should equal 1
      The output should include 'SECURITY'
    End

    It 'fails for a directory with the name of a file'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      mkdir "$CF_REPO/SECURITY.md"
      When call check_default
      The status should equal 1
      The output should include 'SECURITY'
    End

    It 'does not read standard input, so a push with nothing to send behaves the same'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING SECURITY
      When call check_default
      The status should be success
    End
  End

  Describe 'inherited names'
    It 'skips a name that is inherited'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      When call check "$ALL" 'github gitlab forgejo' 'SECURITY'
      The status should be success
    End

    It 'still fails for a name that is not inherited'
      put_all README LICENSE CODE_OF_CONDUCT
      When call check "$ALL" 'github gitlab forgejo' 'SECURITY'
      The status should equal 1
      The output should include 'CONTRIBUTING'
      The output should not include 'SECURITY'
    End

    It 'does not skip a name that only contains an inherited name'
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      When call check 'README SECURITY_POLICY' github 'SECURITY'
      The status should equal 1
      The output should include 'SECURITY_POLICY'
    End
  End

  Describe 'safety'
    It 'handles a repository whose path contains a space'
      SP_DIR="$CF_BASE/dir with space"
      mkdir "$SP_DIR"
      git -C "$SP_DIR" init --quiet
      CF_REPO=$SP_DIR
      put_all README LICENSE CODE_OF_CONDUCT CONTRIBUTING
      put docs/SECURITY.md
      When call check_default
      The status should be success
    End

    It 'treats a glob character in a name as a literal'
      put_all README
      put OTHER.md
      When call check '*' github ''
      The status should equal 1
      The output should include '*'
    End

    It 'does not run a value that looks like code'
      When call check 'README;touch${IFS}pwned' github ''
      The status should equal 1
      The output should include 'README;touch'
      The path "$CF_REPO/pwned" should not be exist
    End

    It 'rejects an unknown forge with status 2'
      put_all README
      When call check README 'github bitbucket' ''
      The status should equal 2
      The error should include 'unknown forge'
    End

    It 'rejects empty settings with status 2'
      When call check '' github ''
      The status should equal 2
      The error should include 'must not be empty'
    End
  End
End
