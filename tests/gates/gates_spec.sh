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

# task <path>: run the task script .mise/tasks/<path>.sh over the scratch copy
# as it stands. Nothing is staged first, because tree:unchanged reads the
# difference between the working tree and the index.
task() {
  (cd "$SCRATCH" && PATH="$GATE_PATH:$PATH" ".mise/tasks/$1.sh" 2>&1)
}

# The marketplace stand-in: start it for the scratch copy's devcontainer.json,
# with an optional extension that has a later release, and keep its address.
# The proxy variables are cleared for the calls to it, which would otherwise be
# sent to a proxy that cannot reach 127.0.0.1.
start_marketplace() {
  STUB_DIR=$(mktemp -d) || return 1
  python3 "$SHELLSPEC_PROJECT_ROOT/tests/gates/marketplace_stub.py" \
    --config "$SCRATCH/.devcontainer/devcontainer.json" \
    --port-file "$STUB_DIR/port" ${1:+--newer "$1"} >/dev/null 2>&1 &
  STUB_PID=$!
  i=0
  while [ ! -s "$STUB_DIR/port" ] && [ "$i" -lt 100 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  [ -s "$STUB_DIR/port" ] || return 1
  STUB_URL="http://127.0.0.1:$(cat "$STUB_DIR/port")/"
}

stop_marketplace() {
  [ -n "${STUB_PID:-}" ] && kill "$STUB_PID" 2>/dev/null
  [ -n "${STUB_DIR:-}" ] && rm -rf "$STUB_DIR"
  STUB_PID=''
  return 0
}

# extensions <args>: run devcontainer:extensions over the scratch copy, asking
# the marketplace at $STUB_URL.
extensions() {
  (cd "$SCRATCH" && no_proxy=127.0.0.1 NO_PROXY=127.0.0.1 EXTENSIONS_QUERY_URL="$STUB_URL" \
    PATH="$GATE_PATH:$PATH" .mise/tasks/devcontainer/extensions.py "$@" 2>&1)
}

# The watchdog asks gh for the last successful run of each scheduled workflow.
# A stand-in gh answers from one file per workflow, named for it, and holds the
# timestamp that run is to have; a workflow with no file has never succeeded.
make_fake_gh() {
  FAKE_GH=$(mktemp -d) || return 1
  mkdir -p "$FAKE_GH/bin" "$FAKE_GH/runs" || return 1
  cat >"$FAKE_GH/bin/gh" <<'GH'
#!/bin/sh
if [ "$1" = "--version" ]; then echo "gh version fake"; exit 0; fi
workflow=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "--workflow" ]; then workflow="$2"; fi
  shift
done
[ -f "$FAKE_GH_RUNS/$workflow" ] && cat "$FAKE_GH_RUNS/$workflow"
exit 0
GH
  chmod +x "$FAKE_GH/bin/gh"
}

drop_fake_gh() {
  [ -n "${FAKE_GH:-}" ] && rm -rf "$FAKE_GH"
  return 0
}

# watched_workflows: the workflow files that declare a schedule, other than
# the watchdog's own.
watched_workflows() {
  for f in "$SCRATCH"/.github/workflows/*.yml; do
    [ "${f##*/}" = scheduled-watchdog.yml ] && continue
    grep -q '^[[:space:]]*schedule:' "$f" && echo "${f##*/}"
  done
}

# succeeded_days_ago <days>: every watched workflow last succeeded that long ago.
succeeded_days_ago() {
  for name in $(watched_workflows); do
    date -u -d "$1 days ago" +%Y-%m-%dT%H:%M:%SZ >"$FAKE_GH/runs/$name"
  done
}

watchdog() {
  (cd "$SCRATCH" && FAKE_GH_RUNS="$FAKE_GH/runs" GITHUB_REPOSITORY=example/repo \
    PATH="$FAKE_GH/bin:$GATE_PATH:$PATH" scripts/scheduled-watchdog.sh 2>&1)
}

# The history scan needs a repository with commits, which the scratch copy
# above does not have, so it gets one of its own: the scan, what it reads, and
# one commit. A token is built from fragments at run time, so that this file
# holds none for lint:secrets to find.
make_history() {
  HISTORY=$(mktemp -d) || return 1
  [ -n "$HISTORY" ] && [ "$HISTORY" != / ] || return 1
  SHALLOW=$(mktemp -d) || return 1
  mkdir -p "$HISTORY/.mise/tasks/security" "$HISTORY/scripts" || return 1
  cp "$SHELLSPEC_PROJECT_ROOT/.mise/tasks/security/secrets-history.sh" "$HISTORY/.mise/tasks/security/" || return 1
  cp "$SHELLSPEC_PROJECT_ROOT/scripts/require-tool.sh" "$HISTORY/scripts/" || return 1
  cp "$SHELLSPEC_PROJECT_ROOT/.betterleaks.toml" "$HISTORY/" || return 1
  git -C "$HISTORY" init -q || return 1
  history_commit 'chore: start'
}

history_commit() {
  git -C "$HISTORY" add -A || return 1
  git -C "$HISTORY" -c user.name=Test -c user.email=test@example.invalid \
    -c commit.gpgsign=false commit -q --allow-empty -m "$1"
}

drop_history() {
  [ -n "${HISTORY:-}" ] && rm -rf "$HISTORY"
  [ -n "${SHALLOW:-}" ] && rm -rf "$SHALLOW"
}

history_token() {
  printf '%s%s%s' 'ghp_' 'Zq3vT8kLm2Xw9Rb4Yc7Nd1Pf6Gh5Js0' 'Kt2Ex'
}

