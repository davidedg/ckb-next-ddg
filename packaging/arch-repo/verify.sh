#!/bin/bash
# Install ckb-next-ddg from a repository as a user would, signatures required, and check that every
# binary finds its libraries and symbols. Changes the system: only for a throwaway Arch container, as root.
#
#   verify.sh [--refusal] BASE_URL KEY_FILE FINGERPRINT VERSION-PKGREL
#     --refusal  first check that pacman refuses the repository while the key is not trusted
# Exit status: 0 fine, 3 installed but with missing libraries or symbols, 1 anything else.
set -euo pipefail
refusal=false; if [[ $1 == --refusal ]]; then refusal=true; shift; fi
base=$1; key=$2; fpr=$3; want=$4
fail() { echo "verify: $*" >&2; exit 1; }

found=$(gpg --batch --show-keys --with-colons "$key" 2>/dev/null | awk -F: '$1 == "pub" {p = 1} $1 == "fpr" && p {print $10; p = 0}')
[[ $found == "$fpr" ]] || fail "the key file holds '$found', expected $fpr"

pacman-key --init >/dev/null 2>&1
pacman-key --populate archlinux >/dev/null 2>&1
pacman -Syu --noconfirm --noprogressbar >/dev/null

# shellcheck disable=SC2016  # $arch is for pacman
printf '\n[ckb-next-ddg]\nSigLevel = Required\nServer = %s/$arch\n' "$base" >> /etc/pacman.conf
if $refusal; then
  # "n": do not look the key up on the keyservers
  out=$(LC_ALL=C pacman -Sy <<< n 2>&1) && fail "accepted without the key"
  grep -q "key \"$fpr\"" <<< "$out" || fail "refused, but not because of the key: $out"
  echo "verify: refused while the key is not trusted"
fi
pacman-key --add "$key" >/dev/null 2>&1
pacman-key --lsign-key "$fpr" >/dev/null 2>&1
pacman -Sy --noconfirm --noprogressbar ckb-next-ddg/ckb-next-ddg || fail "cannot install the package"
[[ $(pacman -Q ckb-next-ddg) == "ckb-next-ddg $want" ]] || fail "installed $(pacman -Q ckb-next-ddg), expected $want"

elf=0; bad=0
while IFS= read -r f; do
  [[ -f $f && $(head -c4 "$f" | od -An -tx1 | tr -d ' ') == 7f454c46 ]] || continue
  elf=$((elf + 1))
  # ldd can fail by itself on a broken binary: its messages count, not its status
  report=$(LC_ALL=C ldd -r "$f" 2>&1 || true)
  if grep -E 'not found|undefined symbol|symbol lookup error' <<< "$report"; then bad=$((bad + 1)); echo "verify: broken: $f"; fi
done < <(pacman -Qlq ckb-next-ddg | grep -v '/$')
[[ $elf -ge 2 ]] || fail "only $elf binaries in the package"
echo "verify: $want, $elf binaries, $bad broken"
[[ $bad -eq 0 ]] || exit 3
