#!/usr/bin/env bash
# HorOS Linux — ISO'ya gömülecek çevrimdışı pacman deposunu hazırlar.
#
# Kullanım: sudo ./make-offline-repo.sh [--refresh]
#
# Depo offline/repo altında oluşur; build.sh bunu ISO'nun
# /usr/share/horos/offline/repo yoluna kopyalar. limon kaynak ağacı ve pip
# tekerlekleri de offline/ altına indirilir (çevrimdışı kurulumda git/pip
# PyPI'ye gitmez).
#
# Not: Depo, çalıştırıldığı andaki Arch paket sürümlerini dondurur.
# Güncellemek için --refresh kullan.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

refresh=0
for arg in "$@"; do
  case "$arg" in
    --refresh) refresh=1 ;;
    -h|--help)
      echo "usage: sudo ./make-offline-repo.sh [--refresh]"
      echo "  --refresh  redownload packages, limon, wheels"
      exit 0
      ;;
    *)
      echo "error: unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

command -v pacman >/dev/null || { echo "error: pacman: command not found" >&2; exit 1; }
command -v repo-add >/dev/null || { echo "error: repo-add: command not found" >&2; exit 1; }

EDITION_FILE="$ROOT/airootfs/usr/share/horos/edition"
EDITION="$(head -n1 "$EDITION_FILE" 2>/dev/null || true)"
PROFILE_DIR="$ROOT/airootfs/usr/share/horos/profiles"
if [[ -z "$EDITION" || ! -f "$PROFILE_DIR/$EDITION/packages" ]]; then
  echo "error: bad edition in ${EDITION_FILE}: '${EDITION:-}'" >&2
  exit 1
fi

OFFLINE_DIR="$ROOT/offline"
CACHE_DIR="$OFFLINE_DIR/cache"
REPO_DIR="$OFFLINE_DIR/repo"
WHEELS_DIR="$OFFLINE_DIR/wheels"
STAMP="$OFFLINE_DIR/.stamp"
LIMON_REPO="https://github.com/horoslinux/limon.git"
mkdir -p "$CACHE_DIR" "$OFFLINE_DIR" "$WHEELS_DIR"

# Paket listesi:
#   - ortak + sürüm profili
#   - archinstall'ın base paketleri (base, linux, microcode, sudo, mkinitcpio...)
#   - installer'ın donanım/dosya sistemine göre hedefe ekleyebileceği paketler
# Superset olması zarar vermez; eksik paket çevrimdışı kurulumu durdurur.
# Canlı ISO paketleri (packages.x86_64) buraya GİRMEZ: hedef sisteme kurulmazlar.
mapfile -t packages < <(
  {
    sed -e 's/#.*//' -e 's/[[:space:]]//g' \
      "$PROFILE_DIR/common/packages" "$PROFILE_DIR/$EDITION/packages"
    cat <<'EOF'
base
linux
linux-firmware
mkinitcpio
e2fsprogs
dosfstools
xdg-utils
amd-ucode
intel-ucode
archlinux-keyring
sudo
grub
efibootmgr
btrfs-progs
cryptsetup
snapper
snap-pac
grub-btrfs
inotify-tools
nvidia-open
nvidia-utils
mesa
sof-firmware
virtualbox-guest-utils
open-vm-tools
qemu-guest-agent
spice-vdagent
wpa_supplicant
python
python-pip
python-requests
git
EOF
  } | awk 'NF && !seen[$0]++'
)

