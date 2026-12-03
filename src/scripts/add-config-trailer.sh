#!/bin/sh
# Adds a Hooks-Config trailer holding the SHA-256 digest of hk.pkl at the
# repository root to the commit message file named by the first argument.
# Safe to run more than once: an existing Hooks-Config trailer is replaced.
set -eu

msg_file=${1:?usage: add-config-trailer.sh MESSAGE_FILE}
[ -f "$msg_file" ] || { echo "add-config-trailer: no such message file" >&2; exit 1; }

root=$(git rev-parse --show-toplevel)

if command -v sha256sum >/dev/null 2>&1; then
  digest=$(sha256sum "$root/hk.pkl")
else
  digest=$(shasum -a 256 "$root/hk.pkl")
fi
# Keep only the hex digest, dropping the file name.
digest=${digest%% *}

git interpret-trailers --in-place --if-exists replace \
  --trailer "Hooks-Config: $digest" "$msg_file"
