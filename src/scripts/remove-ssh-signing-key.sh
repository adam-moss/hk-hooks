#!/bin/sh
# Removes the SSH key named by git config user.signingKey from ssh-agent when
# it is an SSH public key that is loaded. It is a no-op in every other case,
# which matters because a rebase pick runs post-commit without the add step.
#
# user.signingKey is read as add-ssh-signing-key.sh reads it: the public key
# text, the public key text after the prefix key::, or the path to a .pub
# file. A key is matched by its type and key data only, so a comment that
# differs from the loaded key's comment does not matter.
set -eu

name=remove-ssh-signing-key
nl='
'

signing_key=$(git config user.signingKey || true)
[ -n "$signing_key" ] || exit 0

key_file=
case $signing_key in
  key::*) signing_key=${signing_key#key::} ;;
  *.pub)
    key_file=$signing_key
    case $key_file in
      \~/*) key_file="$HOME/${key_file#\~/}" ;;
    esac
    [ -f "$key_file" ] || exit 0
    signing_key=$(sed -n 1p "$key_file")
    ;;
esac

# The key type and the key data, without the comment.
key_type=${signing_key%%[[:space:]]*}
key_data=${signing_key#"$key_type"}
key_data=${key_data#"${key_data%%[![:space:]]*}"}
key_data=${key_data%%[[:space:]]*}

# Only the key types that OpenSSH accepts for signing are handled.
case $key_type in
  ssh-rsa | \
    ecdsa-sha2-nistp256 | \
    ecdsa-sha2-nistp384 | \
    ecdsa-sha2-nistp521 | \
    ssh-ed25519 | \
    sk-ecdsa-sha2-nistp256@openssh.com | \
    sk-ssh-ed25519@openssh.com) ;;
  *) exit 0 ;;
esac
[ -n "$key_data" ] || exit 0
key_id="$key_type $key_data"

# ssh-add -L exits non-zero when the agent holds no keys. The key id travels
# in the environment, so awk does not read escapes in it.
loaded=$(ssh-add -L 2>/dev/null || true)
if ! printf '%s\n' "$loaded" | KEY_ID=$key_id awk '($1 " " $2) == ENVIRON["KEY_ID"] { found = 1 } END { exit !found }'; then
  exit 0
fi

if [ -n "$key_file" ]; then
  private_key_file=${key_file%.pub}
else
  # The key is data: -F matches it as a fixed string and -e keeps it from
  # being read as an option. Only public key files are searched.
  matches=$(grep -l -F -r --include='*.pub' -e "$key_id" "$HOME/.ssh" 2>/dev/null || true)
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
fi

if [ ! -f "$private_key_file" ]; then
  echo "$name: private key file $private_key_file does not exist, not removing" >&2
  exit 0
fi

ssh-add -d "$private_key_file"
