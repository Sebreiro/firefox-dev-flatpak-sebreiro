# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-12-02)

**Core value:** Installs keep receiving signed updates from a repo the owner controls.
**Current focus:** Move hosting to GitHub Pages

## Current Position

Status: Quick task 261202-w52 complete locally; waiting for owner GitHub setup and first run
Last activity: 2026-12-03 — GitHub Actions publish workflow, shared scripts and local end-to-end test (LOCAL TEST PASSED)

## Accumulated Context

### Decisions

See PROJECT.md Key Decisions.

### Pending Todos

None yet.

### Blockers/Concerns

- Owner: Pages source = GitHub Actions, main as default branch, merge Dev -> main, first dispatch run, repoint existing install (see 261202-w52-SUMMARY.md "Remaining manual steps").
- Langpacks in generated-sources.json are stale (nightly 146.0a1); out of scope for 261202-w52.

### Quick Tasks Completed

| # | Description | Date | Commit | Status | Directory |
|---|-------------|------|--------|--------|-----------|
| 261202-w52 | Publish Firefox Dev flatpak repo on GitHub Pages with manual update and build workflow | 2026-12-03 | eb3fe2e..HEAD | Verified (human_needed: real GitHub runs) | [261202-w52-publish-firefox-dev-flatpak-repo-on-gith](./quick/261202-w52-publish-firefox-dev-flatpak-repo-on-gith/) |

## Session Continuity

Last session: 2026-12-03
Stopped at: Quick task 261202-w52 verified locally; Dev pushed and PR Dev -> main opened
