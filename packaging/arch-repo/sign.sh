#!/bin/bash
# Assemble and sign the site: package, pacman database, public key, published.json, index.html.
# The only script that sees the private key; it compiles and downloads nothing.
#
#   sign.sh PACKAGE SITE_DIR SITE_URL COMMIT
# Env: GPG_PRIVATE_KEY  armored private key, without passphrase
#      GPG_KEY_ID       its fingerprint
set -euo pipefail
set +x
pkg=$1; site=$2; url=$3; commit=$4
here=$(cd "$(dirname "$0")" && pwd)
[[ ${GPG_PRIVATE_KEY:-} && ${GPG_KEY_ID:-} ]] || { echo "sign: GPG_PRIVATE_KEY or GPG_KEY_ID is not set" >&2; exit 1; }
file=$(basename "$pkg")
[[ $file =~ ^ckb-next-ddg-([0-9]+(\.[0-9]+)*\.ddg\.[0-9]+)-([0-9]+)-x86_64\.pkg\.tar\.zst$ ]] || { echo "sign: unexpected package $file" >&2; exit 1; }
version=${BASH_REMATCH[1]}; pkgrel=${BASH_REMATCH[3]}

GNUPGHOME=$(mktemp -d); export GNUPGHOME
check=$(mktemp -d)
cleanup() { gpgconf --kill all || true; rm -rf "$GNUPGHOME" "$check"; }
trap cleanup EXIT
printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --quiet --import
unset GPG_PRIVATE_KEY

mkdir -p "$site/x86_64"
cp "$pkg" "$site/x86_64/"
cd "$site/x86_64"
gpg --batch --yes --local-user "$GPG_KEY_ID" --detach-sign "$file"
repo-add --sign --key "$GPG_KEY_ID" ckb-next-ddg.db.tar.gz "$file"
# repo-add leaves symlinks, which a Pages artifact does not keep
for f in ckb-next-ddg.db ckb-next-ddg.files; do
  for s in '' .sig; do cp --remove-destination "$(readlink -f "$f$s")" "$f$s"; done
done
gpg --batch --armor --export "$GPG_KEY_ID" > "$site/ckb-next-ddg.asc"

# Verify with the public key alone, in a separate keyring
for f in "$file" ckb-next-ddg.db ckb-next-ddg.files; do
  GNUPGHOME=$check gpg --batch --quiet --import "$site/ckb-next-ddg.asc"
  GNUPGHOME=$check gpg --batch --status-fd 1 --verify "$f.sig" "$f" 2>/dev/null | grep -q "^\[GNUPG:\] VALIDSIG .*$GPG_KEY_ID" ||
    { echo "sign: bad signature on $f" >&2; exit 1; }
done

printf '{\n  "version": "%s",\n  "pkgrel": "%s",\n  "commit": "%s"\n}\n' "$version" "$pkgrel" "$commit" > "$site/published.json"
sed -e "s|@URL@|$url|g" -e "s|@KEY@|$GPG_KEY_ID|g" -e "s|@VERSION@|$version-$pkgrel|g" "$here/index.html.in" > "$site/index.html"
echo "sign: $file signed by $GPG_KEY_ID"
