#!/usr/bin/env bash
# Assemble the GitHub Pages site: the ostree repo at the root plus the flatpakref, flatpakrepo,
# PNG icon and index page.
#
# Usage: scripts/stage-site.sh <repo-dir> <out-dir>
# Run from the repository root (the committed files are read relative to it).
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <repo-dir> <out-dir>" >&2
  exit 2
fi
repo_dir=$1
out_dir=$2

if [[ -e "$out_dir" ]]; then
  echo "stage-site: $out_dir already exists" >&2
  exit 1
fi
if [[ ! -f "$repo_dir/config" ]]; then
  echo "stage-site: $repo_dir is not an ostree repo" >&2
  exit 1
fi

cp -a "$repo_dir" "$out_dir"
rm -rf "$out_dir/tmp" "$out_dir/state"
cp firefox-dev.flatpakref firefox-dev.flatpakrepo site/index.html "$out_dir/"
rsvg-convert -w 256 -h 256 files/Fx-Browser-Developer-icon-fullColor.svg -o "$out_dir/firefox-dev.png"

echo "stage-site: staged $out_dir"
