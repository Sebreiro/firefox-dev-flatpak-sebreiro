# Every version is set once, as a build arg in devcontainer.json; this file has no defaults.
# All are pinned except CLAUDE_CODE_VERSION, which is "latest" on purpose: Claude Code is the one
# tool that follows its newest release, and it updates itself after the build. The fingerprint of
# the key that signs Claude Code's release manifests is a build arg too.
#
# This container builds, signs and serves the Firefox Developer Edition flatpak repo locally, the
# same way the GitHub Actions workflow does. flatpak-builder runs its build steps in bubblewrap,
# which needs the --privileged run arg in devcontainer.json.

FROM debian:trixie-slim

# The slim image has C.UTF-8 built in and no locales package.
ARG TZ
ENV TZ="$TZ" LANG=C.UTF-8 DEVCONTAINER=true
ARG DEBIAN_FRONTEND=noninteractive

# All apt work is one layer, so the package lists never reach the image.
# The slim image's dpkg file "docker" excludes /usr/share/man. dpkg reads its config folder in name
# order and ignores names with a dot, so "zz-man-pages" sorts after it and puts man pages back.
# gnupg is the real package behind the gnupg2 name; it signs the local test repo. The official Node
# binary needs libatomic.so.1, which slim lacks. flatpak, flatpak-builder, ostree and appstream
# build and inspect the flatpak repo. flatpak checks parental controls over the system D-Bus before
# it installs an app (the Firefox BaseApp), so dbus-daemon and dbus-system-bus-common provide a
# system bus, which postStartCommand starts. librsvg2-common lets appstreamcli compose read the SVG
# icon, and librsvg2-bin provides rsvg-convert for the PNG icon. shellcheck backs actionlint's
# checks of workflow scripts; jq and xz-utils are for scripts and archives. The python3-* and
# gir1.2-* packages, bubblewrap and squashfs-tools are the runtime dependencies of
# flatpak-external-data-checker, copied from its dependencies.apt.txt (its own image is Debian
# trixie too). sqv checks Claude Code's signed manifest; apt depends on it too, but the build names
# it. gh comes from the official GitHub CLI apt repository, see
# https://github.com/cli/cli/blob/trunk/docs/install_linux.md
# dpkg still lists the man pages slim left out, so dpkg -S names the base packages that own them,
# and their reinstall puts the pages back. The upgrade first brings every base package to the
# archive's version, because apt skips, with only a note, the reinstall of a version the archive no
# longer has. The last check stops the build if a page of those packages is still missing.
RUN printf 'path-include /usr/share/man/man*\n' > /etc/dpkg/dpkg.cfg.d/zz-man-pages \
  && MAN_PKGS="$(dpkg -S '/usr/share/man/man*' | grep -v '^diversion ' | cut -d: -f1 | tr ',' '\n' | tr -d ' ' | sort -u)" \
  && apt-get update \
  && apt-get upgrade -y --no-install-recommends \
  && apt-get install -y --no-install-recommends ca-certificates curl \
  && mkdir -p -m 755 /etc/apt/keyrings \
  && curl -fsSL -o /etc/apt/keyrings/githubcli-archive-keyring.gpg https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && mkdir -p -m 755 /etc/apt/sources.list.d \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
       wget git openssh-client less procps sudo fzf zsh man-db unzip gnupg nano gh libatomic1 \
       sqv \
       flatpak flatpak-builder ostree appstream librsvg2-common librsvg2-bin dbus-daemon dbus-system-bus-common \
       shellcheck jq xz-utils \
       bubblewrap squashfs-tools \
       gir1.2-flatpak-1.0 gir1.2-glib-2.0 gir1.2-json-1.0 \
       python3 python3-aiodns python3-aiohttp python3-apt python3-brotli python3-cairo \
       python3-chardet python3-editorconfig python3-gi python3-github python3-jsonschema \
       python3-lxml python3-magic python3-packaging python3-pyelftools python3-ruamel.yaml \
       python3-semver python3-toml \
  && apt-get install -y --reinstall --no-install-recommends $MAN_PKGS \
  && MISSING="$(dpkg -L $MAN_PKGS | grep '^/usr/share/man/man[^/]*/.' | while read -r f; do [ -e "$f" ] || [ -L "$f" ] || echo "$f"; done)" \
  && { [ -z "$MISSING" ] || { printf 'man pages missing after the reinstall:\n%s\n' "$MISSING" >&2; exit 1; }; } \
  && rm -rf /var/lib/apt/lists/*

# Create the vscode user (UID and GID 1000, zsh, passwordless sudo) and the folders its volumes
# mount on. The repo is mounted at its host path (see devcontainer.json), so the image creates no
# workspace directory.
RUN groupadd --gid 1000 vscode \
  && useradd --uid 1000 --gid vscode --shell /bin/zsh --create-home vscode \
  && printf 'vscode ALL=(root) NOPASSWD:ALL\n' > /etc/sudoers.d/vscode \
  && chmod 0440 /etc/sudoers.d/vscode \
  && install -d -o vscode -g vscode /commandhistory /home/vscode/.claude \
  && install -o vscode -g vscode -m 0644 /dev/null /commandhistory/.zsh_history \
  && install -o vscode -g vscode -m 0644 /dev/null /commandhistory/.bash_history

# Install Node.js, for GSD's hooks and scripts and for npx; npm comes with it.
# Node comes from the official tarball of NODE_VERSION, checked against the release's
# SHASUMS256.txt before extraction. Its C headers and docs are left out.
ARG NODE_VERSION
RUN : "${NODE_VERSION:?NODE_VERSION build arg is required (set it in devcontainer.json)}" \
  && case "$(dpkg --print-architecture)" in \
       amd64) ARCH=x64 ;; \
       arm64) ARCH=arm64 ;; \
       *) echo "unsupported architecture: $(dpkg --print-architecture)" >&2; exit 1 ;; \
     esac \
  && N="node-v${NODE_VERSION}-linux-${ARCH}" \
  && mkdir -p /tmp/node \
  && cd /tmp/node \
  && curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/${N}.tar.gz" \
  && curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" \
  && grep " ${N}.tar.gz\$" SHASUMS256.txt | sha256sum -c - \
  && tar -xzf "${N}.tar.gz" -C /usr/local --strip-components=1 --no-same-owner \
       --exclude="$N/include" --exclude="$N/share/doc" --exclude="$N/CHANGELOG.md" --exclude="$N/README.md" \
  && cd / \
  && rm -rf /tmp/node

# Install git-delta. This step runs as root, so it needs no sudo. The .deb is checked against
# the SHA-256 pinned for this architecture before dpkg runs its maintainer scripts.
ARG GIT_DELTA_VERSION
ARG GIT_DELTA_SHA256_AMD64
ARG GIT_DELTA_SHA256_ARM64
RUN : "${GIT_DELTA_VERSION:?GIT_DELTA_VERSION build arg is required (set it in devcontainer.json)}" \
  && ARCH=$(dpkg --print-architecture) \
  && case "$ARCH" in \
       amd64) SHA="${GIT_DELTA_SHA256_AMD64:?GIT_DELTA_SHA256_AMD64 build arg is required (set it in devcontainer.json)}" ;; \
       arm64) SHA="${GIT_DELTA_SHA256_ARM64:?GIT_DELTA_SHA256_ARM64 build arg is required (set it in devcontainer.json)}" ;; \
       *) echo "unsupported architecture for git-delta: $ARCH" >&2; exit 1 ;; \
     esac \
  && DEB="/tmp/git-delta_${GIT_DELTA_VERSION}_${ARCH}.deb" \
  && wget -q --no-hsts -O "$DEB" "https://github.com/dandavison/delta/releases/download/${GIT_DELTA_VERSION}/git-delta_${GIT_DELTA_VERSION}_${ARCH}.deb" \
  && { echo "${SHA}  ${DEB}" | sha256sum -c - \
       || { echo "git-delta ${GIT_DELTA_VERSION} ${ARCH}: SHA-256 mismatch, check the pin in devcontainer.json" >&2; exit 1; }; } \
  && dpkg -i "$DEB" \
  && rm "$DEB"

# Install actionlint, the linter for the GitHub Actions workflow. The tarball is checked against
# the SHA-256 pinned for this architecture, then only the binary is extracted to /usr/local/bin.
ARG ACTIONLINT_VERSION
ARG ACTIONLINT_SHA256_AMD64
ARG ACTIONLINT_SHA256_ARM64
RUN : "${ACTIONLINT_VERSION:?ACTIONLINT_VERSION build arg is required (set it in devcontainer.json)}" \
  && ARCH=$(dpkg --print-architecture) \
  && case "$ARCH" in \
       amd64) SHA="${ACTIONLINT_SHA256_AMD64:?ACTIONLINT_SHA256_AMD64 build arg is required (set it in devcontainer.json)}" ;; \
       arm64) SHA="${ACTIONLINT_SHA256_ARM64:?ACTIONLINT_SHA256_ARM64 build arg is required (set it in devcontainer.json)}" ;; \
       *) echo "unsupported architecture for actionlint: $ARCH" >&2; exit 1 ;; \
     esac \
  && TGZ="/tmp/actionlint_${ACTIONLINT_VERSION}_linux_${ARCH}.tar.gz" \
  && wget -q --no-hsts -O "$TGZ" "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_${ARCH}.tar.gz" \
  && { echo "${SHA}  ${TGZ}" | sha256sum -c - \
       || { echo "actionlint ${ACTIONLINT_VERSION} ${ARCH}: SHA-256 mismatch, check the pin in devcontainer.json" >&2; exit 1; }; } \
  && tar -xzf "$TGZ" -C /usr/local/bin --no-same-owner actionlint \
  && rm "$TGZ" \
  && actionlint -version

# Install flatpak-external-data-checker, the tool that finds the newest Firefox Developer Edition
# release and rewrites the manifest's URLs and SHA-256s. It has no releases, so it is cloned at a
# pinned commit; git checks every object against that commit's hash. Its Python dependencies come
# from apt above. The launcher resolves its own symlink, so a link in /usr/local/bin works.
ARG FEDC_COMMIT
RUN : "${FEDC_COMMIT:?FEDC_COMMIT build arg is required (set it in devcontainer.json)}" \
  && git init -q /opt/flatpak-external-data-checker \
  && cd /opt/flatpak-external-data-checker \
  && git fetch -q --depth 1 https://github.com/flathub-infra/flatpak-external-data-checker.git "$FEDC_COMMIT" \
  && git -c advice.detachedHead=false checkout -q FETCH_HEAD \
  && { [ "$(git rev-parse HEAD)" = "$FEDC_COMMIT" ] \
       || { echo "flatpak-external-data-checker: HEAD is not $FEDC_COMMIT" >&2; exit 1; }; } \
  && rm -rf .git \
  && python3 -m compileall -q src \
  && ln -s /opt/flatpak-external-data-checker/flatpak-external-data-checker /usr/local/bin/flatpak-external-data-checker \
  && flatpak-external-data-checker --help > /dev/null

# Everything below runs as vscode, so its files are vscode's without a re-own.
# Claude Code's launcher lives in ~/.local/bin. Node's own prefix /usr/local
# is root's, so npm's global prefix is ~/.local too: `npm install -g`, which GSD's hints suggest,
# then works without sudo and puts its commands on the PATH.
USER vscode
ENV PATH=/home/vscode/.local/bin:$PATH NPM_CONFIG_PREFIX=/home/vscode/.local \
    SHELL=/bin/zsh EDITOR=nano VISUAL=nano

# oh-my-zsh with the powerlevel10k theme. The script clones both, because slim has no oh-my-zsh,
# and it needs the git, curl and zsh of the apt step. It is downloaded to a file and checked
# against its pinned SHA-256 before it runs, so a failed download or a replaced release asset
# stops the build. oh-my-zsh's fzf plugin loads fzf's key bindings through `fzf --zsh`. The
# script's .zshrc sets en_US.UTF-8, which slim lacks, so sed sets C.UTF-8 instead and drops the
# en_US LANGUAGE line. zsh and bash keep their history in the /commandhistory volume, each in its
# own file, because bash would read zsh's timestamped lines as commands.
ARG ZSH_IN_DOCKER_VERSION
ARG ZSH_IN_DOCKER_SHA256
RUN : "${ZSH_IN_DOCKER_VERSION:?ZSH_IN_DOCKER_VERSION build arg is required (set it in devcontainer.json)}" \
  && : "${ZSH_IN_DOCKER_SHA256:?ZSH_IN_DOCKER_SHA256 build arg is required (set it in devcontainer.json)}" \
  && wget -q --no-hsts -O /tmp/zsh-in-docker.sh "https://github.com/deluan/zsh-in-docker/releases/download/v${ZSH_IN_DOCKER_VERSION}/zsh-in-docker.sh" \
  && echo "${ZSH_IN_DOCKER_SHA256}  /tmp/zsh-in-docker.sh" | sha256sum -c - \
  && sh /tmp/zsh-in-docker.sh \
  -p git \
  -p fzf \
  -a "export HISTFILE=/commandhistory/.zsh_history" \
  -x \
  && sed -i -e "s/^export LANG=.*/export LANG='C.UTF-8'/" -e "s/^export LC_ALL=.*/export LC_ALL='C.UTF-8'/" \
       -e "/^export LANGUAGE=/d" "$HOME/.zshrc" \
  && printf '%s\n' 'export HISTFILE=/commandhistory/.bash_history' \
       'PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"' >> "$HOME/.bashrc" \
  && rm /tmp/zsh-in-docker.sh

