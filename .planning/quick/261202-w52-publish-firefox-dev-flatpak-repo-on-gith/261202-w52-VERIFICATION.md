---
phase: quick-261202-w52
verified: 2026-12-03T15:00:00Z
status: human_needed
score: 6/6 must-haves verified (static + local evidence); real GitHub run pending
overrides_applied: 0
human_verification:
  - test: "Merge PR Dev -> main and watch the pull_request run"
    expected: "check job lints only (bump step skipped), build job runs unsigned (Import signing key, Stage site, Upload skipped), no deploy job"
    why_human: "Needs a real GitHub Actions run; gh is not authenticated here"
  - test: "First workflow_dispatch on main (force=false; there is a new version 154.0b2 -> 162.0b5 or newer)"
    expected: "check pushes a github-actions[bot] bump commit to main; build checks out that SHA, 'Import signing key' prints GPG_KEY_ID=F5DD9299160E383F and two 'OK ...' lines, 'Build and update repo' prints 'build-repo: signing with F5DD9299160E383F' and finishes without a pinentry/agent error; deploy publishes to https://sebreiro.github.io/firefox-dev-flatpak-sebreiro/ with summary and summary.sig"
    why_human: "Proves three things only a real run can show: the persisted checkout credentials work for git push inside the f-e-d-c container, the gpg-agent started in the import step is still alive in the build step (separate docker exec), and Pages deploy works"
  - test: "Second workflow_dispatch on main with force=false and no new version"
    expected: "Run stops after check; build and deploy show as skipped"
    why_human: "Job-skip semantics need a real run"
  - test: "Repoint the existing install with the README 'Move an existing install' commands"
    expected: "flatpak update org.mozilla.FirefoxDev pulls the new signed commit from firefoxdev-origin without a GPG error"
    why_human: "Needs the owner's existing install and the live Pages site"
---

# Quick Task 261202-w52: Publish Firefox Dev flatpak repo on GitHub Pages Verification Report

**Goal:** Publish the Firefox Dev flatpak repo on GitHub Pages using one manual (workflow_dispatch) GitHub Actions workflow that checks for and applies the version bump, then builds, signs and deploys. x86_64 only.
**Verified:** 2026-12-03
**Status:** human_needed
**Re-verification:** No (initial)

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | f-e-d-c --lint passes; checker finds newest DevEdition (single x86_64 source, no aarch64) | VERIFIED | Ran `flatpak-external-data-checker --lint org.mozilla.FirefoxDev.yaml`: "Lint finished with 0 error(s)". Manifest has one archive source, `only-arches: [x86_64]`, rotating-url with one capture group. `git grep -i aarch64` (excluding .planning) finds nothing. /tmp/local-test.log step 3: bump dry run on a copy found 162.0b5 and touched manifest + appdata |
| 2 | One workflow_dispatch workflow (boolean `force`) checks, commits+pushes bump, builds, signs, deploys; stops after check when unchanged and not forced | VERIFIED (static) | publish.yml: `check` -> `build` (`if: pull_request \|\| changed=='true' \|\| inputs.force`) -> `deploy` (`needs: build`, default-branch dispatch only). Deploy's `if` has no status function, so implicit `success()` makes it skip when build is skipped. Build checks out `needs.check.outputs.sha \|\| github.sha`. actionlint exit 0. Real run pending (human item) |
| 3 | PR to main: lint + unsigned build only (no bump, no secrets, no deploy) | VERIFIED (static) | Bump step `if: github.event_name == 'workflow_dispatch'`. `secrets.GPG_*` appear only in the env of "Import signing key", gated on dispatch + default branch. Stage/Upload/deploy use the same gate. Without GPG_KEY_ID, build-repo.sh builds unsigned |
| 4 | GPGKey in flatpakref and flatpakrepo decodes to 9FB9E096300D39125C10A43AF5DD9299160E383F | VERIFIED | Ran `scripts/check-ref-key.sh` on both files: `OK ... 9FB9E096300D39125C10A43AF5DD9299160E383F` |
| 5 | Local signed build served like Pages installs with test key; client trusting another key refuses | VERIFIED | /tmp/local-test.log: "build-repo: signing with 03F1818FD17E32AD", "Good signature", install from fdtest, remote-add with owner key only refused ("Can't check signature: public key not found"), flatpakrepo and flatpakref (remote firefoxdev-origin) installs OK, "LOCAL TEST PASSED", cleanup exit 0. Not re-run (per instructions) |
| 6 | No reference to old GitLab project/CI in README, flatpakref, appdata, repo root | VERIFIED | `.gitlab-ci.yml` deleted. Only GitLab hits: README Credits linking the third-party upstream Nightly project and its CI templates (attribution, not the old projects261 project). Appdata (root symlink -> files/...appdata.xml.in) points at GitHub issues and raw.githubusercontent.com/main |

**Score:** 6/6 verified statically/locally. A real CI run is still needed (see the human verification items).

### Focus checks requested by orchestrator

