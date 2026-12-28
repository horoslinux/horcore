#!/usr/bin/env bash
# HorOS Linux — ISO build scripti
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

clean=1
for arg in "$@"; do
  case "$arg" in
    --clean) clean=1 ;;
    --keep)  clean=0 ;;
    -h|--help)
      echo "usage: sudo ./build.sh [--keep|--clean]"
      echo "  --clean         rm -rf work/ (default)"
      echo "  --keep          keep work/"
      exit 0
      ;;
    *)
      echo "error: unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  echo "error: must be root: sudo $0" >&2
  exit 1
fi

if ! command -v mkarchiso >/dev/null; then
  echo "error: mkarchiso: command not found (pacman -S archiso)" >&2
  exit 1
fi

# Zip/Windows/git bazı sembolik linkleri 0 baytlık dosyaya çevirebilir.
# Servis linklerini her build'de yeniden, doğru şekilde oluştur.
WANTS="$ROOT/airootfs/etc/systemd/system/multi-user.target.wants"
mkdir -p "$WANTS"
link() { rm -f "$WANTS/$1"; ln -s "$2" "$WANTS/$1"; }
rm -f "$WANTS/NetworkManager.service" "$WANTS/reflector.service"
link pacman-init.service    /etc/systemd/system/pacman-init.service

# Kurulum arayüzü dosyaları (getty drop-in'i bunları doğrudan çalıştırır).
BIN_DIR="$ROOT/airootfs/usr/local/bin"
for script in horos horos-installer-tui horos-installer-core horos-tui-theme; do
  if [[ ! -f "$BIN_DIR/$script" ]]; then
    echo "error: missing $BIN_DIR/$script" >&2
    exit 1
  fi
done
chmod +x "$BIN_DIR/horos" "$BIN_DIR/horos-installer-tui"

EDITION_FILE="$ROOT/airootfs/usr/share/horos/edition"
EDITION="$(head -n1 "$EDITION_FILE" 2>/dev/null || true)"
if [[ -z "$EDITION" || ! -f "$ROOT/airootfs/usr/share/horos/profiles/$EDITION/packages" ]]; then
  echo "error: bad edition in $EDITION_FILE: '${EDITION:-}'" >&2
  exit 1
fi

FIRSTBOOT_DST="$ROOT/airootfs/usr/share/horos/firstboot"
if ! bash "$ROOT/scripts/make-plasma-setup.sh"; then
  echo "warning: scripts/make-plasma-setup.sh failed" >&2
fi
if ! compgen -G "$FIRSTBOOT_DST/plasma-setup-[0-9]*.pkg.tar.*" >/dev/null; then
  echo "error: no plasma-setup-*.pkg.tar.* in $FIRSTBOOT_DST" >&2
  exit 1
fi
echo "plasma-setup: $(basename "$(ls "$FIRSTBOOT_DST"/plasma-setup-[0-9]*.pkg.tar.* | head -n1)")"

# Çevrimdışı kurulum: ISO'ya tam paket deposu + limon kaynağı/tekerlekleri.
# İlk derlemede depo yoksa birkaç GB indirilir.
OFFLINE_SRC="$ROOT/offline"
OFFLINE_DST="$ROOT/airootfs/usr/share/horos/offline"
rm -rf "$OFFLINE_DST"
echo "+ bash $ROOT/scripts/make-offline-repo.sh"
bash "$ROOT/scripts/make-offline-repo.sh"
for required in \
  "$OFFLINE_SRC/repo/horos-offline.db" \
  "$OFFLINE_SRC/limon/pyproject.toml"; do
  if [[ ! -e "$required" ]]; then
    echo "error: missing $required (sudo ./scripts/make-offline-repo.sh)" >&2
    exit 1
  fi
