#!/usr/bin/env bash
# HorOS Linux — ISO'ya gömülecek çevrimdışı pacman deposunu hazırlar.
#
# Kullanım: sudo ./scripts/make-offline-repo.sh [--refresh]
#
# Depo offline/repo altında oluşur; build.sh bunu ISO'nun
# /usr/share/horos/offline/repo yoluna kopyalar. limon kaynak ağacı ve pip
# tekerlekleri de offline/ altına indirilir (çevrimdışı kurulumda git/pip
# PyPI'ye gitmez).
#
# Not: Depo, çalıştırıldığı andaki Arch paket sürümlerini dondurur.
# Güncellemek için --refresh kullan.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

refresh=0
for arg in "$@"; do
  case "$arg" in
    --refresh) refresh=1 ;;
    -h|--help)
      echo "usage: sudo ./scripts/make-offline-repo.sh [--refresh]"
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
command -v bsdtar >/dev/null || { echo "error: bsdtar: command not found" >&2; exit 1; }

# İndirilen paketler önbellekte kalır; geçici ayna kesintilerinde yeniden dene.
pacman_download_with_retries() {
  local attempt
  for attempt in 1 2 3; do
    if (( attempt == 1 )); then
      pacman "$@" && return 0
    else
      pacman --disable-download-timeout "$@" && return 0
    fi
    if (( attempt < 3 )); then
      echo "warning: pacman download failed, retrying ($attempt/3)" >&2
      sleep $(( attempt * 3 ))
    fi
  done
  return 1
}

