#!/bin/bash
# Decide whether the pacman repository has to be rebuilt. Runs as root in an up to date Arch container,
# inside a full clone (tags included).
#
# Env: SITE_URL    where the repository is published
#      GPG_KEY_ID  fingerprint of the signing key
#      FORCE       "true": rebuild even if what is published is fine
# Prints (and appends to $GITHUB_OUTPUT) build=true|false, tag=, commit=, pkgrel=.
#
# The published site is the state of truth (published.json, written by sign.sh):
#   - nothing published yet, or a newer release tag: build it, with the pkgrel of its PKGBUILD
#   - same release, but its binaries no longer load on today's Arch: rebuild it with pkgrel + 1
#   - anything unexpected (network, bad signature, failed install): fail, never publish on a guess
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${SITE_URL:?}" "${GPG_KEY_ID:?}"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Only releases contained in the checked out branch
tag=$(git tag --merged HEAD --list 'v*.ddg.*' | sort -V | tail -n1)
[[ $tag =~ ^v[0-9]+(\.[0-9]+)*\.ddg\.[0-9]+$ ]] || { echo "check: no usable release tag (got '$tag')" >&2; exit 1; }
version=${tag#v}
commit=$(git rev-parse "$tag^{commit}")
pkgrel=$(git show "$tag:packaging/aur/PKGBUILD" | sed -n 's/^pkgrel=\([0-9][0-9]*\)$/\1/p')
[[ $pkgrel ]] || { echo "check: no pkgrel in the PKGBUILD of $tag" >&2; exit 1; }

finish() {
  echo "check: $2"
  printf '%s\n' "build=$1" "tag=$tag" "commit=$commit" "pkgrel=$pkgrel" | tee -a "${GITHUB_OUTPUT:-/dev/null}"
  exit 0
}

code=$(curl -sSL --retry 3 -o "$tmp/published.json" -w '%{http_code}' "$SITE_URL/published.json")
case $code in
  404) finish true "nothing is published yet" ;;
  200) ;;
  *) echo "check: $SITE_URL/published.json answered HTTP $code" >&2; exit 1 ;;
esac
field() { sed -n "s/^ *\"$1\": \"\([0-9a-z.]*\)\",\{0,1\}\$/\1/p" "$tmp/published.json"; }
pub_version=$(field version); pub_pkgrel=$(field pkgrel)
[[ $pub_version && $pub_pkgrel =~ ^[0-9]+$ ]] || { echo "check: unreadable published.json" >&2; exit 1; }
echo "check: published $pub_version-$pub_pkgrel, latest release $version"

case $(vercmp "$version" "$pub_version") in
  1) finish true "new release $version" ;;
  0) pkgrel=$((pub_pkgrel + 1)) ;;
  *) echo "check: the published version is newer than the latest release" >&2; exit 1 ;;
esac
[[ ${FORCE:-} != true ]] || finish true "forced rebuild"

curl -fsSL --retry 3 -o "$tmp/key.asc" "$SITE_URL/ckb-next-ddg.asc"
rc=0
"$here/verify.sh" "$SITE_URL" "$tmp/key.asc" "$GPG_KEY_ID" "$pub_version-$pub_pkgrel" || rc=$?
case $rc in
  0) finish false "the published package is fine" ;;
  3) finish true "the published package needs a rebuild against the current libraries" ;;
  *) echo "check: the published repository could not be verified" >&2; exit 1 ;;
esac
