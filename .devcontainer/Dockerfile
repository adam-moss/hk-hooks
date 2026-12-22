# syntax=docker/dockerfile:1.29.0@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# check=error=true

# The development container for this repository: Debian with the pinned mise
# release, which installs every other tool from mise.lock when the container
# is created (postCreateCommand in devcontainer.json). ShellSpec is not a mise
# tool here; see docs/how-to/development.md for how the test suite finds it.

# By tag and digest: the tag says which release line, the digest which bytes.
# Renovate's dockerfile manager expands an ARG used in FROM, and renovate.json
# pins and raises the digest.
ARG DEBIAN_TAG=trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

FROM debian:${DEBIAN_TAG}

# hadolint ignore=DL3064 # "USERNAME" is a login name, not a credential
ARG USER_NAME=nonroot
ARG USER_UID=65532
ARG USER_GID=65532

# The mise release this image installs, pinned and verified below, rather than
# whatever the install script finds newest at build time. lint:pins reads this
# ARG by name and holds it to min_version in mise.toml and to the version that
# every workflow installs.
#
# The annotation is what Renovate reads: its dockerfile manager sees an ARG
# only when a FROM uses it, and this one builds a download URL instead.
# renovate: datasource=github-releases depName=jdx/mise
ARG MISE_TAG=2026.12.14

# Supplied by BuildKit. Both architectures are handled because this container
# is opened on Apple Silicon as well as on x86 runners.
ARG TARGETARCH

# Dev Container metadata (https://containers.dev/implementors/reference/#labels),
# applied automatically by Dev Container clients when this image is referenced.
LABEL devcontainer.metadata="[{\"containerUser\":\"nonroot\",\"remoteUser\":\"nonroot\"}]"

RUN --mount=type=cache,id=apt-cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,id=apt-lib,target=/var/lib/apt,sharing=locked \
  export DEBIAN_FRONTEND=noninteractive \
  && apt-get update \
  && apt-get full-upgrade --yes \
  && apt-get autoremove --yes

# The package's install runs update-ca-certificates, which adds any certificate
# placed in usr/local/share/ca-certificates/ beside this file to the system
# bundle, so a build behind a proxy that re-signs TLS with a local authority
# can still verify what it downloads. The directory holds no certificate in
# the repository; see the README there.
# hadolint ignore=DL3008 # Debian's archive holds one version per package, so a pin fails at its next update
RUN --mount=type=bind,source=usr/local/share/ca-certificates,target=/usr/local/share/ca-certificates,readonly \
  --mount=type=cache,id=apt-cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,id=apt-lib,target=/var/lib/apt,sharing=locked \
  export DEBIAN_FRONTEND=noninteractive \
  && apt-get install --no-install-recommends --yes \
  ca-certificates

# hadolint ignore=DL3008 # Debian's archive holds one version per package, so a pin fails at its next update
RUN --mount=type=cache,id=apt-cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,id=apt-lib,target=/var/lib/apt,sharing=locked \
  export DEBIAN_FRONTEND=noninteractive \
  && groupadd --gid "${USER_GID}" "${USER_NAME}" \
  && useradd -l -m -s /bin/bash -u "${USER_UID}" -g "${USER_GID}" "${USER_NAME}" \
  && chown -R "${USER_NAME}:${USER_NAME}" "/home/${USER_NAME}/" \
  && chmod -R 0755 "/home/${USER_NAME}/"

# hadolint ignore=DL3008 # Debian's archive holds one version per package, so a pin fails at its next update
RUN --mount=type=cache,id=apt-cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,id=apt-lib,target=/var/lib/apt,sharing=locked \
  export DEBIAN_FRONTEND=noninteractive \
  && apt-get install --no-install-recommends --yes \
  locales \
  && echo "en_GB.UTF-8 UTF-8" >> /etc/locale.gen \
  && locale-gen

ENV LANG=en_GB.UTF-8
ENV LANGUAGE=en_GB:en
ENV LC_ALL=en_GB.UTF-8

RUN ln -snf /usr/share/zoneinfo/Europe/London /etc/localtime

ENV TZ=Europe/London