# history_scan <directory>: run the history scan in a directory.
history_scan() {
  (cd "$1" && PATH="$GATE_PATH:$PATH" ".mise/tasks/security/secrets-history.sh" 2>&1)
}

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
    It 'rejects a job that runs a task and does not end with tree:unchanged'
      sed -i 's#run: mise run tree:unchanged#run: echo skipped#' "$SCRATCH/.github/workflows/lint.yml"
      When call gate workflows
      The status should be failure
      The output should include "does not end with 'mise run tree:unchanged'"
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
    It 'rejects a development container tool pinned to latest'
      sed -i 's/^devcontainer-cli = ".*"/devcontainer-cli = "latest"/' "$SCRATCH/mise.devcontainer.toml"
      When call gate pins
      The status should be failure
      The output should include 'mise.devcontainer.toml pins devcontainer-cli'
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
    It 'rejects the newest-mise workflow when it pins a version'
      sed -i 's/^          cache: false$/          cache: false\n          version: 2026.12.14/' "$SCRATCH/.github/workflows/scheduled-mise-latest.yml"
      When call gate pins
      The status should be failure
      The output should include 'no longer tests the newest release'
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
    It 'rejects an extension with no version'
      sed -i 's/"EditorConfig.EditorConfig@0.18.2"/"EditorConfig.EditorConfig"/' "$SCRATCH/.devcontainer/devcontainer.json"
      When call gate pins
      The status should be failure
      The output should include 'not pinned to a version'
    End
  End

  Describe 'the scheduled workflow watchdog'
    BeforeEach 'make_fake_gh'
    AfterEach 'drop_fake_gh'
    It 'passes when every scheduled workflow succeeded recently'
      succeeded_days_ago 1
      When call watchdog
      The status should be success
      The output should include 'all'
      The output should include 'scheduled workflow(s) succeeded on main within 8 day(s)'
    End
    It 'rejects a scheduled workflow that has never succeeded'
      succeeded_days_ago 1
      rm "$FAKE_GH/runs/scheduled-secrets.yml"
      When call watchdog
      The status should be failure
      The output should include 'scheduled-secrets.yml has never succeeded on main'
    End
    It 'rejects a success older than eight days'
      succeeded_days_ago 9
      When call watchdog
      The status should be failure
      The output should include 'have not succeeded within 8 day(s)'
    End
    It 'rejects a repository with no scheduled workflow'
      sed -i '/^[[:space:]]*schedule:/d' "$SCRATCH"/.github/workflows/*.yml
      When call watchdog
      The status should be failure
      The output should include 'no scheduled workflow was found'
    End
  End

  Describe 'devcontainer:extensions'
    AfterEach 'stop_marketplace'
    It 'passes when every pin is the latest stable release'
      start_marketplace
      When call extensions
      The status should be success
      The output should include 'OK: all'
    End
    It 'rejects a pin that is behind, and ignores a later pre-release'
      start_marketplace EditorConfig.EditorConfig
      When call extensions
      The status should be failure
      The output should include 'EditorConfig.EditorConfig@0.18.2: behind its latest stable release, 0.18.3'
    End
    It 'raises a pin that is behind when told to write'
      start_marketplace EditorConfig.EditorConfig
      extensions_write() {
        extensions --write
        grep -c 'EditorConfig.EditorConfig@0.18.3' "$SCRATCH/.devcontainer/devcontainer.json"
      }
      When call extensions_write
      The status should be success
      The output should include 'raised EditorConfig.EditorConfig from 0.18.2 to 0.18.3'
    End
    It 'fails when the marketplace cannot be reached'
      STUB_URL='http://127.0.0.1:1/'
      When call extensions
      The status should be failure
      The output should include 'the marketplace could not be reached'
    End
  End

  Describe 'tree:unchanged'
    It 'passes when no task changed the tree'
      When call task tree/unchanged
      The status should be success
      The output should include 'OK:'
    End
    It 'rejects a tracked file that a task rewrote'
      printf '\nrewritten by a task\n' >>"$SCRATCH/README.md"
      When call task tree/unchanged
      The status should be failure
      The output should include 'a task changed tracked file(s)'
    End
    It 'rejects a file that a task left behind'
      printf 'left behind\n' >"$SCRATCH/left-behind.txt"
      When call task tree/unchanged
      The status should be failure
      The output should include 'a task left file(s)'
    End
  End
End

Describe 'security:secrets-history'
  BeforeEach 'make_history'
  AfterEach 'drop_history'

  It 'passes over a clean history'
    When call history_scan "$HISTORY"
    The status should be success
    The output should include 'found no secret in all 1 commit(s)'
  End
  It 'finds a secret that a later commit deleted'
    printf 'token = "%s"\n' "$(history_token)" >"$HISTORY/settings.txt"
    history_commit 'chore: add settings'
    rm "$HISTORY/settings.txt"
    history_commit 'chore: remove settings'
    When call history_scan "$HISTORY"
    The status should be failure
    The output should include 'betterleaks reported a secret'
  End
  It 'finds a secret that was pasted into a commit message'
    history_commit "chore: token $(history_token)"
    When call history_scan "$HISTORY"
    The status should be failure
    The output should include 'betterleaks reported a secret'
  End
  It 'refuses a shallow clone'
    history_commit 'chore: second'
    git clone --quiet --depth=1 "file://$HISTORY" "$SHALLOW/clone"
    When call history_scan "$SHALLOW/clone"
    The status should be failure
    The output should include 'this clone is shallow'
  End
End