done
shopt -s nullglob
offline_wheels=("$OFFLINE_SRC/wheels"/*.whl)
if (( ${#offline_wheels[@]} == 0 )); then
  echo "error: no wheels in $OFFLINE_SRC/wheels (sudo ./scripts/make-offline-repo.sh --refresh)" >&2
  exit 1
fi
echo "+ cp -a $OFFLINE_SRC/{repo,limon,wheels} $OFFLINE_DST/"
mkdir -p "$OFFLINE_DST"
cp -a "$OFFLINE_SRC/repo" "$OFFLINE_SRC/limon" "$OFFLINE_SRC/wheels" "$OFFLINE_DST/"
# ISO oluşturulduktan sonra (veya hata/iptalde) kaynak ağacını şişirmemek için sil.
trap 'rm -rf "$OFFLINE_DST"' EXIT

# BIOS menü arka planı (syslinux/archiso_head.cfg).
if [[ ! -f "$ROOT/syslinux/splash.png" ]]; then
  echo "error: missing $ROOT/syslinux/splash.png" >&2
  exit 1
fi

# Marka varlıkları (kurulan sisteme de kopyalanır).
BRAND_ICON="$ROOT/airootfs/usr/share/horos/branding/horos-icon.png"
WALLPAPER_DIR="$ROOT/airootfs/usr/share/backgrounds/horos"
if [[ ! -f "$BRAND_ICON" ]]; then
  echo "error: missing $BRAND_ICON" >&2
  exit 1
fi
# Kurulan sistemde geçmişten öneri (zsh-autosuggestions) için kabuk dosyası.
ZSHRC_SRC="$ROOT/airootfs/usr/share/horos/dotfiles/zshrc"
if [[ ! -f "$ZSHRC_SRC" ]]; then
  echo "error: missing $ZSHRC_SRC" >&2
  exit 1
fi
# Installer bu dosyayı kurulan sistemin kullanıcılarına kopyalar.
FASTFETCH_SRC="$ROOT/airootfs/usr/share/horos/dotfiles/fastfetch.jsonc"
if [[ ! -f "$FASTFETCH_SRC" ]]; then
  echo "error: missing $FASTFETCH_SRC" >&2
  exit 1
fi
shopt -s nullglob
wallpapers=("$WALLPAPER_DIR"/horos-wallpaper-*.jpg)
if [[ ! -s "$WALLPAPER_DIR/horos-wallpaper-02.jpg" ]]; then
  echo "error: default HorOS wallpaper 02 is missing" >&2
  exit 1
fi
if (( ${#wallpapers[@]} == 0 )); then
  echo "error: no wallpapers in $WALLPAPER_DIR" >&2
  exit 1
fi
for wallpaper in "${wallpapers[@]}"; do
  if [[ ! -s "$wallpaper" ]]; then
    echo "error: empty file: $wallpaper" >&2
    exit 1
  fi
done

# Açılış teması (plymouth hook'u initramfs'e kopyalar).
PLYMOUTH_CONF="$ROOT/airootfs/etc/plymouth/plymouthd.conf"
PLYMOUTH_THEME="$ROOT/airootfs/usr/share/plymouth/themes/horos"
# two-step eklentisi lock.png olmadan temayı yükleyemez ve text fallback'e
# ("...") düşer. box.png opsiyoneldir ama şifre girişi için tema ile gelir.
if [[ ! -f "$PLYMOUTH_CONF" || ! -f "$PLYMOUTH_THEME/horos.plymouth" \
   || ! -f "$PLYMOUTH_THEME/watermark.png" || ! -f "$PLYMOUTH_THEME/lock.png" \
   || ! -f "$PLYMOUTH_THEME/box.png" ]]; then
  echo "error: missing plymouth config or theme files" >&2
  exit 1
fi
throbbers=("$PLYMOUTH_THEME"/throbber-*.png)
if (( ${#throbbers[@]} != 36 )); then
  echo "error: expected 36 throbber frames, found ${#throbbers[@]} in $PLYMOUTH_THEME" >&2
  exit 1
fi
# Splash, TUI çizilene kadar açık kalır; bu override'lar olmadan Plymouth
# getty ile yarışır ve spinner ile kurulum ekranı arasında siyah boşluk oluşur.
for plymouth_dropin in \
  "$ROOT/airootfs/etc/systemd/system/plymouth-quit.service.d/10-horos.conf" \
  "$ROOT/airootfs/etc/systemd/system/plymouth-quit-wait.service.d/10-horos.conf"; do
  if [[ ! -f "$plymouth_dropin" ]]; then
    echo "error: missing $plymouth_dropin" >&2
    exit 1
  fi
done

# Simgeyi canlı sistemde de görünür yap (hicolor / pixmaps).
ICON_DIR="$ROOT/airootfs/usr/share/icons/hicolor/512x512/apps"
mkdir -p "$ICON_DIR" "$ROOT/airootfs/usr/share/pixmaps"
ln -sfn /usr/share/horos/branding/horos-icon.png "$ICON_DIR/horos.png"
ln -sfn /usr/share/horos/branding/horos-icon.png "$ROOT/airootfs/usr/share/pixmaps/horos.png"

# mkarchiso work/ içindeki adımları önbelleğe alır ve profil değişikliklerini
# sessizce atlayabilir. Varsayılan olarak temiz başla; --keep ile koru.
if (( clean )); then
  echo "+ rm -rf $ROOT/work"
  rm -rf "$ROOT/work"
fi

mkdir -p "$ROOT/out" "$ROOT/work"
echo "+ mkarchiso -v -w $ROOT/work -o $ROOT/out $ROOT"
mkarchiso -v -w "$ROOT/work" -o "$ROOT/out" "$ROOT"

shopt -s nullglob
isos=("$ROOT"/out/*.iso)
if (( ${#isos[@]} == 0 )); then
  echo "error: no ISO in $ROOT/out" >&2
  exit 1
fi
iso="$(find "${isos[@]}" -printf '%T@ %p\n' | sort -rn | head -n1 | cut -d' ' -f2-)"

# Tema dosyaları initramfs'e girmezse canlı ISO text fallback'e düşer.
initramfs="$(find "$ROOT/work" -name initramfs-linux.img -print -quit 2>/dev/null || true)"
if [[ -n "$initramfs" ]] && command -v lsinitcpio >/dev/null; then
  initramfs_files="$(lsinitcpio "$initramfs")"
  for required in \
    'etc/plymouth/plymouthd.conf' \
    'usr/lib/plymouth/two-step.so' \
    'usr/share/plymouth/themes/horos/horos.plymouth' \
    'usr/share/plymouth/themes/horos/watermark.png' \
    'usr/share/plymouth/themes/horos/lock.png' \
    'usr/share/plymouth/themes/horos/throbber-0001.png' \
    'usr/share/plymouth/themes/horos/throbber-0036.png'; do
    if ! grep -qF "$required" <<<"$initramfs_files"; then
      echo "error: $required not in $initramfs" >&2
      exit 1
    fi
  done
fi

echo "$iso"
