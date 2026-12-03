#!/usr/bin/env bash
# End-to-end local test of the publish pipeline, using the same scripts as CI:
# checker lint + bump dry run on a copy, signed build with a throwaway key, Pages-like site
# served over HTTP, install from it, negative test with a different trusted key, flatpakrepo and
# flatpakref installs, workflow lint. Everything it creates is removed on exit.
#
# Run from the repository root:  scripts/local-test.sh
# Env (optional): PORT (default 8080), KEEP_WORK=1 keeps .local-test/ for inspection.
# Needs: flatpak, flatpak-builder, ostree, gpg, rsvg-convert, python3, curl,
# flatpak-external-data-checker, actionlint, and the Flathub user remote with
# org.freedesktop.Platform//25.08, org.freedesktop.Sdk//25.08 and org.mozilla.firefox.BaseApp//25.08.
set -euo pipefail

PORT=${PORT:-8080}
KEEP_WORK=${KEEP_WORK:-0}
MANIFEST=org.mozilla.FirefoxDev.yaml
APP=org.mozilla.FirefoxDev
OWNER_FPR=9FB9E096300D39125C10A43AF5DD9299160E383F
REF="app/$APP/x86_64/master"
BASE_URL="http://127.0.0.1:$PORT"

step() { printf '\n== %s\n' "$*"; }
fail() { echo "LOCAL TEST FAILED: $*" >&2; exit 1; }

ROOT=$(pwd)
[[ -f "$ROOT/$MANIFEST" && -x "$ROOT/scripts/build-repo.sh" ]] || fail "run from the repository root"
WORK="$ROOT/.local-test"
SRC="$WORK/src"
PUBLIC="$WORK/public"

# ---------------------------------------------------------------------------------------------
step "1. Preflight"
user_remotes=$(flatpak remotes --user --columns=name)
for r in fdtest fdtest-wrongkey fdrepo-test firefoxdev-origin; do
  if grep -qx "$r" <<<"$user_remotes"; then
    fail "user remote '$r' already exists; this test will not touch it"
  fi
done
if flatpak list --user --columns=application | grep -q "^$APP"; then
  fail "a user install of $APP exists; this test will not touch it"
fi
[[ -e "$WORK" ]] && fail "$WORK already exists (remove it or run elsewhere)"
echo "no conflicting user remotes or installs, no $WORK"

SERVER_PID=""
INSTALLED=0
ADDED_REMOTES=()
GPG_HOMES=()
TEST_PUB=""

cleanup() {
  local rc=$?
  set +e
  echo
  echo "== cleanup"
  if [[ -n "$SERVER_PID" ]]; then
    kill "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
  fi
  if [[ "$INSTALLED" == 1 ]]; then
    # Preflight guaranteed no user ref of $APP existed, so every match is ours.
    local refs
    refs=$(flatpak list --user --columns=ref | grep "^$APP" || true)
    if [[ -n "$refs" ]]; then
      # shellcheck disable=SC2086
      flatpak uninstall --user -y --noninteractive $refs
    fi
  fi
  local r
  for r in "${ADDED_REMOTES[@]}"; do
    if flatpak remotes --user --columns=name | grep -qx "$r"; then
      flatpak remote-delete --user --force "$r"
    fi
  done
  local h
  for h in "${GPG_HOMES[@]}"; do
    GNUPGHOME=$h gpgconf --kill gpg-agent 2>/dev/null
    case "$h" in /tmp/gpg.?*) rm -rf -- "$h" ;; esac
  done
  case "$TEST_PUB" in /tmp/fdtest.?*.gpg) rm -f -- "$TEST_PUB" ;; esac
  if [[ "$KEEP_WORK" != 1 && -d "$WORK" ]]; then
    chmod -R u+w -- "$WORK" 2>/dev/null
    rm -rf -- "${WORK:?}"
  fi
  echo "cleanup done (exit $rc)"
  exit "$rc"
}
trap cleanup EXIT

remote_add() { # remember the name first, so a half-added remote is still cleaned up
  ADDED_REMOTES+=("$1")
  shift
  flatpak remote-add --user "$@"
}
remote_delete() {
  flatpak remote-delete --user --force "$1"
}
uninstall_app() {
  local refs
  refs=$(flatpak list --user --columns=ref | grep "^$APP" || true)
  # shellcheck disable=SC2086
  [[ -z "$refs" ]] || flatpak uninstall --user -y --noninteractive $refs
}

# ---------------------------------------------------------------------------------------------
step "2. Owner key in flatpakref/flatpakrepo"
scripts/check-ref-key.sh firefox-dev.flatpakref "$OWNER_FPR"
scripts/check-ref-key.sh firefox-dev.flatpakrepo "$OWNER_FPR"

