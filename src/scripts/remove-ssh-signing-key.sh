#!/bin/sh
# Removes the SSH key named by git config user.signingKey from ssh-agent when
# it is an SSH public key that is loaded. It is a no-op in every other case,
# which matters because a rebase pick runs post-commit without the add step.
set -eu

name=remove-ssh-signing-key
nl='
'

signing_key=$(git config user.signingKey || true)
[ -n "$signing_key" ] || exit 0

# Only the key types that OpenSSH accepts for signing are handled.
case $signing_key in
  ssh-rsa* | \
    ecdsa-sha2-nistp256* | \
    ecdsa-sha2-nistp384* | \
    ecdsa-sha2-nistp521* | \
    ssh-ed25519* | \
    sk-ecdsa-sha2-nistp256@openssh.com* | \
    sk-ssh-ed25519@openssh.com*) ;;
  *) exit 0 ;;
esac

# ssh-add -L exits non-zero when the agent holds no keys.
loaded=$(ssh-add -L 2>/dev/null || true)
case $loaded in
  *"$signing_key"*) ;;
  *) exit 0 ;;
esac

# The key is data: -F matches it as a fixed string and -e keeps it from being
# read as an option. Only public key files are searched.
matches=$(grep -l -F -r --include='*.pub' -e "$signing_key" "$HOME/.ssh" 2>/dev/null || true)
case $matches in
  '')
    echo "$name: no public key file under $HOME/.ssh holds user.signingKey, not removing" >&2
    exit 0
    ;;
  *"$nl"*)
    echo "$name: more than one file under $HOME/.ssh holds user.signingKey, not removing any" >&2
    exit 0
    ;;
esac

private_key_file=${matches%.pub}
if [ ! -f "$private_key_file" ]; then
  echo "$name: private key file $private_key_file does not exist, not removing" >&2
  exit 0
fi

ssh-add -d "$private_key_file"