shopt -s nullglob
setup_pkgs=("$ROOT"/airootfs/usr/share/horos/firstboot/plasma-setup-[0-9]*.pkg.tar.*)
if (( ${#setup_pkgs[@]} != 1 )); then
  echo "error: expected exactly one plasma-setup package" >&2
  exit 1
fi
setup_pkg="${setup_pkgs[0]}"
setup_info="$(bsdtar -xOf "$setup_pkg" .PKGINFO)" || exit 1
setup_files="$(bsdtar -tf "$setup_pkg")" || exit 1
if ! grep -Eq '^\.?/?usr/lib/systemd/system/plasma-setup\.service$' <<<"$setup_files"; then
  echo "error: plasma-setup package lacks plasma-setup.service" >&2
  exit 1
fi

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
    sed -n 's/^depend = //p' <<<"$setup_info" | sed 's/[<>=].*//'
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
  pacman_download_with_retries -Syy --noconfirm --dbpath "$tmp/db" --cachedir "$CACHE_DIR" \
    --config "$PACMAN_CONF" >/dev/null
  pacman_download_with_retries -Syw --noconfirm --dbpath "$tmp/db" --cachedir "$CACHE_DIR" \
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

# Yerel Plasma Setup paketini bağımlılıklarıyla aynı depoda yayımla.
cp -f "$setup_pkg" "$REPO_DIR/"
repo-add -q "$REPO_DIR/horos-offline.db.tar.gz" "$REPO_DIR/${setup_pkg##*/}"

# LIMON_SOURCE_DIR açıkça verilirse yerel kaynak kullanılır. Varsayılan kaynak
# GitHub'daki en son yayımlanmış kararlı sürümdür.
limon_local="${LIMON_SOURCE_DIR:-}"
if [[ -n "$limon_local" && -f "$limon_local/pyproject.toml" && -d "$limon_local/limon" ]]; then
  if [[ "$limon_local" -ef "$OFFLINE_DIR/limon" ]]; then
    echo "error: Limon source must be outside the offline staging directory" >&2
    exit 1
  fi
  echo "+ staging Limon from $limon_local"
  limon_tmp="$(mktemp -d "$OFFLINE_DIR/.limon.XXXXXX")"
  tar -C "$limon_local" --exclude='__pycache__' --exclude='*.pyc' --exclude='.env' \
    -cf - pyproject.toml README.md LICENSE limon | tar -C "$limon_tmp" -xf -
  rm -rf "$OFFLINE_DIR/limon"
  mv "$limon_tmp" "$OFFLINE_DIR/limon"
  rm -f "$OFFLINE_DIR/.limon-release"
elif [[ -n "${LIMON_SOURCE_DIR:-}" ]]; then
  echo "error: invalid LIMON_SOURCE_DIR: $limon_local" >&2
  exit 1
else
  limon_tag="$(python3 - <<'PY'
import json
import urllib.request

url = 'https://api.github.com/repos/horoslinux/limon/releases/latest'
request = urllib.request.Request(url, headers={'Accept': 'application/vnd.github+json', 'User-Agent': 'horcore-build'})
with urllib.request.urlopen(request, timeout=30) as response:
    tag = json.load(response)['tag_name']
if not isinstance(tag, str) or not tag or tag.startswith('-'):
    raise SystemExit('invalid Limon release tag')
print(tag)
PY
  )" || { echo "error: cannot resolve latest Limon release" >&2; exit 1; }
  if (( refresh )) || [[ ! -f "$OFFLINE_DIR/limon/pyproject.toml" ]] \
     || [[ "$(cat "$OFFLINE_DIR/.limon-release" 2>/dev/null || true)" != "$limon_tag" ]]; then
    echo "+ staging Limon release $limon_tag"
    limon_tmp="$(mktemp -d "$OFFLINE_DIR/.limon.XXXXXX")"
    if ! git clone --depth 1 --branch "$limon_tag" "$LIMON_REPO" "$limon_tmp/source"; then
      rm -rf "$limon_tmp"
      echo "error: Limon release checkout failed" >&2
      exit 1
    fi
    if [[ ! -f "$limon_tmp/source/pyproject.toml" || ! -d "$limon_tmp/source/limon" ]]; then
      rm -rf "$limon_tmp"
      echo "error: Limon release has unexpected source layout" >&2
      exit 1
    fi
    rm -rf "$limon_tmp/source/.git" "$OFFLINE_DIR/limon"
    mv "$limon_tmp/source" "$OFFLINE_DIR/limon"
    rmdir "$limon_tmp"
    printf '%s\n' "$limon_tag" > "$OFFLINE_DIR/.limon-release"
  else
    echo "Limon release $limon_tag already staged"
  fi
fi

# Temel, sağlayıcı ve derleme bağımlılıklarını aynı wheelhouse içine al.
# pyproject değişirse eski tekerlekler bulunsa bile yeniden indir.
requirements="$(python3 "$ROOT/scripts/limon-wheel-requirements.py" "$OFFLINE_DIR/limon/pyproject.toml")"
[[ -n "$requirements" ]] || { echo "error: empty Limon requirements" >&2; exit 1; }
wheel_stamp="$(printf '%s\n' "$requirements" | sha256sum | awk '{print $1}')"
if (( refresh )) || ! compgen -G "$WHEELS_DIR/*.whl" >/dev/null \
   || [[ ! -f "$OFFLINE_DIR/.wheels-stamp" ]] \
   || [[ "$(cat "$OFFLINE_DIR/.wheels-stamp" 2>/dev/null)" != "$wheel_stamp" ]]; then
  if ! python3 -m pip --version >/dev/null 2>&1; then
    echo "error: python-pip: not installed (pacman -S python-pip)" >&2
    exit 1
  fi
  mapfile -t limon_requirements <<< "$requirements"
  wheel_tmp="$(mktemp -d "$OFFLINE_DIR/.wheels.XXXXXX")"
  echo "+ python3 -m pip download Limon dependencies"
  if ! python3 -m pip download --disable-pip-version-check \
    --only-binary=:all: --dest "$wheel_tmp" "${limon_requirements[@]}"; then
    rm -rf "$wheel_tmp"
    echo "error: Limon wheel download failed" >&2
    exit 1
  fi
  rm -f "$WHEELS_DIR"/*.whl
  mv "$wheel_tmp"/*.whl "$WHEELS_DIR/"
  rmdir "$wheel_tmp"
  printf '%s\n' "$wheel_stamp" > "$OFFLINE_DIR/.wheels-stamp"
fi

echo "$REPO_DIR"
