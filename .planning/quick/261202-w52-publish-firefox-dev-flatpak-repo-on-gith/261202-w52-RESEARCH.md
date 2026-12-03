# Quick Task 261202-w52: Publish Firefox Dev flatpak repo on GitHub Pages - Research

**Researched:** 2026-12-03
**Domain:** GitHub Actions + flatpak-builder + ostree repo hosting on GitHub Pages + GPG signing
**Confidence:** HIGH (most claims verified by reading action sources, image layers, or by running the commands locally)

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- x86_64 ONLY. No aarch64 build, no ubuntu-24.04-arm job. Remove the aarch64 source from the
  manifest (and its x-checker-data) so the checker and builder handle a single arch.
- workflow_dispatch only (no schedule). Version bump happens in the same workflow run, because a
  push made with GITHUB_TOKEN does not start another workflow.
- When the checker finds no new version, the run stops after the check. A boolean input
  `force` ("force rebuild") builds and deploys anyway.
- `main` exists on GitHub (created 2026-12-02 at b8c4c7e). All work for this task happens on `Dev`;
  finish with a PR Dev -> main. Builds/deploys run from `main` (should become the default branch;
  the github-pages environment only allows the default branch by default).
- The bump commit is pushed to the branch the run started from.
- Latest build only: build a fresh ostree repo every run, no history download, no static deltas
  from earlier builds required.
- Flatpak branch stays `master` and the remote name stays `firefoxdev-origin`, so the existing
  install updates in place after `flatpak remote-modify --url=... --gpg-import=...`.
- Secrets: GPG_PRIVATE_KEY (ASCII-armored secret key), GPG_PASSPHRASE. Pages source: GitHub Actions.
- Owner key: ID F5DD9299160E383F, fpr 9FB9E096300D39125C10A43AF5DD9299160E383F, RSA 4096 sign-only, no expiry. GPGKey= value given in CONTEXT.md.
- Local throwaway test GPG key must use a separate GNUPGHOME in a temp dir, never the owner key. gh is not authenticated; local work must not need GitHub.

### Claude's Discretion
- Exact job layout, flatpak-builder action vs. plain flatpak-builder in the flathub-infra container,
  how the repo is signed, whether to keep flatpak-builder-lint (with linter.json), Icon URL,
  Homepage = the GitHub repo URL, publishing a .flatpakrepo/.flatpakref and index page
  on Pages, a pull_request build-only check for the Dev -> main PR.

### Deferred Ideas (OUT OF SCOPE)
- None listed. (Not in scope by implication: aarch64, schedules, repo history/deltas from old builds, collection IDs.)
</user_constraints>

## Summary

Use one workflow file (`.github/workflows/publish.yml`) with three jobs: `check` (runs in the
`flathub-infra/flatpak-external-data-checker` container, lints checker metadata, and on dispatch
bumps + pushes), `build` (runs in `ghcr.io/flathub-infra/flatpak-github-actions:freedesktop-25.08`
with `--privileged`, plain `flatpak-builder` + `flatpak build-update-repo`, signs on dispatch only,
stages and uploads the Pages artifact), and `deploy` (`actions/deploy-pages`, default branch only).
The same file also triggers on `pull_request` to `main`: lint + unsigned build, no bump, no deploy.

**Two blocking findings from local testing:**
1. The current `x-checker-data` pattern has 4 capture groups. The current checker (commit
   d1e45aa, same as the ghcr image) rejects it with an error and exit 1. It must be rewritten to one
   capture group (tested fix below; it detects 154.0b2 -> 162.0b5 correctly).
2. The devcontainer cannot complete a build: `appstreamcli compose` fails with `file-read-error ...
   org.mozilla.FirefoxDev.svg: Unrecognized image file format` because the Debian
   `librsvg2-common` (gdk-pixbuf SVG loader) is not installed. Add `librsvg2-common` (and
   `librsvg2-bin` for `rsvg-convert`) to the devcontainer apt list. The CI image is unaffected.