# hadolint ignore=DL3008 # Debian's archive holds one version per package, so a pin fails at its next update
RUN --mount=type=cache,id=apt-cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,id=apt-lib,target=/var/lib/apt,sharing=locked \
  export DEBIAN_FRONTEND=noninteractive \
  && apt-get install --no-install-recommends --yes \
  # Git essentials
  git openssh-client gnupg2 \
  # Signature verification, for the mise release installed below
  minisign \
  # The shells that the ShellSpec suite runs under, besides sh and bash
  zsh \
  # Network utilities
  iproute2 curl \
  # System monitoring utilities
  procps lsof psmisc \
  # Archive utilities
  unzip bzip2 xz-utils zip \
  # File utilities
  less jq vim-tiny \
  # Misc
  bash-completion lsb-release man-db manpages

# The workspace is bind-mounted beneath /workspaces/, and Docker creates a
# missing parent as root, so it is made and owned here.
RUN mkdir -p /workspaces/ \
  && chown -R "${USER_NAME}:${USER_NAME}" /workspaces/ \
  && chmod -R 0755 /workspaces/

# Every path devcontainer.json mounts a volume over is created and owned HERE.
# Docker creates a missing mount point as root, so a volume over a path this
# image never made comes up unwritable by ${USER_NAME} and mise fails on its
# own cache. lint:pins checks this pairing.
RUN mkdir -p \
      /home/${USER_NAME}/.cache/mise \
      /home/${USER_NAME}/.local/share/mise \
      /var/cache/apt/archives \
  && chown -R "${USER_NAME}:${USER_NAME}" \
      /home/${USER_NAME}/.cache \
      /home/${USER_NAME}/.local \
      /var/cache/apt/archives

WORKDIR /workspaces/

COPY --chmod=0555 --chown=root:root \
  usr/local/bin/docker-entrypoint \
  /usr/local/bin/

# Install mise from a pinned release, verifying it against the checksum file
# published with that release, and that file against mise's signature.
#
# The checksum file alone proves only that the download arrived intact: it
# comes from the same release as the archive, so anyone able to replace one
# could replace both. The minisign signature is made with mise's key, which no
# release carries; the key is written here so that a release cannot supply its
# own. It is the key in `minisign.pub` at the root of the jdx/mise repository,
# the one the pinned jdx/mise-action verifies with in CI. If mise rotates it,
# this build fails until the new key is checked and written here.
#
# `awk '$2 == f'` selects one line by exact file name, and `[ -n "${expected}" ]`
# makes an unmatched name fail here: an empty selection would otherwise verify
# nothing and still exit 0.
RUN case "${TARGETARCH}" in \
      amd64) mise_arch=linux-x64 ;; \
      arm64) mise_arch=linux-arm64 ;; \
      *) echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac \
  && mise_key="RWTC3g8W3z4RZK3V3qv7fa1QY4JEWyBtqIHW+85QlJpZc5yG+uNYNBSZ" \
  && tmp="$(mktemp -d)" \
  && curl -fsSL -o "${tmp}/mise.tar.gz" \
      "https://github.com/jdx/mise/releases/download/v${MISE_TAG}/mise-v${MISE_TAG}-${mise_arch}.tar.gz" \
  && curl -fsSL -o "${tmp}/SHASUMS256.txt" \
      "https://github.com/jdx/mise/releases/download/v${MISE_TAG}/SHASUMS256.txt" \
  && curl -fsSL -o "${tmp}/SHASUMS256.txt.minisig" \
      "https://github.com/jdx/mise/releases/download/v${MISE_TAG}/SHASUMS256.txt.minisig" \
  && minisign -V -P "${mise_key}" -m "${tmp}/SHASUMS256.txt" -x "${tmp}/SHASUMS256.txt.minisig" \
  && ( cd "${tmp}" \
       && expected="$(awk -v f="./mise-v${MISE_TAG}-${mise_arch}.tar.gz" \
                          '$2 == f { print $1 }' SHASUMS256.txt)" \
       && [ -n "${expected}" ] \
       && echo "${expected}  mise.tar.gz" | sha256sum -c - ) \
  && tar -xzf "${tmp}/mise.tar.gz" -C "${tmp}" \
  && install -m 0755 "${tmp}/mise/bin/mise" /usr/local/bin/mise \
  && rm -rf "${tmp}" \
  && mise --version

USER ${USER_NAME}

ENV PATH=/home/${USER_NAME}/.local/share/mise/shims:$PATH

ENTRYPOINT ["docker-entrypoint"]