# The flatpak volume (see devcontainer.json) mounts on ~/.local/share/flatpak. The folder exists in
# the image, owned by vscode, so a new volume takes that owner. It keeps the Flathub runtime, SDK
# and BaseApp (several GB) across rebuilds; postCreateCommand adds the Flathub remote to it.
RUN mkdir -p "$HOME/.local/share/flatpak"

# Install Claude Code as its native binary. It is the last step, so a cached layer only delays an
# update that Claude Code makes on its own. sqv, from the apt step, checks the release manifest's
# signature and prints the signing key's fingerprint, which must equal the pinned one. Releases
# before 2.1.89 have no signature and stop here with a message that says so. The binary is checked
# against the SHA-256 in the signed manifest before it runs, and the copy that `claude install`
# puts in ~/.local/share/claude is checked against it again. JSON is parsed with grep, because
# running node here would leave a compile cache in /tmp. The temporary CLAUDE_CONFIG_DIR keeps
# install-time config out of /home/vscode/.claude, where the config volume is mounted. `claude
# install` also runs an npm uninstall of the npm package, whose log in ~/.npm names the build
# host's kernel, so the step deletes ~/.npm, and every /tmp entry vscode owns, which a remapped
# UID could not write.
ARG CLAUDE_CODE_VERSION
ARG CLAUDE_CODE_SIGNING_KEY_FPR
RUN : "${CLAUDE_CODE_VERSION:?CLAUDE_CODE_VERSION build arg is required (set it in devcontainer.json)}" \
  && : "${CLAUDE_CODE_SIGNING_KEY_FPR:?CLAUDE_CODE_SIGNING_KEY_FPR build arg is required (set it in devcontainer.json)}" \
  && case "$(dpkg --print-architecture)" in \
       amd64) PLATFORM=linux-x64 ;; \
       arm64) PLATFORM=linux-arm64 ;; \
       *) echo "unsupported architecture for Claude Code: $(dpkg --print-architecture)" >&2; exit 1 ;; \
     esac \
  && BASE=https://downloads.claude.ai/claude-code-releases \
  && case "$CLAUDE_CODE_VERSION" in \
       latest|stable) VERSION="$(curl -fsSL "$BASE/$CLAUDE_CODE_VERSION")" ;; \
       *) VERSION="$CLAUDE_CODE_VERSION" ;; \
     esac \
  && { printf '%s' "$VERSION" | grep -Eqx '[0-9]+[.][0-9]+[.][0-9]+' \
       || { echo "Claude Code: not a version: $VERSION" >&2; exit 1; }; } \
  && DL="$(mktemp -d)" \
  && { curl -fsSL -o "$DL/manifest.json" "$BASE/$VERSION/manifest.json" \
       || { echo "Claude Code $VERSION: no release manifest, check CLAUDE_CODE_VERSION in devcontainer.json" >&2; exit 1; }; } \
  && { curl -fsSL -o "$DL/manifest.json.sig" "$BASE/$VERSION/manifest.json.sig" \
       || { echo "Claude Code $VERSION: no manifest signature; releases before 2.1.89 are unsigned, so pin 2.1.89 or later" >&2; exit 1; }; } \
  && curl -fsSL -o "$DL/key.asc" https://downloads.claude.ai/keys/claude-code.asc \
  && { [ "$(sqv --keyring "$DL/key.asc" "$DL/manifest.json.sig" "$DL/manifest.json")" = "$CLAUDE_CODE_SIGNING_KEY_FPR" ] \
       || { echo "Claude Code $VERSION: manifest signature check failed" >&2; exit 1; }; } \
  && MANIFEST="$(tr -d ' \n\r\t' < "$DL/manifest.json")" \
  && { [ "$(printf '%s' "$MANIFEST" | grep -o '"version":"[^"]*"' | cut -d'"' -f4)" = "$VERSION" ] \
       || { echo "Claude Code $VERSION: the signed manifest names another version" >&2; exit 1; }; } \
  && SHA="$(printf '%s' "$MANIFEST" | grep -o "\"$PLATFORM\":{[^}]*}" | grep -o '"checksum":"[0-9a-f]\{64\}"' | cut -d'"' -f4)" \
  && { [ "${#SHA}" -eq 64 ] \
       || { echo "Claude Code $VERSION $PLATFORM: no SHA-256 in the manifest" >&2; exit 1; }; } \
  && curl -fsSL -o "$DL/claude" "$BASE/$VERSION/$PLATFORM/claude" \
  && { echo "$SHA  $DL/claude" | sha256sum -c - \
       || { echo "Claude Code $VERSION $PLATFORM: SHA-256 mismatch" >&2; exit 1; }; } \
  && chmod +x "$DL/claude" \
  && CLAUDE_CONFIG_DIR="$DL/config" "$DL/claude" install "$VERSION" \
  && { echo "$SHA  $HOME/.local/share/claude/versions/$VERSION" | sha256sum -c - \
       || { echo "Claude Code $VERSION $PLATFORM: the installed binary is not the checked download" >&2; exit 1; }; } \
  && case "$(CLAUDE_CONFIG_DIR="$DL/config" "$HOME/.local/bin/claude" --version)" in \
       "$VERSION "*) ;; \
       *) echo "Claude Code $VERSION: the installed launcher reports another version" >&2; exit 1 ;; \
     esac \
  && rm -rf "$DL" "$HOME/.cache" "$HOME/.npm" \
  && find /tmp -mindepth 1 -maxdepth 1 -user vscode -exec rm -rf {} +
