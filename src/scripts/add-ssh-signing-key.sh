#!/bin/sh
# Adds the SSH key named by git config user.signingKey to ssh-agent when it is
# an SSH public key that is not already loaded. A GPG key id, an unset key,
# an unknown key, and an ambiguous key are reported and leave the agent alone.
# ssh-add may prompt for a passphrase; the prompt is not suppressed.
set -eu

name=add-ssh-signing-key
nl='
'

signing_key=$(git config user.signingKey || true)
if [ -z "$signing_key" ]; then
  echo "$name: user.signingKey is not set, nothing to add" >&2
  exit 0
fi

# Only the key types that OpenSSH accepts for signing are handled.
case $signing_key in
  ssh-rsa* | \
    ecdsa-sha2-nistp256* | \
    ecdsa-sha2-nistp384* | \
    ecdsa-sha2-nistp521* | \
    ssh-ed25519* | \
    sk-ecdsa-sha2-nistp256@openssh.com* | \
    sk-ssh-ed25519@openssh.com*) ;;
  *)
    echo "$name: user.signingKey is not an SSH public key, nothing to add" >&2
    exit 0
    ;;
esac

# ssh-add -L exits non-zero when the agent holds no keys.
loaded=$(ssh-add -L 2>/dev/null || true)
case $loaded in
  *"$signing_key"*) exit 0 ;;
esac

# The key is data: -F matches it as a fixed string and -e keeps it from being
# read as an option. Only public key files are searched.
matches=$(grep -l -F -r --include='*.pub' -e "$signing_key" "$HOME/.ssh" 2>/dev/null || true)
case $matches in
  '')
    echo "$name: no public key file under $HOME/.ssh holds user.signingKey, nothing to add" >&2
    exit 0
    ;;
  *"$nl"*)
    echo "$name: more than one file under $HOME/.ssh holds user.signingKey, not adding any" >&2
    exit 0
    ;;
esac

private_key_file=${matches%.pub}
if [ ! -f "$private_key_file" ]; then
  echo "$name: private key file $private_key_file does not exist, nothing to add" >&2
  exit 0
fi

if [ "$(uname)" = "Darwin" ]; then
  ssh-add -q --apple-use-keychain "$private_key_file"
else
  ssh-add -q "$private_key_file"
fi
