#!/usr/bin/env bash
# usage: sudo ./scripts/make-plasma-setup.sh [--refresh]
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/airootfs/usr/share/horos/firstboot"
SRC_PKGBUILD="$ROOT/pkgbuilds/plasma-setup/PKGBUILD"
REPO_URL="https://invent.kde.org/plasma/plasma-setup.git"

refresh=0
for arg in "$@"; do
  case "$arg" in
    --refresh) refresh=1 ;;
    -h|--help) echo "usage: sudo ./scripts/make-plasma-setup.sh [--refresh]"; exit 0 ;;
    *) echo "error: unknown option: $arg" >&2; exit 1 ;;
  esac
done

die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "must be root: sudo $0"
for c in makepkg git pacman runuser; do command -v "$c" >/dev/null || die "$c: command not found"; done
[[ -f "$SRC_PKGBUILD" ]] || die "missing $SRC_PKGBUILD"

installed="$(pacman -Q plasma-workspace 2>/dev/null | awk '{print $2}' || true)"
series="$(sed -nE 's/^([0-9]+\.[0-9]+)\..*/\1/p' <<<"$installed")"
echo "+ git ls-remote --tags --refs $REPO_URL 'v6.*'"
mapfile -t tags < <(git ls-remote --tags --refs "$REPO_URL" 'v6.*' 2>/dev/null \
  | awk -F/ '{print $NF}' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
  | awk -F. '$3 < 80' | sort -V)
(( ${#tags[@]} > 0 )) || die "git ls-remote --tags $REPO_URL failed"

pkgver=""
if [[ -n "$series" ]]; then
  pkgver="$(printf '%s\n' "${tags[@]}" | grep -E "^${series//./\\.}\.[0-9]+$" | tail -n1 || true)"
fi
if [[ -z "$pkgver" ]]; then
  pkgver="${tags[-1]}"
  echo "warning: no ${series:-?}.x tag, using v$pkgver" >&2
fi
echo "plasma-setup v$pkgver (plasma-workspace ${installed:-none})"

mkdir -p "$OUT"
if (( ! refresh )) && compgen -G "$OUT/plasma-setup-$pkgver-*.pkg.tar.*" >/dev/null; then
  echo "up to date: $(ls "$OUT"/plasma-setup-"$pkgver"-*.pkg.tar.* | head -n1)"
  exit 0
fi

mapfile -t deps < <(
  ( source "$SRC_PKGBUILD"; printf '%s\n' "${depends[@]}" "${makedepends[@]}" ) | sed 's/[<>=].*//' | sort -u
)
echo "+ pacman -S --needed --noconfirm ${deps[*]}"
if ! pacman -S --needed --noconfirm "${deps[@]}"; then
  die "pacman -S failed (404 = stale sync databases): run 'pacman -Syu' and retry"
fi

build_user="${SUDO_USER:-nobody}"
[[ "$build_user" == root ]] && build_user=nobody
work="$(mktemp -d /tmp/horos-plasma-setup.XXXXXX)"
trap 'rm -rf "$work"' EXIT
sed "s/^pkgver=.*/pkgver=$pkgver/" "$SRC_PKGBUILD" > "$work/PKGBUILD"
chown -R "$build_user" "$work"

echo "+ runuser -u $build_user -- makepkg -f --noconfirm --nodeps"
( cd "$work" && runuser -u "$build_user" -- env HOME="$work" makepkg -f --noconfirm --nodeps )

shopt -s nullglob
built=("$work"/plasma-setup-[0-9]*.pkg.tar.*)
(( ${#built[@]} > 0 )) || die "makepkg produced no package"
rm -f "$OUT"/plasma-setup-[0-9]*.pkg.tar.*
echo "+ cp ${built[*]##*/} $OUT/"
cp -f "${built[@]}" "$OUT/"
