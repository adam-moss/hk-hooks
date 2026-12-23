#!/usr/bin/env bash
# [MISE] description="Check that every tool, action, and image is pinned, and that the pins agree"
#
# A pin that is not exact is a gate whose verdict depends on the day it ran.
# This checks, and counts, six things:
#
# - Every tool in mise.toml, and in mise.devcontainer.toml, which holds the
#   tools that only the development container's build needs, is pinned to an
#   exact version, never `latest`.
# - `locked_verify_provenance = true` is set, so the lockfile's provenance
#   record is checked and not only written.
# - min_version in mise.toml, MISE_TAG in the Dockerfile, and the `version:`
#   of every mise-action step in the workflows are the same release. The one
#   workflow that tests the newest mise is the exception, and must set none.
# - Every `uses:` in the workflows names a full 40-character commit.
# - The Dockerfile pins its syntax image and its base image by digest.
# - Every hk package URL in src, spec, tests, and README.md names the release
#   that mise.toml pins. docs/reference/hk-behaviour.md is left alone: it records what
#   earlier releases did.
# - devcontainer.json pins every extension to a version, drops all
#   capabilities, forbids new privileges, and every volume it mounts is a path
#   that the Dockerfile creates.
#
# The exact-version rule is proven on a sample before it is believed.
set -euo pipefail

# The script's own location, and nothing else: mise exports MISE_PROJECT_ROOT
# into a task's environment and every child inherits it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${ROOT}"

fail=0
problem() {
  echo "FAIL: $*" >&2
  fail=1
}

# is_exact_version <text>: succeeds for 1.2.3 and 2026.12.14, fails for latest,
# ranges, and prefixes.
is_exact_version() {
  [[ "$1" =~ ^[0-9]+(\.[0-9]+)+$ ]]
}

# The rule is believed only once it has refused what it exists to refuse.
for bad in latest "^1.2.3" "~1.2" "1" ">=1.0" ""; do
  if is_exact_version "${bad}"; then
    echo "FAIL: the exact-version rule accepted '${bad}', so it checks nothing" >&2
    exit 1
  fi
done
for good in 0.33.2 2026.12.14 1.2.3; do
  if ! is_exact_version "${good}"; then
    echo "FAIL: the exact-version rule refused '${good}'" >&2
    exit 1
  fi
done