**1. gpg-agent persistence across container steps and TTL**
- Persistence: `gpg --import` in import-gpg-key.sh auto-starts gpg-agent, which daemonizes (setsid, double fork) and is reparented to the container's PID 1 (`tail -f /dev/null`, which the runner uses as the job-container entrypoint). Ending a `docker exec` does not kill other processes in the container, and the runner cleans up orphans only at job end. GNUPGHOME is exported via GITHUB_ENV, so the build step's GPGME/gpg reaches the same socket (`/run/user/0` does not exist for root in the container, so the socket is in GNUPGHOME, on a short path). The local test followed the same pattern: the import script ran in a child process that exited before the build signed, and signing worked with no prompt. This is the same model ghaction-import-gpg relies on. Expected to hold, but the first real run has to prove it.
- TTL: per gpg-preset-passphrase(1) and gpg-agent(1) (gpg 2.4.7 man pages here), preset passphrases do not expire by default-cache-ttl (600 s). Only max-cache-ttl applies, and the script sets it to 86400 s, well above the 60-minute job timeout. A 10-20 minute build is safe.
- Residual risk: if the agent were missing, signing would fail only at export time, after the full build (loud failure, nothing deployed, about 15 minutes wasted). Recommended smallest fix (WARNING, optional): in build-repo.sh, when GPG_KEY_ID is set, sign a test string before flatpak-builder, e.g. `echo probe | gpg --homedir "$GNUPGHOME" --batch --pinentry-mode error --local-user "$GPG_KEY_ID" --detach-sign >/dev/null`. This fails fast if the agent or preset is gone. The other option is running import and build in one step, but that exposes GPG_PASSPHRASE to the build step's environment, so the probe is better.

**2. GitLab / aarch64 leftovers:** None that matter. The arm64 hits are only in .devcontainer (the devcontainer's own multi-arch tooling install). The GitLab hits are only upstream credits in the README.

**3. README instructions:** Correct for remote `firefoxdev-origin`, branch `master`, key F5DD9299160E383F / 9FB9E096...383F and the Pages URL. `flatpak install <url>.flatpakref` and `remote-add <url>.flatpakrepo` auto-detect by suffix (local test step 10 used exactly this form). `remote-modify --url --gpg-import` is the right repoint. The old GitLab pipeline set no collection-id and used the default branch master, so in-place update is consistent. The `<installation>/repo/firefoxdev-origin.trustedkeys.gpg` path is right. The `gh workflow run publish.yml --ref main -f force=false` example is right.

**4. Workflow logic:**
- Bump push while the concurrency group `publish` is held: the push uses GITHUB_TOKEN, and the workflow has no push trigger, so there is no recursion or deadlock. cancel-in-progress is false for dispatch, so a run is never cancelled between push and deploy. If main moved after checkout, the push fails non-fast-forward and the job fails (acceptable).
- Unchanged + not forced: build is skipped, and deploy (`needs: build`, implicit success()) is skipped. Correct.
- PR runs never reference secrets (step-level gate, and env is evaluated only for steps that run). Correct.
- Info: if build/deploy fails after the bump was pushed, the next plain dispatch sees "no change" and stops. Recovery is "Re-run failed jobs" (reuses check outputs) or force=true. This is not documented in the README.
- Info: the check job has `contents: write` on PR runs too (job-level permissions cannot depend on the event). It only runs `--lint` there, so the impact is low.
- Info: build-repo.sh does not refuse to build unsigned on a deploying run. It does not need to today, because import-gpg-key.sh exits non-zero when it finds no key and always writes GITHUB_ENV, but a `REQUIRE_SIGN` guard would be extra protection.

### Required Artifacts

| Artifact | Status | Details |
|----------|--------|---------|
| .github/workflows/publish.yml | VERIFIED | workflow_dispatch + force input; pinned SHAs/digests; actionlint clean |
| scripts/import-gpg-key.sh | VERIFIED | allow-preset-passphrase, max-cache-ttl 86400, presets all keygrips, writes GITHUB_ENV |
| scripts/check-ref-key.sh | VERIFIED | Ran OK on both files |
| scripts/build-repo.sh | VERIFIED | x86_64, branch master, signs both builder export and build-update-repo |
| scripts/stage-site.sh | VERIFIED | repo + flatpakref + flatpakrepo + index.html + png |
| scripts/local-test.sh | VERIFIED | Same scripts as CI; passing log present |
| firefox-dev.flatpakrepo | VERIFIED | [Flatpak Repo], Pages Url, DefaultBranch=master, owner GPGKey |
| site/index.html | VERIFIED | Install/repoint commands and key info match the README |

shellcheck scripts/*.sh: clean. All scripts are committed as mode 100755.

### Key Link Verification

| From | To | Status |
|------|----|--------|
| publish.yml | build-repo / stage-site / import-gpg-key / check-ref-key | WIRED |
| local-test.sh | same four scripts | WIRED |
| build job checkout | needs.check.outputs.sha | WIRED |
| flatpakref GPGKey | secret key fingerprint via check-ref-key.sh before build | WIRED (import step) |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Workflow lint | actionlint .github/workflows/publish.yml | exit 0 | PASS |
| Script lint | shellcheck scripts/*.sh | exit 0 | PASS |
| Checker lint | flatpak-external-data-checker --lint | 0 errors | PASS |
| Owner key in metadata | scripts/check-ref-key.sh x2 | OK x2 | PASS |

### Anti-Patterns Found

No TBD/FIXME/XXX/TODO/HACK markers in files modified by this task.

### Gaps Summary

No blocking gaps. One optional WARNING: add a fail-fast signing probe before the long build, so that a missing gpg-agent or preset is caught in seconds rather than after about 15 minutes. Three info notes: recovery after a failed build that follows a pushed bump is undocumented; the check job holds a write token on PR runs; there is no hard "must sign" guard on deploying runs. The remaining work needs a real GitHub run (see the human verification items).

---

_Verified: 2026-12-03_
_Verifier: Claude (gsd-verifier)_
