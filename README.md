# HorOS Linux

An AI-native, Arch Linux based Live ISO with a terminal installation wizard. The current edition is **HorOS KDE** (KDE Plasma desktop); Server editions will return later as separate ISOs. The [limon](https://github.com/horoslinux/limon) AI assistant is installed with every system.

## Minimum system requirements

HorOS is 64-bit only (no 32-bit/x86 support).

|                        | Minimum                          | Recommended              |
| ---------------------- | -------------------------------- | ------------------------ |
| CPU                    | x86_64 with SSE2, 1 GHz          | 2 cores, 2 GHz or faster |
| RAM (live installer)   | 2 GB                             | 4 GB                     |
| RAM (installed system) | 4 GB                             | 8 GB                     |
| Disk                   | 16 GB                            | 40 GB SSD                |
| USB medium             | 4 GB                             | 16 GB (offline ISO)      |
| Network                | Not required                     |                          |
| Firmware               | BIOS (legacy/MBR) or 64-bit UEFI | UEFI                     |

Notes:

- Installation is offline: the ISO includes a local pacman repository and limon's source and wheels. The installed system receives the normal Arch `pacman.conf`.
- tty1 opens the `whiptail` TUI wizard (`libnewt`). The edition is baked into `/usr/share/horos/edition`, with packages and services under `/usr/share/horos/profiles/<edition>`; the installer does not ask for it. TUI colors use the amber `horos-tui-theme` palette, configurable with `HOROS_THEME` or `HOROS_NEWT_COLORS`.
- Installed systems use `ufw` (incoming denied, outgoing allowed), with SSH closed by default. Manage it with `sudo ufw status` and `sudo ufw allow <port>/tcp`.
- The default HorOS theme uses dark colors, an amber accent, Papirus-Dark icons and `horos-wallpaper-02`. It also installs the HorOS Plymouth theme and Plasma Login Manager. A custom amber zsh prompt and `fastfetch` with the HorOS wordmark are included; `fastfetch` is not run automatically.
- The disk step supports whole-disk erase, free-space install and selected-partition format. The live medium is hidden; back up data first.
- Optional full-root LUKS2 encryption is available for whole-disk and free-space installs, but not selected-partition formatting. `/boot` stays unencrypted. The ASCII passphrase is kept in memory, used through a temporary `0600` credentials file, and is required at every boot. The installer re-keys archinstall's 10-second LUKS key to a faster 2-second key and verifies LUKS, GRUB and initramfs configuration afterward.
- `[multilib]` is enabled by default, but no `lib32-*` packages are installed automatically. Run `sudo pacman -Syu` once to download its database.
- Account, locale, keyboard and timezone defaults (`en_US`, `us`, UTC) are set by the installer and can be changed in the wizard. KDE Plasma Setup creates the account on first boot, adds it to `wheel` and installs limon; root stays locked. The installer requires the Plasma Setup package and verifies its service after installation.
- Swap uses zram first (zstd, up to half of RAM, max 4 GiB, priority 100), with an on-disk swapfile as fallback. The relevant sysctl values are `vm.swappiness=100` and `vm.page-cluster=0`.
- `os-prober` is disabled except in dual-boot modes. Snapper retains hourly 5, daily 7 and monthly 3 snapshots (10 total). Btrfs uses `@`, `@home`, `@var` and `@snapshots` subvolumes with zstd compression; snapshots add snapper, snap-pac, grub-btrfs and bootable GRUB entries.
- Initramfs and live squashfs use zstd. The live ISO runs from RAM, so 4 GB is safer for KDE installation; 4 GB or more is comfortable for an installed desktop. UEFI firmware must be 64-bit.

## Build requirements

- Build on x86_64 Arch Linux with a working internet connection
- `archiso`, `git`, `base-devel`, `python-pip`
- `qemu-desktop` to test the ISO

```bash
sudo pacman -Syu
sudo pacman -S archiso git base-devel python-pip qemu-desktop
```

## Create ISO

```bash
cd horcore
sudo ./build.sh        # clean build (default), includes the offline repository
sudo ./build.sh --keep # reuse work/ for a quick rebuild

```

The build creates (or reuses) the bundled offline repository before invoking `mkarchiso`. The first build downloads every target package and limon's Python wheels, so it needs a few GB and takes a while; later builds reuse `offline/` when the package list has not changed.

Each build resolves the latest stable [Limon GitHub release](https://github.com/horoslinux/limon/releases) and stages its tagged source. The staged release is reused when the tag is unchanged. This check requires internet access. To build from a local checkout instead, set `LIMON_SOURCE_DIR` to its absolute path when running the build. The installer still installs Limon from the bundled files without internet access.

```bash
sudo ./scripts/make-offline-repo.sh --refresh  # refresh package versions/wheels
```

The generated repository lives in `offline/` and is git-ignored. `build.sh` copies it into `airootfs/usr/share/horos/offline/`, builds the ISO, then removes the temporary copy. The ISO is written to `out/`.

Builds start clean by default because `mkarchiso` caches steps in `work/` and can silently skip profile changes.
Boot uses the bundled HorOS Plymouth theme with `quiet splash`; systemd status messages are hidden (`Esc` shows details). The initial ramdisk includes `bochs`, `vmwgfx` and `vboxvideo` so the theme renders under QEMU, VMware and VirtualBox; the build verifies the theme assets inside `initramfs-linux.img`.