# region Tools in mise.toml and mise.devcontainer.toml
tools=0
for config in mise.toml mise.devcontainer.toml; do
  in_tools=0
  while IFS= read -r line; do
    case "${line}" in
      "[tools]") in_tools=1; continue ;;
      "["*) in_tools=0; continue ;;
    esac
    [ "${in_tools}" -eq 1 ] || continue
    case "${line}" in
      "" | "#"*) continue ;;
    esac
    name="${line%%=*}"
    name="${name% }"
    value="${line#*=}"
    value="${value# }"
    # A table value, `{ version = "x" }`, carries its version in a field.
    if [[ "${value}" == "{"* ]]; then
      version="$(printf '%s\n' "${value}" | sed -n 's/.*version *= *"\([^"]*\)".*/\1/p')"
    else
      version="${value//\"/}"
    fi
    tools=$((tools + 1))
    if ! is_exact_version "${version}"; then
      problem "${config} pins ${name} to '${version}', which is not an exact version"
    fi
  done <"${config}"
done
if [ "${tools}" -eq 0 ]; then
  problem "mise.toml has no tool, so this check would measure nothing"
fi
if ! grep -qx 'locked_verify_provenance = true' mise.toml; then
  problem "mise.toml does not set locked_verify_provenance = true"
fi
# endregion

# region The mise release
min_version="$(sed -n 's/^min_version = "\(.*\)"$/\1/p' mise.toml)"
if ! is_exact_version "${min_version}"; then
  problem "mise.toml has no exact min_version"
fi
mise_tag="$(sed -n 's/^ARG MISE_TAG=\(.*\)$/\1/p' .devcontainer/Dockerfile)"
if [ "${mise_tag}" != "${min_version}" ]; then
  problem "MISE_TAG in the Dockerfile is '${mise_tag}' where min_version is '${min_version}'"
fi
# One workflow installs the newest mise on purpose, to find a release that
# cannot read this repository before anyone upgrades to it. It is the only
# file allowed to name no version, and it is checked on its own below.
latest_workflow=.github/workflows/scheduled-mise-latest.yml
floor_workflows=()
for workflow in .github/workflows/*.yml; do
  [ "${workflow}" = "${latest_workflow}" ] || floor_workflows+=("${workflow}")
done
mise_steps=0
while IFS= read -r line; do
  mise_steps=$((mise_steps + 1))
  version="${line##*version: }"
  if [ "${version}" != "${min_version}" ]; then
    problem "a workflow installs mise ${version} where min_version is '${min_version}'"
  fi
done < <(grep -h -A2 'uses: jdx/mise-action@' "${floor_workflows[@]}" | grep 'version:' || true)
if [ "${mise_steps}" -eq 0 ]; then
  problem "no workflow installs mise through jdx/mise-action, so the versions cannot be compared"
fi
# A step with no version would install the latest mise and never be counted
# above, so the steps that use the action are counted on their own.
mise_uses=0
while IFS= read -r _; do
  mise_uses=$((mise_uses + 1))
done < <(grep -h 'uses: jdx/mise-action@' "${floor_workflows[@]}" || true)
if [ "${mise_uses}" -ne "${mise_steps}" ]; then
  problem "${mise_uses} workflow step(s) use jdx/mise-action, but only ${mise_steps} set a version"
fi
# The exception holds only while it is one: the workflow that installs the
# newest mise sets no version, and still installs mise through the action.
if [ -f "${latest_workflow}" ]; then
  # The whole step, not a window of lines after it: a key may come in any order.
  if awk '
    /uses: jdx\/mise-action@/ { on = 1; next }
    on && /^      - / { on = 0 }
    on && /^[[:space:]]+version:/ { found = 1 }
    END { exit !found }
  ' "${latest_workflow}"; then
    problem "${latest_workflow} pins a mise version, so it no longer tests the newest release"
  fi
  if ! grep -q 'uses: jdx/mise-action@' "${latest_workflow}"; then
    problem "${latest_workflow} does not install mise through jdx/mise-action"
  fi
fi
# endregion

# region Actions
actions=0
while IFS= read -r ref; do
  actions=$((actions + 1))
  if [[ ! "${ref}" =~ @[0-9a-f]{40}([[:space:]]|$) ]]; then
    problem "a workflow step is not pinned to a full commit: ${ref}"
  fi
done < <(grep -h -E '^[[:space:]-]*uses:' .github/workflows/*.yml | sed 's/^[[:space:]-]*uses:[[:space:]]*//')
if [ "${actions}" -eq 0 ]; then
  problem "no workflow uses an action, so this check would measure nothing"
fi
# endregion

# region The hk release
hk_version="$(sed -n 's/^hk = "\(.*\)"$/\1/p' mise.toml)"
if ! is_exact_version "${hk_version}"; then
  problem "mise.toml has no exact hk version"
fi
hk_urls=0
while IFS= read -r url; do
  hk_urls=$((hk_urls + 1))
  if [ "${url}" != "releases/download/v${hk_version}/hk@${hk_version}" ]; then
    problem "an hk package URL names ${url}, where mise.toml pins ${hk_version}"
  fi
done < <(git grep -hoE 'releases/download/v[0-9]+\.[0-9]+\.[0-9]+/hk@[0-9]+\.[0-9]+\.[0-9]+' -- src spec tests README.md || true)
if [ "${hk_urls}" -eq 0 ]; then
  problem "no hk package URL was found, so this check would measure nothing"
fi
# endregion

# region Images
images=0
if ! grep -q '^# syntax=docker/dockerfile:[0-9.]*@sha256:[0-9a-f]\{64\}$' .devcontainer/Dockerfile; then
  problem "the Dockerfile syntax image is not pinned by digest"
else
  images=$((images + 1))
fi
if ! grep -q '^ARG DEBIAN_TAG=[a-z0-9.-]*@sha256:[0-9a-f]\{64\}$' .devcontainer/Dockerfile; then
  problem "the Dockerfile base image is not pinned by digest"
else
  images=$((images + 1))
fi
# endregion

# region The development container
extensions=0
while IFS= read -r ext; do
  extensions=$((extensions + 1))
  if [[ ! "${ext}" =~ ^[A-Za-z0-9.-]+\.[A-Za-z0-9.-]+@[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    problem "devcontainer.json extension '${ext}' is not pinned to a version"
  fi
done < <(sed -n 's/^[[:space:]]*"\([A-Za-z0-9.-]*\.[A-Za-z0-9.-]*\(@[^"]*\)\?\)",\?$/\1/p' .devcontainer/devcontainer.json)
if [ "${extensions}" -eq 0 ]; then
  problem "devcontainer.json lists no extension, so this check would measure nothing"
fi
if ! grep -q '"--cap-drop", "ALL"' .devcontainer/devcontainer.json; then
  problem "devcontainer.json does not drop all capabilities"
fi
if ! grep -q '"no-new-privileges"' .devcontainer/devcontainer.json; then
  problem "devcontainer.json does not set no-new-privileges"
fi
mounts=0
while IFS= read -r target; do
  mounts=$((mounts + 1))
  # The Dockerfile names the home directory as ${USER_NAME}; the mount names it
  # as nonroot.
  expected="${target//\/home\/nonroot/\/home\/\$\{USER_NAME\}}"
  if ! grep -qF -- "${expected}" .devcontainer/Dockerfile; then
    problem "devcontainer.json mounts a volume at ${target}, which the Dockerfile never creates"
  fi
done < <(sed -n 's/.*target=\(\/[^,]*\),type=volume.*/\1/p' .devcontainer/devcontainer.json)
# endregion

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ${tools} tool(s), ${hk_urls} hk URL(s), ${mise_steps} mise step(s), ${actions} action(s), ${images} image(s), ${extensions} extension(s), and ${mounts} volume(s) pinned and in agreement"
