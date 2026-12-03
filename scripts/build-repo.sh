#!/usr/bin/env bash
# Build the flatpak (x86_64) into an ostree repo and update the repo metadata.
#
# Usage: scripts/build-repo.sh <manifest> <build-dir> <repo-dir>
# Env (optional):
#   GPG_KEY_ID    sign commits and summary with this key (unsigned when empty)
#   GNUPGHOME     keyring that holds GPG_KEY_ID (passed as --gpg-homedir)
#   FLATPAK_USER  1 = use the user installation for build dependencies (local builds);
#                 CI uses the image's system installation
#   PAGES_URL     base URL of the published site (for the repo icon)
#   HOMEPAGE_URL  project homepage stored in the repo summary
# Run from the directory that holds the manifest.
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <manifest> <build-dir> <repo-dir>" >&2
  exit 2
fi
manifest=$1
build_dir=$2
repo_dir=$3

PAGES_URL=${PAGES_URL:-https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/}
HOMEPAGE_URL=${HOMEPAGE_URL:-https://github.com/Sebreiro/firefox-dev-flatpak-sebreiro}

sign=()
if [[ -n "${GPG_KEY_ID:-}" ]]; then
  : "${GNUPGHOME:?GNUPGHOME is required when GPG_KEY_ID is set}"
  sign=(--gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GNUPGHOME")
  echo "build-repo: signing with $GPG_KEY_ID"
  # Fail fast, before a long build, if the key or the preset passphrase is not usable.
  if ! echo probe | gpg --homedir "$GNUPGHOME" --batch --pinentry-mode error \
      --local-user "$GPG_KEY_ID" --detach-sign > /dev/null; then
    echo "build-repo: cannot sign with $GPG_KEY_ID (gpg-agent or passphrase missing)" >&2
    exit 1
  fi
else
  echo "build-repo: building unsigned"
fi

install_args=()
if [[ "${FLATPAK_USER:-}" == 1 ]]; then
  install_args=(--user)
fi

flatpak-builder \
  --arch=x86_64 \
  --install-deps-from=flathub \
  "${install_args[@]}" \
  --disable-rofiles-fuse \
  --force-clean \
  --default-branch=master \
  "${sign[@]}" \
  --repo="$repo_dir" \
  "$build_dir" \
  "$manifest"

flatpak build-update-repo \
  "${sign[@]}" \
  --generate-static-deltas \
  --default-branch=master \
  --title="Firefox Developer Edition (unofficial)" \
  --homepage="$HOMEPAGE_URL" \
  --icon="${PAGES_URL}firefox-dev.png" \
  "$repo_dir"