# ---------------------------------------------------------------------------------------------
step "3. Checker lint and bump dry run (on a copy)"
flatpak-external-data-checker --lint "$MANIFEST"
mkdir -p "$SRC"
git ls-files -z -co --exclude-standard | xargs -0 cp -P --parents -t "$SRC"
(
  cd "$SRC"
  export GIT_AUTHOR_NAME="Local Test" GIT_AUTHOR_EMAIL=local-test@example.invalid
  export GIT_COMMITTER_NAME="Local Test" GIT_COMMITTER_EMAIL=local-test@example.invalid
  git init -q -b main
  git add -A
  git commit -q -m "local test snapshot"
  before=$(git rev-parse HEAD)
  flatpak-external-data-checker --update --commit-to-current-branch "$MANIFEST"
  after=$(git rev-parse HEAD)
  if [[ "$before" != "$after" ]]; then
    echo "bump commit made: $(git log -1 --format=%s)"
    echo "files touched:"
    git diff --name-only "$before" "$after" | sed 's/^/  /'
  else
    echo "no bump commit (manifest already at the newest version)"
  fi
  echo "firefox tarball: $(grep -o 'https://download-installer[^ ]*linux-x86_64[^ ]*\.tar\.xz' "$MANIFEST" | head -n 1)"
)

# ---------------------------------------------------------------------------------------------
step "4. Throwaway signing key"
KEYGEN_HOME=$(mktemp -d /tmp/gpg.XXXX)
GPG_HOMES+=("$KEYGEN_HOME")
SIGN_HOME=$(mktemp -d /tmp/gpg.XXXX)
GPG_HOMES+=("$SIGN_HOME")
chmod 700 "$KEYGEN_HOME" "$SIGN_HOME"
TEST_PASS="local-test-$RANDOM-$RANDOM"
GNUPGHOME=$KEYGEN_HOME gpg --batch --quiet --pinentry-mode loopback --passphrase "$TEST_PASS" \
  --quick-gen-key "Local Test Key <local-test@example.invalid>" rsa2048 sign never 2>/dev/null
TEST_SECRET=$(GNUPGHOME=$KEYGEN_HOME gpg --batch --pinentry-mode loopback --passphrase "$TEST_PASS" \
  --armor --export-secret-keys)
TEST_PUB=$(mktemp /tmp/fdtest.XXXX.gpg)
GNUPGHOME=$KEYGEN_HOME gpg --batch --export > "$TEST_PUB"
GNUPGHOME=$KEYGEN_HOME gpgconf --kill gpg-agent

# Same call and output parsing as the CI "Import signing key" step.
import_out=$(GNUPGHOME=$SIGN_HOME GPG_PRIVATE_KEY="$TEST_SECRET" GPG_PASSPHRASE="$TEST_PASS" \
  scripts/import-gpg-key.sh)
unset TEST_SECRET TEST_PASS
echo "$import_out"
GPG_KEY_ID=$(sed -n 's/^GPG_KEY_ID=//p' <<<"$import_out")
GPG_FPR=$(sed -n 's/^GPG_FPR=//p' <<<"$import_out")
[[ -n "$GPG_KEY_ID" && -n "$GPG_FPR" ]] || fail "import-gpg-key.sh printed no key ID/fingerprint"

OWNER_PUB="$WORK/owner.gpg"
sed -n 's/^GPGKey=//p' firefox-dev.flatpakref | base64 -d > "$OWNER_PUB"
echo "owner public key decoded to $OWNER_PUB"

# ---------------------------------------------------------------------------------------------
step "5. Signed build (scripts/build-repo.sh, user installation for deps)"
(
  cd "$SRC"
  FLATPAK_USER=1 GPG_KEY_ID="$GPG_KEY_ID" GNUPGHOME="$SIGN_HOME" \
    scripts/build-repo.sh "$MANIFEST" build repo
)
COMMIT=$(ostree --repo="$SRC/repo" rev-parse "$REF")
echo "built commit: $COMMIT"
# ostree verifies against *.gpg keyrings in the homedir (like flatpak's trustedkeys.gpg), not
# against gpg 2.x's pubring.kbx, so verify with a separate home holding the public key only.
VERIFY_HOME=$(mktemp -d /tmp/gpg.XXXX)
GPG_HOMES+=("$VERIFY_HOME")
chmod 700 "$VERIFY_HOME"
cp "$TEST_PUB" "$VERIFY_HOME/trustedkeys.gpg"
show_out=$(ostree --repo="$SRC/repo" show --gpg-homedir="$VERIFY_HOME" "$REF")
echo "$show_out" | grep -E 'Good signature|Signature made|using RSA key' || true
grep -q 'Good signature' <<<"$show_out" || fail "commit has no good signature"
[[ -f "$SRC/repo/summary.sig" ]] || fail "repo/summary.sig missing"
echo "repo/summary.sig present"

