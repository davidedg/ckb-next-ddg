#!/bin/bash
# Build the package of a release, unsigned. Runs as root in a throwaway Arch container (base-devel).
#
#   build.sh TAG COMMIT PKGREL OUTDIR
# The PKGBUILD is the one of the tag; only pkgrel changes, for rebuilds of the same release.
set -euo pipefail
tag=$1; commit=$2; pkgrel=$3; out=$4
[[ $pkgrel =~ ^[0-9]+$ ]]
name=ckb-next-ddg-${tag#v}-$pkgrel-x86_64.pkg.tar.zst

id builder >/dev/null 2>&1 || useradd -m builder
echo 'builder ALL=(ALL) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/builder
work=$(mktemp -d); chmod 755 "$work"
git show "$tag:packaging/aur/PKGBUILD" | sed "s/^pkgrel=.*/pkgrel=$pkgrel/" > "$work/PKGBUILD"
chown -R builder "$work"

cd "$work"
su builder -c "MAKEFLAGS=-j$(nproc) PACKAGER='ckb-next-ddg CI <noreply@github.com>' makepkg -s --noconfirm --noprogressbar"
built=$(git -c safe.directory='*' -C "$work/ckb-next-ddg" rev-parse "$tag^{commit}")
[[ $built == "$commit" ]] || { echo "build: $tag is $built on GitHub, expected $commit" >&2; exit 1; }
mkdir -p "$out"
cp "$work/$name" "$out/"   # the debug package is not published
