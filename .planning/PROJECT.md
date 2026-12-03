# Firefox Developer Edition Flatpak (Sebreiro)

## What This Is

Unofficial flatpak packaging of Firefox Developer Edition (`org.mozilla.FirefoxDev`). The manifest
repackages Mozilla's official Developer Edition tarballs for x86_64 and aarch64. The signed flatpak
repo is published so that `flatpak update`, GNOME Software and Discover can update installs in place.

## Core Value

Installs of `org.mozilla.FirefoxDev` (remote `firefoxdev-origin`, branch `master`) keep receiving
signed updates from a repo the owner controls.

## Context

- Originally hosted on GitLab (`projects261/firefox-dev-flatpak`, GitLab Pages + GitLab CI).
- Moving to GitHub: `github.com/Sebreiro/firefox-dev-flatpak-sebreiro`, served from
  `https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/`.
- Branches: `main` builds and deploys; work happens on `Dev` and lands in `main` through PRs.

## Key Decisions

| Decision | Date | Why |
|----------|------|-----|
| Host the repo on GitHub Pages, signed with the owner's own GPG key | 2026-12-02 | GitLab hosting is gone; existing installs are repointed with `flatpak remote-modify` |
| The version bump is a manual workflow run, not a schedule | 2026-12-02 | The owner decides when to update |
