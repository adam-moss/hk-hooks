# shellcheck shell=sh

# Tests of the gates under .mise/tasks/lint/. A gate is evidence only once it
# has been seen to fail, so each one is run over a copy of the tree twice:
# once untouched, where it must pass, and once with the defect it exists to
# catch planted, where it must fail and say why.
#
# The copy is made outside the repository, so a planted defect never touches
# the real tree. Run it with `mise run test:gates`, which uses bash: the gates
# are bash scripts, so running this file under other shells proves nothing.

# make_scratch: copy every file git knows about into a new repository.
make_scratch() {
  SCRATCH=$(mktemp -d) || return 1
  [ -n "$SCRATCH" ] && [ "$SCRATCH" != / ] || return 1
  (cd "$SHELLSPEC_PROJECT_ROOT" && git ls-files --cached --others --exclude-standard -z |
    tar --null -T - -cf -) | tar -xf - -C "$SCRATCH" || return 1
  git -C "$SCRATCH" init -q || return 1
  git -C "$SCRATCH" add -A || return 1
}

drop_scratch() {
  [ -n "${SCRATCH:-}" ] && rm -rf "$SCRATCH"
}

# gate <name>: run one gate over the scratch copy, with the tools of the
# project on PATH, and print what it printed. The copy is staged first, because
# some gates read the files git tracks and a planted file is not tracked yet.
gate() {
  git -C "$SCRATCH" add -A || return 1
  (cd "$SCRATCH" && PATH="$GATE_PATH:$PATH" ".mise/tasks/lint/$1.sh" 2>&1)
}

# The directories of the tools that mise installed for the project, found once.
GATE_PATH=$(cd "$SHELLSPEC_PROJECT_ROOT" && mise bin-paths | tr '\n' ':')

