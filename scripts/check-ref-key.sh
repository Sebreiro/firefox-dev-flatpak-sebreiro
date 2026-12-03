#!/usr/bin/env bash
# Check that the GPGKey= of a .flatpakref or .flatpakrepo is the expected key.
#
# Usage: scripts/check-ref-key.sh <file.flatpakref|file.flatpakrepo> <expected-fingerprint>
# Prints "OK <file> <fpr>" and exits 0 on a match; prints the problem to stderr and exits 1
# on a mismatch or when the file has no GPGKey= line.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <file.flatpakref|file.flatpakrepo> <expected-fingerprint>" >&2
  exit 2
fi
file=$1
expected=$2

key=$(sed -n 's/^GPGKey=//p' "$file" | head -n 1)
if [[ -z "$key" ]]; then
  echo "check-ref-key: no GPGKey= line in $file" >&2
  exit 1
fi

home=$(mktemp -d /tmp/gpgchk.XXXX)
trap 'gpgconf --homedir "$home" --kill all >/dev/null 2>&1 || true; rm -rf "$home"' EXIT

fpr=$(printf '%s' "$key" | base64 -d \
  | gpg --homedir "$home" --batch --show-keys --with-colons 2>/dev/null \
  | awk -F: '$1=="fpr"{print $10; exit}') || true

if [[ -z "$fpr" ]]; then
  echo "check-ref-key: GPGKey= in $file does not decode to an OpenPGP key" >&2
  exit 1
fi

if [[ "${fpr^^}" != "${expected^^}" ]]; then
  echo "check-ref-key: $file has key $fpr, expected $expected" >&2
  exit 1
fi

echo "OK $file $fpr"