(( ${#packages[@]} > 0 )) || { echo "error: empty package list" >&2; exit 1; }

stamp="$(printf '%s\n' "${packages[@]}" | sha256sum | awk '{print $1}')"
if (( ! refresh )) && [[ -f "$STAMP" && -f "$REPO_DIR/horos-offline.db" ]] \
   && [[ "$(cat "$STAMP")" == "$stamp" ]]; then
  echo "up to date: $REPO_DIR"
else
  echo "+ pacman -Syw ${#packages[@]} packages --cachedir $CACHE_DIR"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/db" "$CACHE_DIR"

  # pacman 7 indirmeleri varsayılan olarak "alpm" kullanıcısına devreder
  # (DownloadUser). Geçici dbpath yalnızca root'a ait olduğu için indirme
  # "Permission denied" ile düşer. Geçici yapılandırmada bu satırı kaldırınca
  # indirme, betiği çalıştıran kullanıcı olarak yapılır.
  PACMAN_CONF="$tmp/pacman.conf"
  sed -E '/^[[:space:]]*DownloadUser[[:space:]]*=/d' /etc/pacman.conf > "$PACMAN_CONF"

  # Boş dbpath: host'ta kurulu paketler bağımlılık çözümlemesini kısaltmasın.
  pacman -Syy --noconfirm --dbpath "$tmp/db" --cachedir "$CACHE_DIR" \
    --config "$PACMAN_CONF" >/dev/null
  pacman -Syw --noconfirm --dbpath "$tmp/db" --cachedir "$CACHE_DIR" \
    --config "$PACMAN_CONF" "${packages[@]}" >/dev/null

  # İndirilen paket dosyalarını (URL değil, ad) al. Eski %f desteklenmezse
  # önbellekteki tüm paket dosyalarına geri düş.
  mapfile -t files < <(
    pacman -Sp --print-format '%f' --dbpath "$tmp/db" \
      --config "$PACMAN_CONF" "${packages[@]}" 2>/dev/null | sed '/^$/d'
  )
  if (( ${#files[@]} == 0 )); then
    mapfile -t files < <(
      find "$CACHE_DIR" -maxdepth 1 -type f -name '*.pkg.tar.*' \
        ! -name '*.sig' -printf '%f\n' | sort
    )
  fi
  (( ${#files[@]} > 0 )) || { echo "error: pacman -Sp returned no packages" >&2; exit 1; }

  rm -rf "$REPO_DIR"
  mkdir -p "$REPO_DIR"
  repo_pkgs=()
  for f in "${files[@]}"; do
    f="${f##*/}"   # %f bazen tam yol/URL dönebilir; yalnızca dosya adı gerekir
    [[ -f "$CACHE_DIR/$f" ]] || { echo "error: not downloaded: $f" >&2; exit 1; }
    # repo-add DB'ye sadece dosya adını yazar; asıl .pkg.tar.* dosyaları DB ile
    # aynı dizinde olmalı. Cache'den repo'ya kopyala/linkle (ISO yalnızca repo'yu taşır).
    ln "$CACHE_DIR/$f" "$REPO_DIR/$f" 2>/dev/null || cp "$CACHE_DIR/$f" "$REPO_DIR/$f"
    repo_pkgs+=("$REPO_DIR/$f")
  done

  repo-add -q "$REPO_DIR/horos-offline.db.tar.gz" "${repo_pkgs[@]}"

  # Önbellekte yalnızca güncel paketleri tut (ISO'ya yalnızca repo kopyalanır).
  mapfile -t cached < <(
    find "$CACHE_DIR" -maxdepth 1 -type f -name '*.pkg.tar.*' \
      ! -name '*.sig' -printf '%f\n' | sort
  )
  if (( ${#cached[@]} > 0 )); then
    comm -23 <(printf '%s\n' "${cached[@]}" | sort) \
             <(printf '%s\n' "${files[@]}" | sed 's#.*/##' | sort) |
      while read -r old; do
        [[ -n "$old" ]] && rm -f "$CACHE_DIR/$old"
      done
  fi
  printf '%s\n' "$stamp" > "$STAMP"
  echo "$(find "$REPO_DIR" -maxdepth 1 -name '*.pkg.tar.*' | wc -l) packages in $REPO_DIR"
fi

# limon kaynağı: çevrimdışı kurulumda git olmadan kopyalanır.
if (( refresh )) || [[ ! -f "$OFFLINE_DIR/limon/pyproject.toml" ]]; then
  echo "+ git clone --depth 1 $LIMON_REPO $OFFLINE_DIR/limon"
  rm -rf "$OFFLINE_DIR/limon"
  if ! git clone --depth 1 "$LIMON_REPO" "$OFFLINE_DIR/limon"; then
    echo "error: git clone $LIMON_REPO failed" >&2
    exit 1
  fi
  rm -rf "$OFFLINE_DIR/limon/.git"
fi

# limon'un sanal ortamı için Python tekerlekleri. Çevrimdışı kurulum
# `pip --no-index` kullanır; PyPI'ye hiç çıkmaz. Seçilen sağlayıcının SDK'sı
# da (openai/gemini/claude) eksiksiz kurulsun diye "all" extras'ı indirilir.
if (( refresh )) || ! compgen -G "$WHEELS_DIR/*.whl" >/dev/null; then
  echo "+ python3 -m pip download --dest $WHEELS_DIR"
  if ! python3 -m pip --version >/dev/null 2>&1; then
    echo "error: python-pip: not installed (pacman -S python-pip)" >&2
    exit 1
  fi
  # Sağlayıcı SDK listesini limon'un pyproject.toml dosyasından oku.
  mapfile -t limon_extras < <(
    python3 - "$OFFLINE_DIR/limon/pyproject.toml" <<'PY'
import sys
import tomllib

with open(sys.argv[1], "rb") as f:
    data = tomllib.load(f)
extras = data.get("project", {}).get("optional-dependencies", {}).get("all", [])
if not extras:
    sys.exit("error: empty optional-dependencies.all in pyproject.toml")
for req in extras:
    print(req)
PY
  )
  if (( ${#limon_extras[@]} == 0 )); then
    echo "error: no extras in $OFFLINE_DIR/limon/pyproject.toml" >&2
    exit 1
  fi
  rm -f "$WHEELS_DIR"/*.whl
  python3 -m pip download --disable-pip-version-check \
    --only-binary=:all: --dest "$WHEELS_DIR" \
    "requests>=2.31.0" setuptools wheel "${limon_extras[@]}"
fi

echo "$REPO_DIR"