Describe 'the gates'
  BeforeEach 'make_scratch'
  AfterEach 'drop_scratch'

  Describe 'lint:punctuation'
    plant() { printf '\n%s\n' "text with an em-dash $(printf '\342\200\224') in it" >>"$SCRATCH/README.md"; }
    It 'passes over the unmodified tree'
      When call gate punctuation
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a planted em-dash'
      plant
      When call gate punctuation
      The status should be failure
      The output should include 'disallowed Unicode punctuation'
    End
  End

  Describe 'lint:punctuation and the licence texts'
    It 'leaves a typographic quote in a licence text alone'
      printf '\n%s\n' "licence text with a curly quote $(printf '\342\200\234') in it" >>"$SCRATCH/LICENSES/CC-BY-4.0.txt"
      When call gate punctuation
      The status should be success
      The output should include 'OK:'
    End
  End

  Describe 'lint:punctuation and emoji'
    It 'rejects a planted emoji'
      printf '\n%s\n' "text with an emoji $(printf '\360\237\230\200') in it" >>"$SCRATCH/README.md"
      When call gate punctuation
      The status should be failure
      The output should include 'or emoji'
    End
    It 'rejects a planted check mark emoji'
      printf '\n%s\n' "text with an emoji $(printf '\342\234\205') in it" >>"$SCRATCH/README.md"
      When call gate punctuation
      The status should be failure
      The output should include 'or emoji'
    End
  End

  Describe 'lint:front-matter'
    It 'passes over the unmodified tree'
      When call gate front-matter
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a document with no owner'
      sed -i '/^owner:/d' "$SCRATCH/docs/how-to/migration.md"
      When call gate front-matter
      The status should be failure
      The output should include 'lacks owner'
    End
    It 'rejects a document with no icon'
      sed -i '/^icon:/d' "$SCRATCH/docs/how-to/migration.md"
      When call gate front-matter
      The status should be failure
      The output should include 'lacks icon'
    End
    It 'rejects an icon that is not a lower-case Lucide name'
      sed -i 's|^icon:.*|icon: lucide/BookOpen|' "$SCRATCH/docs/how-to/migration.md"
      When call gate front-matter
      The status should be failure
      The output should include 'names icon "lucide/BookOpen"'
    End
  End

  Describe 'lint:markdown'
    It 'passes over the unmodified tree'
      When call gate markdown
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a planted line over 80 characters'
      printf '\n%s\n' "$(yes word | head -30 | tr '\n' ' ')" >>"$SCRATCH/docs/how-to/migration.md"
      When call gate markdown
      The status should be failure
      The output should include 'FAIL: rumdl reported the problems'
    End
  End

  Describe 'lint:spelling'
    It 'passes over the unmodified tree'
      When call gate spelling
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a planted misspelling'
      # cspell:disable-next-line
      bad=recieved
      printf '\nThe word %s is wrong.\n' "$bad" >>"$SCRATCH/docs/how-to/migration.md"
      When call gate spelling
      The status should be failure
      The output should include 'Unknown word'
    End
  End

  Describe 'lint:yaml'
    It 'passes over the unmodified tree'
      When call gate yaml
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a YAML file with no document start'
      printf 'key: value\n' >"$SCRATCH/planted.yml"
      When call gate yaml
      The status should be failure
      The output should include 'FAIL:'
    End
  End

  Describe 'lint:workflows'
    It 'passes over the unmodified tree'
      When call gate workflows
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects an action used by a movable tag'
      sed -i 's#actions/checkout@[0-9a-f]* .*#actions/checkout@v4#' "$SCRATCH/.github/workflows/lint.yml"
      When call gate workflows
      The status should be failure
      The output should include 'FAIL: zizmor reported the problems'
    End
  End

  Describe 'lint:reuse'
    It 'passes over the unmodified tree'
      When call gate reuse
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a file that names a licence with no text under LICENSES'
      printf '# SPDX-%s: MIT\n' License-Identifier >"$SCRATCH/planted.sh"
      When call gate reuse
      The status should be failure
      The output should include 'MIT'
      The output should include 'FAIL: reuse reports this tree not compliant'
    End
    It 'rejects a licence that has no text under LICENSES'
      rm "$SCRATCH/LICENSES/Apache-2.0.txt"
      When call gate reuse
      The status should be failure
      The output should include 'FAIL: reuse reports this tree not compliant'
    End
    It 'rejects a documentation licence that has no text under LICENSES'
      rm "$SCRATCH/LICENSES/CC-BY-4.0.txt"
      When call gate reuse
      The status should be failure
      The output should include 'FAIL: reuse reports this tree not compliant'
    End
    It 'rejects a configuration licence that has no text under LICENSES'
      rm "$SCRATCH/LICENSES/CC0-1.0.txt"
      When call gate reuse
      The status should be failure
      The output should include 'FAIL: reuse reports this tree not compliant'
    End
  End

  Describe 'the licence of each kind of file'
    # licence_of <path>: the licence expressions REUSE assigns to one file.
    licence_of() {
      (cd "$SCRATCH" && PATH="$GATE_PATH:$PATH" reuse lint --json |
        python3 -I -c '
import json, sys
wanted = sys.argv[1]
files = json.load(sys.stdin)["files"]
print(" ".join(e["value"] for f in files if f["path"] == wanted for e in f["spdx_expressions"]))
' "$1")
    }
    Parameters
      'docs/index.md' 'CC-BY-4.0'
      'docs/reference/hk-behaviour.md' 'CC-BY-4.0'
      'README.md' 'CC-BY-4.0'
      'plans/2026-12-21-more-hooks.md' 'CC-BY-4.0'
      'src/Hooks.pkl' 'Apache-2.0'
      'src/scripts/check-signoff.sh' 'Apache-2.0'
      'spec/trailers_spec.sh' 'Apache-2.0'
      '.mise/tasks/lint/reuse.sh' 'Apache-2.0'
      'NOTICE' 'Apache-2.0'
      'renovate.json' 'CC0-1.0'
      'mise.lock' 'CC0-1.0'
      '.gitignore' 'CC0-1.0'
    End
    It "assigns $2 to $1"
      When call licence_of "$1"
      The output should equal "$2"
    End
  End

  Describe 'lint:secrets'
    It 'passes over the unmodified tree'
      When call gate secrets
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a planted access token'
      printf 'token = %s%s\n' 'ghp_' 'Ab3Kd9Xm2Qw7Zt4Rv6Yn1Pc8Hs5Jf0Lg2Bd' >"$SCRATCH/planted.conf"
      When call gate secrets
      The status should be failure
      The output should include 'FAIL: betterleaks reported a secret'
    End
  End

  Describe 'lint:pins'
    It 'passes over the unmodified tree'
      When call gate pins
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a tool pinned to latest'
      sed -i 's/^rumdl = "[0-9.]*"/rumdl = "latest"/' "$SCRATCH/mise.toml"
      When call gate pins
      The status should be failure
      The output should include 'not an exact version'
    End
    It 'rejects a mise release that disagrees with min_version'
      sed -i 's/^ARG MISE_TAG=.*/ARG MISE_TAG=2026.1.1/' "$SCRATCH/.devcontainer/Dockerfile"
      When call gate pins
      The status should be failure
      The output should include 'MISE_TAG'
    End
    It 'rejects an action that is not pinned to a commit'
      sed -i 's#actions/checkout@[0-9a-f]* .*#actions/checkout@v4#' "$SCRATCH/.github/workflows/lint.yml"
      When call gate pins
      The status should be failure
      The output should include 'not pinned to a full commit'
    End
    It 'does not read a key that ends in uses as a step'
      printf '      permission-statuses: write\n' >> "$SCRATCH/.github/workflows/lint.yml"
      When call gate pins
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a mise step that sets no version'
      sed -i '0,/^ *version: 2026.12.14$/{/^ *version: 2026.12.14$/d}' "$SCRATCH/.github/workflows/lint.yml"
      When call gate pins
      The status should be failure
      The output should include 'set a version'
    End
    It 'rejects an hk package URL that names another release'
      sed -i '0,/v2.18.0\/hk@2.18.0/s//v2.15.0\/hk@2.15.0/' "$SCRATCH/src/Hooks.pkl"
      When call gate pins
      The status should be failure
      The output should include 'an hk package URL names'
    End
    It 'rejects a ShellSpec tag that is not an exact version'
      sed -i 's/^  SHELLSPEC_TAG: .*/  SHELLSPEC_TAG: latest/' "$SCRATCH/.github/workflows/test.yml"
      When call gate pins
      The status should be failure
      The output should include 'SHELLSPEC_TAG'
    End
    It 'rejects a ShellSpec commit that is not a full commit hash'
      sed -i 's/^  SHELLSPEC_COMMIT: .*/  SHELLSPEC_COMMIT: 0.28.1/' "$SCRATCH/.github/workflows/test.yml"
      When call gate pins
      The status should be failure
      The output should include 'SHELLSPEC_COMMIT'
    End
    It 'rejects an extension with no version'
      sed -i 's/"EditorConfig.EditorConfig@0.18.2"/"EditorConfig.EditorConfig"/' "$SCRATCH/.devcontainer/devcontainer.json"
      When call gate pins
      The status should be failure
      The output should include 'not pinned to a version'
    End
  End
End
