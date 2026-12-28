#!/usr/bin/env bash
# HorOS Linux — ISO'yu QEMU'da dene.   BIOS: ./tests/test-qemu.sh   UEFI: UEFI=1 ./tests/test-qemu.sh
# Kaynaklar: QEMU_RAM=6144 QEMU_CPUS=4 (MB / çekirdek)
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
shopt -s nullglob
isos=("$ROOT"/out/*.iso)
if ((${#isos[@]} == 0)); then
  echo "error: no ISO in $ROOT/out (sudo ./build.sh)" >&2
  exit 1
fi
iso="$(ls -1t "${isos[@]}" | head -n1)"

# Kaynaklar ortam değişkeniyle ayarlanabilir (varsayılan: 6 GB / 4 çekirdek).
# WSL'de en az 8 CPU / 8 GB varsa bunlar rahat çalışır.
ram="${QEMU_RAM:-6144}"
cpus="${QEMU_CPUS:-4}"
args=(-m "$ram" -smp "$cpus" -vga virtio -cdrom "$iso" -boot d)
args+=(-nic none)

if [[ -w /dev/kvm && -d /sys/module/kvm ]]; then
  args+=(-enable-kvm -cpu host)
else
  echo "warning: /dev/kvm not writable, using TCG" >&2
fi

if [[ "${UEFI:-0}" == "1" ]]; then
  ovmf=""
  for f in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2/x64/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd; do
    [[ -f "$f" ]] && { ovmf="$f"; break; }
  done
  [[ -n "$ovmf" ]] || { echo "error: OVMF_CODE.fd not found (pacman -S edk2-ovmf)" >&2; exit 1; }
  args+=(-drive "if=pflash,format=raw,readonly=on,file=$ovmf")
fi

echo "+ qemu-system-x86_64 ${args[*]}" >&2
exec qemu-system-x86_64 "${args[@]}"
