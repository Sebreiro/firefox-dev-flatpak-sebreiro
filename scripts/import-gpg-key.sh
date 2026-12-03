#!/usr/bin/env bash
# Import the repo signing key into GNUPGHOME and preset its passphrase in gpg-agent, so that
# ostree/flatpak can sign through GPGME without a prompt.
#
# Env (required): GNUPGHOME, GPG_PRIVATE_KEY (ASCII-armored secret key), GPG_PASSPHRASE.
# Env (optional): GITHUB_ENV; when set, GNUPGHOME, GPG_KEY_ID and GPG_FPR are appended to it.
# Stdout: exactly two lines, GPG_KEY_ID=<16-hex> and GPG_FPR=<40-hex>. Never prints secrets.
# GNUPGHOME must be a short path (gpg-agent's socket path is limited to ~107 characters).
set -euo pipefail

: "${GNUPGHOME:?GNUPGHOME is required}"
: "${GPG_PRIVATE_KEY:?GPG_PRIVATE_KEY is required}"
: "${GPG_PASSPHRASE:?GPG_PASSPHRASE is required}"
export GNUPGHOME

install -d -m 700 "$GNUPGHOME"
printf '%s\n' allow-preset-passphrase 'max-cache-ttl 86400' > "$GNUPGHOME/gpg-agent.conf"
# Restart the agent in case one already runs for this home, so it reads the new config.
gpgconf --kill gpg-agent >/dev/null 2>&1 || true

printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --quiet --import >/dev/null 2>&1 || {
  echo "import-gpg-key: gpg --import of GPG_PRIVATE_KEY failed" >&2
  exit 1
}

listing=$(gpg --batch --with-colons --with-keygrip --list-secret-keys)
GPG_KEY_ID=$(awk -F: '$1=="sec"{print $5; exit}' <<<"$listing")
GPG_FPR=$(awk -F: '$1=="fpr"{print $10; exit}' <<<"$listing")
if [[ ! "$GPG_KEY_ID" =~ ^[0-9A-F]{16}$ || ! "$GPG_FPR" =~ ^[0-9A-F]{40}$ ]]; then
  echo "import-gpg-key: no secret key found after import" >&2
  exit 1
fi

preset="$(gpgconf --list-dirs libexecdir)/gpg-preset-passphrase"
grips=$(awk -F: '$1=="grp"{print $10}' <<<"$listing")
for grip in $grips; do
  printf '%s' "$GPG_PASSPHRASE" | "$preset" --preset "$grip"
done

echo "GPG_KEY_ID=$GPG_KEY_ID"
echo "GPG_FPR=$GPG_FPR"

if [[ -n "${GITHUB_ENV:-}" ]]; then
  {
    echo "GNUPGHOME=$GNUPGHOME"
    echo "GPG_KEY_ID=$GPG_KEY_ID"
    echo "GPG_FPR=$GPG_FPR"
  } >> "$GITHUB_ENV"
fi