# ---------------------------------------------------------------------------------------------
step "6. Stage the site (scripts/stage-site.sh, as CI)"
(
  cd "$SRC"
  scripts/stage-site.sh repo ../public
)
test_key_b64=$(base64 -w0 "$TEST_PUB")
for f in firefox-dev.flatpakref firefox-dev.flatpakrepo; do
  sed -i -e "s|^Url=.*|Url=$BASE_URL/|" -e "s|^GPGKey=.*|GPGKey=$test_key_b64|" "$PUBLIC/$f"
  scripts/check-ref-key.sh "$PUBLIC/$f" "$GPG_FPR"
done
[[ -f "$PUBLIC/firefox-dev.png" && -f "$PUBLIC/index.html" ]] || fail "staged png/index.html missing"
echo "staged firefox-dev.png and index.html present"
du -sh "$PUBLIC"

# ---------------------------------------------------------------------------------------------
step "7. Serve on $BASE_URL"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$PUBLIC" >/dev/null 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 50); do
  if curl -sf -o /dev/null "$BASE_URL/summary"; then break; fi
  sleep 0.2
done
curl -sf -o /dev/null "$BASE_URL/summary" || fail "http server did not come up on port $PORT"
echo "serving $PUBLIC (pid $SERVER_PID)"

# ---------------------------------------------------------------------------------------------
step "8. Signed remote and install (test key trusted)"
remote_add fdtest --gpg-import="$TEST_PUB" fdtest "$BASE_URL/"
flatpak remote-ls --user fdtest | grep "$APP" || fail "remote-ls fdtest lacks $APP"
INSTALLED=1
flatpak install --user -y --noninteractive fdtest "$APP"
info=$(flatpak remote-info --user fdtest "$APP")
echo "$info"
remote_commit=$(awk '/^ *Commit:/{print $2; exit}' <<<"$info")
[[ ${#remote_commit} -ge 12 && "$COMMIT" == "$remote_commit"* ]] \
  || fail "remote-info commit '$remote_commit' does not match built commit $COMMIT"
echo "remote-info commit matches built commit"
origin=$(flatpak info --user "$APP" | awk '/^ *Origin:/{print $2; exit}')
[[ "$origin" == fdtest ]] || fail "installed origin is '$origin', expected fdtest"
echo "installed from origin fdtest"
uninstall_app
remote_delete fdtest

# ---------------------------------------------------------------------------------------------
step "9. Negative test (client trusts only the owner key)"
# flatpak remote-add already fetches and verifies the signed summary, so the refusal can come
# from remote-add itself or, if it adds the remote, from remote-ls. Either must be a GPG error.
ADDED_REMOTES+=(fdtest-wrongkey)
if neg_out=$(flatpak remote-add --user --gpg-import="$OWNER_PUB" fdtest-wrongkey "$BASE_URL/" 2>&1); then
  if neg_out=$(flatpak remote-ls --user fdtest-wrongkey 2>&1); then
    echo "$neg_out"
    fail "remote-ls succeeded although the repo is not signed by the trusted key"
  fi
  echo "remote-add accepted the URL; remote-ls refused it"
else
  echo "remote-add refused the repo"
fi
grep -qiE 'signature|gpg|keyring' <<<"$neg_out" || fail "refused, but not for a signature reason: $neg_out"
echo "refused as expected: $neg_out"
if flatpak remotes --user --columns=name | grep -qx fdtest-wrongkey; then
  remote_delete fdtest-wrongkey
fi

# ---------------------------------------------------------------------------------------------
step "10. flatpakrepo and flatpakref"
remote_add fdrepo-test fdrepo-test "$BASE_URL/firefox-dev.flatpakrepo"
flatpak remote-ls --user fdrepo-test | grep "$APP" || fail "remote-ls fdrepo-test lacks $APP"
echo "flatpakrepo remote lists $APP"
remote_delete fdrepo-test

ADDED_REMOTES+=(firefoxdev-origin)
flatpak install --user -y --noninteractive --from "$BASE_URL/firefox-dev.flatpakref"
flatpak remotes --user --columns=name | grep -qx firefoxdev-origin \
  || fail "flatpakref install did not create remote firefoxdev-origin"
origin=$(flatpak info --user "$APP" | awk '/^ *Origin:/{print $2; exit}')
[[ "$origin" == firefoxdev-origin ]] || fail "flatpakref install origin is '$origin'"
echo "flatpakref install OK (origin firefoxdev-origin)"
uninstall_app
remote_delete firefoxdev-origin

# ---------------------------------------------------------------------------------------------
step "11. Workflow lint"
actionlint .github/workflows/publish.yml
echo "actionlint OK"

echo
echo "LOCAL TEST PASSED"