**Primary recommendation:** plain flatpak-builder commands in the flathub-infra job container (not
the `flatpak-builder` action), GPG via `allow-preset-passphrase` + `gpg-preset-passphrase`, ostree
repo published at the Pages root with `--generate-static-deltas`, HEAD-before/after comparison for
"changed".

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Version detection + bump commit | CI job `check` (f-e-d-c container) | git remote (push) | Needs write token; isolated from signing key |
| Build + sign + repo metadata | CI job `build` (flathub-infra container) | — | Only job that sees GPG secrets |
| Hosting (ostree repo, .flatpakref, .flatpakrepo, icon) | GitHub Pages (static) | — | Static HTTP is all ostree needs |
| Trust anchor (GPGKey) | Committed .flatpakref/.flatpakrepo | CI fingerprint check | Clients trust the key in these files |

## Standard Stack

| Component | Version / Pin | Purpose | Provenance |
|-----------|---------------|---------|------------|
| `actions/checkout` | v7.0.1 = `3d3c42e5aac5ba805825da76410c181273ba90b1` | checkout | [VERIFIED: git ls-remote + GitHub releases, published 2026-07-20] |
| `actions/upload-pages-artifact` | v5.0.0 = `fc324d3547104276b827a68afc52ff2a11cc49c9` | tar + upload `github-pages` artifact | [VERIFIED: action.yml at v5.0.0] |
| `actions/deploy-pages` | v5.0.1 = `368f82528645a54fb793d4d04e342629a3f51346` | deploy | [VERIFIED: action.yml at v5.0.1, node24] |
| `ghcr.io/flathub-infra/flatpak-github-actions:freedesktop-25.08` | index digest `sha256:8847f8c477db83c5015a7e9215adcd130e269c2b8964683ffe1becd928ccff9f` (built 2026-11-29) | build container | [VERIFIED: ghcr registry headers + layer listing] |
| `ghcr.io/flathub-infra/flatpak-external-data-checker:latest` | index digest `sha256:f35b04ef9e254992cbd449a256b32c6e0e5ff997230b87c27be5b83502d9f880` (built 2026-12-01, checker rev d1e45aa = devcontainer FEDC_COMMIT) | check/bump container | [VERIFIED: ghcr config; README's own example uses this image] |

Not used: `flatpak/flatpak-github-actions/flatpak-builder@v6.8` (latest, 2026-08-30) and
`actions/configure-pages` (not needed). No packages are installed, so no Package Legitimacy Audit.
Tag-only is acceptable; SHA/digest pins match the devcontainer's pinning style (recommended).

**Tools verified inside the freedesktop-25.08 image** (by listing its layers) [VERIFIED]:
`/app/bin/{flatpak,flatpak-builder,ostree,flatpak-builder-lint,appstreamcli,bwrap,xvfb-run,jq}`,
`/usr/bin/{gpg,gpg-agent,gpg-connect-agent,gpgconf,git,curl,tar,python3,rsvg-convert,base64,sha256sum}`,
`/usr/libexec/gpg-preset-passphrase`. The image already has a **system** `flathub` remote and
**system** `org.freedesktop.Platform//25.08` + `org.freedesktop.Sdk//25.08` installed.
The f-e-d-c image is Debian trixie (glibc), entrypoint `/app/flatpak-external-data-checker`.

## Findings by Question

### 1. Workflow layout: plain flatpak-builder in the container (chosen)

The action (`flatpak-builder/index.js` at v6.8, read in full) [VERIFIED]:
- does accept `gpg-sign`, `repo-dir`, `build-bundle: false`, `upload-artifact: false`, `cache: false`;
- but it never runs `build-update-repo` (no `--generate-static-deltas`, no repo title/icon), has no
  `gpg-homedir` input, always rewrites the manifest to `flatpak-github-action-modified-<name>`
  (yaml.dump, loses comments), sets `--subject="Built from $GITHUB_SHA"` (wrong SHA after a bump,
  because GITHUB_SHA is the pre-bump commit), and passes `--ccache` when caching is on.

So the action saves only one command and adds behaviour to switch off. Plain commands are also
exactly what the devcontainer can run. **Use:**

```yaml
container:
  image: ghcr.io/flathub-infra/flatpak-github-actions:freedesktop-25.08@sha256:8847f8c4...
  options: --privileged      # bwrap needs it (README of flatpak-github-actions uses it too)
```

**Do NOT pass `--user` in CI.** flatpak-builder's default with `--install-deps-from` is `--system`
(`add_installation_args()` in builder-manifest.c 1.4.4) [VERIFIED: source]. The system install
already holds Platform/Sdk 25.08, so only `org.mozilla.firefox.BaseApp//25.08` is downloaded. The
old GitLab job used `--user`, which re-downloaded ~2.4 GB of runtimes. Locally, use `--user`.

### 2. flatpak-external-data-checker in the same workflow

- Run the `check` job in the f-e-d-c container (`container:` on the job; the runner overrides the
  entrypoint). Call `/app/flatpak-external-data-checker`.
- `--update --commit-to-current-branch` commits to the current branch and **does not push or open a
  PR** (main.py: `if not (args.commit_only or args.commit_to_current_branch): open_pr(...)`) [VERIFIED: source].
  It needs a non-detached branch (`git branch --show-current`); actions/checkout of a branch ref gives that.
- Exit code: 0 when OK (also when outdated and updated), 1 on any error (e.g. bad pattern). [VERIFIED: source + run]
- Changed detection: compare `git rev-parse HEAD` before/after. It only commits when it changed files.
  Tested locally on a temp clone: HEAD moved, commit "firefox-dev: Update firefox-154.0b2.tar.xz to 162.0b5",
  touching the manifest **and** `files/org.mozilla.firefox.appdata.xml.in` (via the root symlink
  `org.mozilla.FirefoxDev.appdata.xml`; adds a `<release version="162.0b5">`). [VERIFIED: local run]
- Identity: set `GIT_AUTHOR_NAME/EMAIL` + `GIT_COMMITTER_NAME/EMAIL` env (README uses
  `41898282+github-actions[bot]@users.noreply.github.com`) [CITED: f-e-d-c README].
- Push: actions/checkout persists the token (v6+ in a file under `$RUNNER_TEMP`, still used by git)
  [CITED: checkout README]. `git push origin "HEAD:refs/heads/${GITHUB_REF_NAME}"` with
  `permissions: contents: write`. Shallow checkout (depth 1) is fine for pushing one new commit.
- Pass `changed` and `sha` as job outputs; build checks out `ref: ${{ needs.check.outputs.sha || github.sha }}`.
- `force`: `inputs.force` is a real boolean in the `inputs` context [CITED: GitHub events docs].
  Build `if: github.event_name == 'pull_request' || needs.check.outputs.changed == 'true' || inputs.force`.

**Required manifest fix (tested):**
```yaml
          pattern: https://download-installer\.cdn\.mozilla\.net/pub/devedition/releases/([0-9.]+b[0-9]+)/linux-x86_64/en-US/firefox-[0-9.]+b[0-9]+\.tar\.xz
```
The current redirect target is `https://download-installer.cdn.mozilla.net/pub/devedition/releases/162.0b5/linux-x86_64/en-US/firefox-162.0b5.tar.xz` [VERIFIED: curl -I, 2026-12-03]. `--lint` passes with this pattern; `--edit-only` found 162.0b5.
Note: a release-candidate-style name without `bN` would not match; Developer Edition always uses `bN` [ASSUMED].

### 3. GPG in CI (tested locally with gpg 2.4.7)

```bash
export GNUPGHOME="$RUNNER_TEMP/gnupg"          # short path! see pitfall 3
install -d -m 700 "$GNUPGHOME"
printf '%s\n' allow-preset-passphrase 'max-cache-ttl 86400' > "$GNUPGHOME/gpg-agent.conf"
printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --import          # no passphrase needed to import
GPG_KEY_ID=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="sec"{print $5; exit}')
GPG_FPR=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr"{print $10; exit}')
PRESET="$(gpgconf --list-dirs libexecdir)/gpg-preset-passphrase"
gpg --batch --with-colons --with-keygrip --list-secret-keys | awk -F: '$1=="grp"{print $10}' |
  while read -r grip; do printf '%s' "$GPG_PASSPHRASE" | "$PRESET" --preset "$grip"; done
{ echo "GNUPGHOME=$GNUPGHOME"; echo "GPG_KEY_ID=$GPG_KEY_ID"; echo "GPG_FPR=$GPG_FPR"; } >> "$GITHUB_ENV"
```
Then `flatpak build-update-repo --gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GNUPGHOME" repo`
produced `summary.sig` and `summary.idx.sig` with no prompt [VERIFIED: local run]. Preset entries
don't expire except by `max-cache-ttl` (default 2 h, so raise it) [CITED: gpg-preset-passphrase(1)].
Loopback pinentry is not suitable: ostree signs through GPGME without a passphrase callback [ASSUMED].
The owner key decodes to `pub 4096 ... F5DD9299160E383F scSC` with no subkeys, so the primary-key
keygrip is the one that signs [VERIFIED: gpg --show-keys on the CONTEXT GPGKey value].
**Safety check (recommended):** before deploy, decode `GPGKey=` from the committed flatpakref and
compare its fingerprint with `$GPG_FPR`; fail on mismatch:
`sed -n 's/^GPGKey=//p' firefox-dev.flatpakref | base64 -d | gpg --show-keys --with-colons | awk -F: '$1=="fpr"{print $10;exit}'`.

### 4. ostree repo on GitHub Pages

- Pages with source "GitHub Actions" serves the artifact as-is; no Jekyll runs, so `.nojekyll` is not
  needed. `upload-pages-artifact` excludes dotfiles anyway (`include-hidden-files: false`) [VERIFIED: action.yml].
  ostree repos have no dotfiles [VERIFIED: local repo listing].
- Files clients need: `config`, `objects/`, `refs/`, `summary`, `summary.sig`, `summary.idx`,
  `summary.idx.sig`, `summaries/`, plus `deltas/` and `delta-indexes/` when deltas exist
  (summary reports `ostree.summary.indexed-deltas: true`) [VERIFIED: local build-update-repo]. `tmp/`,
  `state/`, `extensions/` are harmless; delete `tmp` and `state` from the staged copy to keep it clean.
- `--generate-static-deltas`: keep it. With a fresh single-commit repo it only makes from-empty deltas,
  which speed up fresh installs. Existing installs get no delta (their commit is from the old repo)
  and fall back to object-by-object pulls of changed files, which is fine [ASSUMED: ostree behaviour].
- `--prune`: no-op on a fresh repo; omit.
- Size measured (162.0b5, current langpacks): build/files 384 MB; archive-z2 objects 168 MB; from-empty
  delta +42 MB (large files are fetched as fallback objects) [VERIFIED: local ostree commit + static-delta].
  Expect a ~220-260 MB Pages artifact including Locale ref, appstream branches and extras.
- Limits: published site max 1 GB; deployment timeout 10 min; soft 100 GB/month bandwidth [CITED:
  docs.github.com GitHub Pages limits]. Artifact: one tar, only files/dirs, no symlinks/hardlinks,
  <10 GB hard, <1 GB recommended [CITED: upload-pages-artifact README]; the action uses
  `--dereference --hard-dereference`, so hardlinks are flattened [VERIFIED: action.yml].
- Pages sends `Cache-Control: max-age=600` [VERIFIED: curl -I *.github.io]: for up to 10 minutes after a
  deploy a client may see a mix of old/new summary files and get a signature/summary error. Retry later.
- Add repo metadata: `--title="Firefox Developer Edition (unofficial)" --default-branch=master
  --homepage=https://github.com/Sebreiro/firefox-dev-flatpak-sebreiro --icon=<pages>/firefox-dev.png`
  (stored in the summary as `xa.*`) [VERIFIED: local summary --view]. Do NOT set a collection ID
  (`--deploy-collection-id` is irrevocable; existing installs have none).

### 5. .flatpakref, .flatpakrepo, icon on Pages

Publish the ostree repo at the Pages **root** (the locked repoint command uses the root as remote URL),
plus `firefox-dev.flatpakref`, `firefox-dev.flatpakrepo`, `firefox-dev.png`, a small `index.html`, and
optionally `screenshots/`. None of these names collide with ostree paths.

flatpakref keys (flatpak-flatpakref(5)) [CITED: man page]:
```ini
[Flatpak Ref]
Title=Firefox Developer Edition
Name=org.mozilla.FirefoxDev
Branch=master
Url=https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/
SuggestRemoteName=firefoxdev-origin
Homepage=https://github.com/Sebreiro/firefox-dev-flatpak-sebreiro
Icon=https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/firefox-dev.png
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
IsRuntime=false
GPGKey=<owner value from CONTEXT.md, one line>
```
flatpakrepo keys (flatpak-flatpakrepo(5)): `[Flatpak Repo]` with `Title`, `Url`, `Homepage`, `Comment`,
`Icon`, `GPGKey`, `DefaultBranch=master` [CITED: man page]. Do not add `Filter`.
Icon: use PNG. `rsvg-convert` exists in the CI image [VERIFIED], so generate it in CI:
`rsvg-convert -w 256 -h 256 files/Fx-Browser-Developer-icon-fullColor.svg -o public/firefox-dev.png`.
Locally `rsvg-convert` is missing until `librsvg2-bin` is added. Whether GNOME Software/Discover render
SVG URLs is unverified [ASSUMED], so PNG is the safe choice.
Also update the appdata `<url>`s and the three `<screenshot><image>` URLs (currently gitlab.com raw
links). Either use `https://raw.githubusercontent.com/Sebreiro/firefox-dev-flatpak-sebreiro/main/files/...`
or copy `files/screenshot*.png` to Pages. The raw URL is simpler.

### 6. pull_request build-only job

Same workflow, `on: pull_request: branches: [main]`. `check` runs only `--lint`; `build` runs unsigned
(`flatpak-builder --repo=repo` and `build-update-repo` without `--gpg-sign`) and runs the linter; no
artifact upload, no deploy. Signing is technically possible (same-repo PRs get secrets; forks don't
[CITED: GitHub events docs]), but **don't**: it gives PR-controlled workflow code the key and validates
nothing that the build does not already validate. The signing path is tested by the dispatch run and
locally. Optional hardening: move GPG secrets into an environment (e.g. `release`) that only allows `main`.

### 7. aarch64 removal and flatpak-builder-lint

- Delete the whole second `- type: archive` entry (aarch64 url, sha256, `only-arches: [aarch64]`, its
  `x-checker-data`). Keep `only-arches: [x86_64]` on the remaining one. Build with `--arch=x86_64`.
  Tested: the checker lints clean and updates the single source.
- `flatpak-builder-lint` is in the image (`/app/bin`). Run `flatpak-builder-lint --exceptions
  --user-exceptions linter.json repo repo` after build-update-repo (same as GitLab). Rules change with
  each image rebuild and target Flathub policy, so start with `continue-on-error: true` and decide
  later whether to make it blocking [ASSUMED: unknown current findings]. Don't run the `manifest` check
  (Flathub permission policy would flag `--device=all` etc.). Locally it needs `org.flatpak.Builder`
  (137.7 MB download, but its runtime is Sdk 26.08, about 1.7 GB more) [VERIFIED: flatpak remote-info], so skip it locally.

### 8. Local test procedure (devcontainer)

Pre-req (one-time): `sudo apt-get install -y librsvg2-common librsvg2-bin` (passwordless sudo
works [VERIFIED: sudo -n true]) and add both to the Dockerfile apt list. Without them the build stops at appstream compose.
Work in the workspace (188 GB free); only installs go to the flatpak volume (~14 GB free now).

```bash
cd /path/to/repo                                   # build/, repo/, .flatpak-builder/ are gitignored
# a) checker on a temp copy (no commit): needs network
T=$(mktemp -d); git clone -q . "$T/c"; cd "$T/c"
flatpak-external-data-checker --lint org.mozilla.FirefoxDev.yaml
flatpak-external-data-checker --edit-only org.mozilla.FirefoxDev.yaml && git diff --stat
#   or test the commit path: git switch -c main; record HEAD; --update --commit-to-current-branch; compare HEAD
cd - && rm -rf "$T"
# b) throwaway key; GNUPGHOME must be SHORT (unix socket path < 108 chars; no /run/user here)
export GNUPGHOME=$(mktemp -d /tmp/gpg.XXXX); chmod 700 "$GNUPGHOME"
gpg --batch --pinentry-mode loopback --passphrase test --quick-gen-key "Test <t@example.invalid>" rsa2048 sign never
#   (then exercise the CI import script against an exported secret key in a 2nd short GNUPGHOME)
KEY=$(gpg --with-colons --list-secret-keys | awk -F: '$1=="sec"{print $5;exit}'); gpg --export "$KEY" > /tmp/test.gpg
# c) build + repo  (cache ~520 MB, build ~384 MB, repo ~170 MB + ~40 MB deltas)
flatpak-builder --user --install-deps-from=flathub --arch=x86_64 --disable-rofiles-fuse --force-clean \
  --default-branch=master --gpg-sign="$KEY" --gpg-homedir="$GNUPGHOME" --repo=repo build org.mozilla.FirefoxDev.yaml
flatpak build-update-repo --gpg-sign="$KEY" --gpg-homedir="$GNUPGHOME" --generate-static-deltas \
  --title="Firefox Developer Edition (unofficial)" --default-branch=master repo
ostree --repo=repo show --gpg-homedir="$GNUPGHOME" app/org.mozilla.FirefoxDev/x86_64/master   # "Good signature"
# d) serve + install (installs ~400 MB into the flatpak volume)
python3 -m http.server 8080 --directory repo &       # stage public/ instead to also test the .flatpakref
flatpak remote-add --user --gpg-import=/tmp/test.gpg fdtest http://localhost:8080/
flatpak remote-ls --user fdtest                       # verifies summary.sig
flatpak install --user -y fdtest org.mozilla.FirefoxDev
# negative test: remote-add without --gpg-import (or with another key) -> install must fail with
#   "GPG signatures found, but none are in trusted keyring"
# e) cleanup
flatpak uninstall --user -y org.mozilla.FirefoxDev; flatpak remote-delete --user fdtest
kill %1; gpgconf --kill gpg-agent; rm -rf "$GNUPGHOME" /tmp/test.gpg
actionlint .github/workflows/publish.yml                # also runs shellcheck on run: blocks
```
To test the `.flatpakref`, stage a copy with `Url=http://localhost:8080/` and the test key's
`base64 -w0 /tmp/test.gpg` as GPGKey, then `flatpak install --user --from http://localhost:8080/firefox-dev.flatpakref`
(this creates a user remote `firefoxdev-origin`; delete it afterwards).

### 9. Pitfalls

1. **workflow_dispatch needs the file on the default branch** [CITED: GitHub docs]. Make `main` the
   default before expecting the Run button. The PR trigger works from Dev before merge.
2. **github-pages environment** allows only the default branch by default. Gate deploy with
   `if: github.event_name == 'workflow_dispatch' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch)`.
   A dispatch on Dev would still push the bump to Dev and build, but not deploy.
3. **GNUPGHOME socket path length**: gpg-agent failed to start with a long scratch path
   ("error running gpg-agent ... No agent running") [VERIFIED locally]. `$RUNNER_TEMP` in a job
   container is `/__w/_temp`, which is short. Locally use `/tmp/gpg.XXXX`.
4. **Permissions** per job: `check` contents: write; `build` contents: read; `deploy` pages: write +
   id-token: write + `environment: github-pages` [CITED: deploy-pages README]. Top-level `permissions: {}`.
5. **Branch protection** on main requiring PRs/reviews will reject the GITHUB_TOKEN bump push. Don't
   protect main that way, or give github-actions a bypass [ASSUMED: owner's settings].
6. **Concurrency**: `group: publish` with `cancel-in-progress: false` for dispatch (no two bump
   pushes/deploys at once). PRs use their own group and `cancel-in-progress: true`.
7. **`--disable-rofiles-fuse`** is required in the container (no FUSE) [VERIFIED: the action always
   passes it]. `--privileged` is required for bwrap.
8. **No ccache/cache**: prebuilt tarball repack. Don't add actions/cache; each run builds fresh by design.
9. **Timeouts**: job `timeout-minutes: 60` for build (expect 10-20 min incl. 1.8 GB image pull,
   BaseApp + 93 MB tarball + 112 langpack downloads) [ASSUMED estimate]; 15 for check/deploy.
   deploy-pages has its own 10-min timeout.
10. **Run shell**: container steps default to `sh`. Set `defaults: run: shell: bash` (bash is in both images) if you use arrays.
11. **GITHUB_SHA is pre-bump**: anything that needs the built commit (checkout ref, `--subject`) must
    use `needs.check.outputs.sha`.
12. **Langpacks are stale** (generated-sources.json lists nightly 146.0a1 xpis and has no
    x-checker-data; the module also links into `/app/firefox/...` while Firefox lives in
    `/app/lib/firefox`). Pre-existing problem, out of scope. Flag it to the owner.

## Code Examples (workflow skeleton)

```yaml
name: Publish flatpak repo
on:
  workflow_dispatch:
    inputs:
      force: { description: "Force rebuild and deploy", type: boolean, default: false }
  pull_request:
    branches: [main]
permissions: {}
concurrency:
  group: ${{ github.event_name == 'pull_request' && format('pr-{0}', github.ref) || 'publish' }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
defaults: { run: { shell: bash } }
env:
  MANIFEST: org.mozilla.FirefoxDev.yaml
  PAGES_URL: https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/
jobs:
  check:
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    container: ghcr.io/flathub-infra/flatpak-external-data-checker:latest@sha256:f35b04ef...
    permissions: { contents: write }
    outputs: { changed: "${{ steps.bump.outputs.changed }}", sha: "${{ steps.bump.outputs.sha }}" }
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - run: /app/flatpak-external-data-checker --lint "$MANIFEST"
      - id: bump
        if: github.event_name == 'workflow_dispatch'
        env: { GIT_AUTHOR_NAME: github-actions[bot], GIT_COMMITTER_NAME: github-actions[bot],
               GIT_AUTHOR_EMAIL: 41898282+github-actions[bot]@users.noreply.github.com,
               GIT_COMMITTER_EMAIL: 41898282+github-actions[bot]@users.noreply.github.com }
        run: |
          before=$(git rev-parse HEAD)
          /app/flatpak-external-data-checker --update --commit-to-current-branch "$MANIFEST"
          after=$(git rev-parse HEAD)
          if [ "$before" != "$after" ]; then
            git push origin "HEAD:refs/heads/${GITHUB_REF_NAME}"; echo changed=true >> "$GITHUB_OUTPUT"
          else echo changed=false >> "$GITHUB_OUTPUT"; fi
          echo "sha=$after" >> "$GITHUB_OUTPUT"
  build:
    needs: check
    if: github.event_name == 'pull_request' || needs.check.outputs.changed == 'true' || inputs.force
    runs-on: ubuntu-24.04
    timeout-minutes: 60
    container: { image: "ghcr.io/flathub-infra/flatpak-github-actions:freedesktop-25.08@sha256:8847f8c4...", options: --privileged }
    permissions: { contents: read }
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { ref: "${{ needs.check.outputs.sha || github.sha }}", persist-credentials: false }
      - name: Import signing key
        if: github.event_name == 'workflow_dispatch'
        env: { GPG_PRIVATE_KEY: "${{ secrets.GPG_PRIVATE_KEY }}", GPG_PASSPHRASE: "${{ secrets.GPG_PASSPHRASE }}" }
        run: "# script from section 3 (+ flatpakref fingerprint check)"
      - name: Build and update repo
        run: |
          sign=(); if [ -n "${GPG_KEY_ID:-}" ]; then sign=(--gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GNUPGHOME"); fi
          flatpak-builder --arch=x86_64 --install-deps-from=flathub --disable-rofiles-fuse --force-clean \
            --default-branch=master "${sign[@]}" --repo=repo build "$MANIFEST"
          flatpak build-update-repo "${sign[@]}" --generate-static-deltas --default-branch=master \
            --title="Firefox Developer Edition (unofficial)" --homepage="https://github.com/${GITHUB_REPOSITORY}" \
            --icon="${PAGES_URL}firefox-dev.png" repo
      - run: flatpak-builder-lint --exceptions --user-exceptions linter.json repo repo
        continue-on-error: true
      - name: Stage site
        if: github.event_name == 'workflow_dispatch'
        run: |
          cp -a repo public && rm -rf public/tmp public/state
          cp firefox-dev.flatpakref firefox-dev.flatpakrepo index.html public/
          rsvg-convert -w 256 -h 256 files/Fx-Browser-Developer-icon-fullColor.svg -o public/firefox-dev.png
      - if: github.event_name == 'workflow_dispatch'
        uses: actions/upload-pages-artifact@fc324d3547104276b827a68afc52ff2a11cc49c9 # v5.0.0
        with: { path: public }
  deploy:
    needs: build
    if: github.event_name == 'workflow_dispatch' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch)
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    permissions: { pages: write, id-token: write }
    environment: { name: github-pages, url: "${{ steps.deployment.outputs.page_url }}" }
    steps:
      - id: deployment
        uses: actions/deploy-pages@368f82528645a54fb793d4d04e342629a3f51346 # v5.0.1
```
(Skeleton: the planner should expand the flow-style maps and fill in the full digests listed above; run actionlint.)

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Dev Edition file names always have `bN` | 2 | Checker errors on a non-beta name; fails loudly, fix pattern |
| A2 | Loopback pinentry won't work through GPGME/ostree | 3 | None; preset approach is verified |
| A3 | Existing installs pull objects (no delta) from the fresh repo without issues | 4 | Slower first update only |
| A4 | GNOME Software/Discover may not render SVG icon URLs | 5 | None; PNG used anyway |
| A5 | Current flatpak-builder-lint repo findings are unknown | 7 | Lint may report errors; non-blocking at first |
| A6 | Build time 10-20 min | 9 | Raise the timeout |
| A7 | Owner's branch protection settings | 9 | Bump push rejected |

## Open Questions

1. Should flatpak-builder-lint block deploys? Recommend non-blocking on the first real run, then decide.
2. Screenshots: raw.githubusercontent URLs (simple) vs Pages copies. Recommend raw URLs on `main`.
3. Stale langpacks (pitfall 12): out of scope, report to the owner.

## Environment Availability

| Dependency | Where | Available | Notes |
|------------|-------|-----------|-------|
| flatpak 1.16.6, flatpak-builder 1.4.4, ostree 2025.2, gpg 2.4.7, appstreamcli 1.0.5, python3 3.13 | devcontainer | yes | verified |
| f-e-d-c (d1e45aa) | devcontainer | yes | same rev as ghcr image |
| Flathub user remote + Platform/Sdk/BaseApp 25.08 | flatpak volume | yes | already installed |
| librsvg2-common (SVG pixbuf loader for compose) | devcontainer | **no** | blocks local build; `sudo apt-get install` + Dockerfile |
| rsvg-convert (librsvg2-bin) | devcontainer | no | only needed to preview the icon locally |
| flatpak-builder-lint | devcontainer | no | skip locally (needs Sdk 26.08) |
| gh auth / push | devcontainer | no | real GitHub run waits for owner |
| Disk | / and flatpak volume share 14 GB free; workspace 188 GB | | build in workspace, install --user (~400 MB) |

## Validation Architecture

| Check | Command | When |
|-------|---------|------|
| Workflow syntax + embedded shell | `actionlint .github/workflows/publish.yml` (uses shellcheck) | every task |
| Checker metadata | `flatpak-external-data-checker --lint org.mozilla.FirefoxDev.yaml` | after manifest edit |
| Checker detects/bumps | `--edit-only` on a temp clone (section 8a) | once |
| Signed build + serve + install + negative key test | section 8 b-e | once before PR |
| flatpakref/flatpakrepo parse | `flatpak install --user --from http://localhost:8080/firefox-dev.flatpakref` with test variant | once |
| Real CI | PR Dev->main (build-only), then dispatch on main with force=true | owner |

## Security Domain

- Secrets only in the `build` job, only on `workflow_dispatch`; PR builds are unsigned. Never `set -x`
  in the key step; pass secrets via `env:`, not inline `${{ }}` in scripts.
- `check` (write token) never sees GPG secrets; `build` checks out with `persist-credentials: false`.
- Fingerprint check stops a deploy signed by a key the published flatpakref doesn't trust.
- Pin actions by SHA and images by digest (matches the devcontainer's pinning policy).

## Sources

- Primary: flatpak-github-actions v6.8 `flatpak-builder/action.yml` + `index.js`; upload-pages-artifact v5.0.0 and deploy-pages v5.0.1 `action.yml`; actions/checkout v7.0.1 README; flatpak-builder 1.4.4 `src/builder-manifest.c`; f-e-d-c README + `src/main.py` (d1e45aa); ghcr image configs/layers; man pages flatpak-flatpakref(5), flatpak-flatpakrepo(5), flatpak-build-update-repo(1), gpg-preset-passphrase(1).
- https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits
- https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
- https://github.com/actions/upload-pages-artifact , https://github.com/actions/deploy-pages
- Local experiments (2026-12-03): GPG preset + signed build-update-repo; f-e-d-c lint/edit/commit on a temp clone; unsigned build (failed at compose, SVG loader); repo size via ostree commit + static delta.

**Valid until:** ~2027-01-03 (images rebuilt weekly; re-check digests when planning is delayed).
