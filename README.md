### Unofficial Firefox Developer Edition flatpak

The flatpak repository is published on GitHub Pages:
https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/

Only x86_64 is built.

## Install

1. Install [flatpak](https://flatpak.org/setup/) (>=0.11.1), [xdg-desktop-portal](https://github.com/flatpak/xdg-desktop-portal) and its [backends](https://github.com/flatpak/xdg-desktop-portal#using-portals). Latest versions are preferred.

2. Add the [Flathub](https://flathub.org/setup) repository if absent

3. Install this package

```bash
# System
flatpak install https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/firefox-dev.flatpakref

# User
flatpak install --user https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/firefox-dev.flatpakref
```

Alternatively, add the repository first and install from it (add `--user` to both commands for a
user install):

```bash
flatpak remote-add --if-not-exists firefoxdev-origin https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/firefox-dev.flatpakrepo
flatpak install firefoxdev-origin org.mozilla.FirefoxDev
```

## Move an existing install to the new repo

Installs made from the old repository keep the remote name `firefoxdev-origin` and the branch
`master`, so they update in place once the remote points at the new URL and trusts the new signing
key. Download the key from the published flatpakref, then repoint the remote and update:

```bash
curl -sL https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/firefox-dev.flatpakref \
  | sed -n 's/^GPGKey=//p' | base64 -d > firefoxdev.gpg

flatpak remote-modify --url=https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/ --gpg-import=firefoxdev.gpg firefoxdev-origin
flatpak update org.mozilla.FirefoxDev
```

For a user install, add `--user` to `flatpak remote-modify` and `flatpak update`.

If you hold the signing key yourself (the maintainer), `gpg --export F5DD9299160E383F > firefoxdev.gpg`
gives the same file.

## Uninstall

```bash
# Only remove
flatpak remove org.mozilla.FirefoxDev

# Delete data and remove
flatpak remove --delete-data org.mozilla.FirefoxDev

# Clear dependencies
flatpak uninstall --unused

# Delete the remote
flatpak remote-delete firefoxdev-origin
```

## Bugs

Check if it is already a known issue first https://bugzilla.mozilla.org/show_bug.cgi?id=flatpak

Check if it is reproducible in the official tarball (preferably in a new profile or safe mode). If it is, open a bug with Mozilla, optionally use [mozregression](https://mozilla.github.io/mozregression/quickstart.html) to bisect it.

Common troubleshooting help https://fedoraproject.org/wiki/How_to_debug_Firefox_problems

Otherwise feel free to open an issue here: https://github.com/Sebreiro/firefox-dev-flatpak-sebreiro/issues

## Signature

The repository (commits and summary) is signed with this key:

- Key ID: `F5DD9299160E383F`
- Fingerprint: `9FB9E096300D39125C10A43AF5DD9299160E383F`
- RSA 4096, no expiry

The same public key is embedded (`GPGKey=`) in `firefox-dev.flatpakref` and
`firefox-dev.flatpakrepo`. You can list the keys your remote trusts with

```bash
gpg --no-default-keyring --keyring=</var/lib | ~/.local/share>/flatpak/repo/firefoxdev-origin.trustedkeys.gpg --lock-never --list-keys
```

If `flatpak` reports a signature or key error for an install made from the old repository, follow
[Move an existing install to the new repo](#move-an-existing-install-to-the-new-repo).

## Publishing (maintainer)

The GitHub Actions workflow "Publish flatpak repo" (`.github/workflows/publish.yml`) is started
manually: Actions tab > Publish flatpak repo > Run workflow on `main`, or

```bash
gh workflow run publish.yml --ref main -f force=false
```

It checks for a new Developer Edition with flatpak-external-data-checker, commits the bump to the
branch it runs on, then builds, signs and deploys the repository to GitHub Pages. When nothing is
new it stops after the check, unless "force" is ticked. Pull requests to `main` only lint and build
unsigned (no bump, no secrets, no deploy).

Signing and deploying happen only for a dispatch on the default branch (`main`). A dispatch on `Dev`
(or any other branch) still pushes the bump commit to that branch and builds,
but neither signs nor deploys.

If a run pushed the bump but the build or deploy then failed, the next normal run finds no new
version and stops. Use "Re-run failed jobs" on that run, or start a new run with "force" ticked.

Prerequisites:

- Repository secrets `GPG_PRIVATE_KEY` (ASCII-armored secret key) and `GPG_PASSPHRASE`.
- Settings > Pages > Source = GitHub Actions.
- `main` is the default branch.
- No branch protection on `main` that blocks the push of the `github-actions[bot]` bump commit.

Optional hardening: move `GPG_PRIVATE_KEY` and `GPG_PASSPHRASE` from repository secrets into a GitHub
environment whose deployment branches are restricted to `main`. Do not put `environment:` on the
whole build job, because pull request runs would then wait on (or be refused by) that environment.
Set `environment:` only for dispatch runs on `main`, either with a conditional environment
expression on the build job or by moving signing into a separate job that only runs for those
dispatches.

GitHub Pages caches files for up to 10 minutes, so a client that updates right after a deploy may
see a signature or summary error. Retry a little later.

## Build locally

1. Clone this repository

```bash
git clone https://github.com/Sebreiro/firefox-dev-flatpak-sebreiro.git && cd firefox-dev-flatpak-sebreiro
```

2. Install flatpak, [flatpak-builder](https://docs.flatpak.org/en/latest/flatpak-builder.html) and set up the Flathub repository
on `user` location.

3. Run this command to build and install

```bash
flatpak-builder build --force-clean --user --install-deps-from=flathub --install org.mozilla.FirefoxDev.yaml
```

4. To update to the newest Developer Edition, let
[flatpak-external-data-checker](https://github.com/flathub-infra/flatpak-external-data-checker)
rewrite the URL and sha256 in the manifest, then redo step 3:

```bash
flatpak-external-data-checker --edit-only org.mozilla.FirefoxDev.yaml
```

5. End-to-end test: `scripts/local-test.sh` checks for a new version on a copy, builds and signs the
repository with a throwaway key, serves it locally the way Pages does, installs from it, checks that a
client trusting another key refuses it, and cleans up after itself.

## Credits

Mozilla for mainlining the stable flatpak recipes.

Original Nightly flatpak project https://gitlab.com/proletarius101/firefox-nightly-flatpak and CI templates https://gitlab.com/accessable-net/gitlab-ci-templates

Thunderbird flatpak (language pack handling) https://github.com/flathub/org.mozilla.Thunderbird

Icon: Mozilla's Firefox Developer Edition icon.

See also https://docs.flatpak.org/en/latest/hosting-a-repository.html
