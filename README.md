# HorOS Linux

An AI-native, Arch Linux based Live ISO with a terminal installation wizard. The current edition is **HorOS KDE** (KDE Plasma desktop); other editions (GNOME, Server) will return later as separate ISOs. The [limon](https://github.com/horoslinux/limon) AI assistant is installed with every system; you pick the provider during setup.

## Minimum system requirements

HorOS is 64-bit only (no 32-bit/x86 support).

| | Minimum | Recommended |
| --- | --- | --- |
| CPU | x86_64 with SSE2, 1 GHz | 2 cores, 2 GHz or faster |
| RAM (live installer) | 2 GB | 4 GB |
| RAM (installed system) | 4 GB | 8 GB |
| Disk | 16 GB | 40 GB SSD |
| USB medium | 4 GB | 16 GB (offline ISO) |
| Network | Not required (offline installation only) | |
| Firmware | BIOS (legacy/MBR) or 64-bit UEFI | UEFI |

Notes:

- Installation is offline only: the ISO ships a local pacman repository (`/usr/share/horos/offline/repo`) plus limon's source tree and Python wheels. The installed system gets the normal Arch `pacman.conf` back.
- tty1 opens the `whiptail` TUI wizard (Arch package: `libnewt`; machine name → disk → encryption → swap → final warning). The old numbered CLI menu and its script are removed; `horos-installer-core` is a backend library used only by the TUI. The edition is baked into the ISO (`/usr/share/horos/edition`, packages and services under `/usr/share/horos/profiles/<edition>`); the installer does not ask for it.
- TUI colors come from `horos-tui-theme` (amber HorOS palette). Use `HOROS_THEME=classic` for whiptail defaults or `HOROS_NEWT_COLORS='...'` for a custom newt palette.
- Installed systems use `ufw` instead of nftables: incoming denied, outgoing allowed; SSH is closed by default. Manage it with `sudo ufw status` and `sudo ufw allow <port>/tcp`.
- The default global theme is **HorOS** (`org.horos.desktop`): dark colors with an amber accent, Papirus-Dark icons and `horos-wallpaper-02` on the desktop, lock screen and login screen. The Oxygen theme files that `plasma-meta` depends on are excluded with `NoExtract`, as is KDE's `Next` wallpaper.
- Installed systems keep the HorOS Plymouth theme (`quiet splash`, amber spinner). The Arch default `bgrt` splash and logo are not left behind. The login screen is Plasma Login Manager (`plasmalogin.service`).
- Installed systems use a custom single-line zsh prompt in HorOS amber with git branch/dirty status and a red prompt on command failure; no extra prompt framework is required. `fastfetch` is installed with the transparent HorOS wordmark as its logo (iTerm image protocol, supported by Konsole) and amber info labels; it never runs automatically — start it with `fastfetch`. Plain terminals without image support may not render the logo.
- At the disk step choose one of three modes: erase the whole disk, keep existing partitions and install into free space, or format a selected partition only (other partitions are preserved). The live medium is hidden from the disk list. Back up your data first.
- Optional full-root encryption (LUKS2, managed by archinstall): available in the "whole disk" and "free space" modes, not when formatting an existing partition. `/boot` (the FAT partition) stays unencrypted; the passphrase is asked on every boot, before login, and cannot be recovered if lost. The passphrase must be ASCII (the boot-time keyboard layout may differ). It is kept only in memory and handed to archinstall through a temporary `0600` credentials file that is deleted right after installation. archinstall creates the LUKS key with a 10 s iteration time, which makes every boot unlock take about 10 s; after the install the installer re-keys the same passphrase with `cryptsetup luksChangeKey --iter-time 2000` (cryptsetup's default, about 2 s). After installing, the installer verifies that the root is really LUKS, that `grub.cfg` carries the unlock parameter and that the initramfs contains `cryptsetup`; otherwise it reports the install as failed instead of leaving an unbootable system.
- The `[multilib]` repository is enabled by default on the installed system (no question asked), so Steam, Wine and other `lib32-*` packages can be installed. Nothing from it is installed automatically; run `sudo pacman -Syu` once to download its database.
- The user account, language, keyboard layout and time zone are not asked in the installer: the installer uses the defaults (`en_US`, `us`, UTC) (the keyboard layout is still loaded in the live system, because the disk-encryption passphrase is typed with it and asked with the same layout at boot) and can be changed in the wizard. It is created on first boot by KDE's **Plasma Setup** wizard (account, language, keyboard, time zone), which works together with Plasma Login Manager. Arch has no official `plasma-setup` package (only `plasma-setup-git` in the AUR), so `make-plasma-setup.sh` builds it from the KDE release tag that matches the installed Plasma series (`build.sh` runs it and fails if no package results; a prebuilt `plasma-setup-*.pkg.tar.*` can also be placed there by hand) and puts the package in `airootfs/usr/share/horos/firstboot/`. After the wizard finishes, `horos-first-user.path` adds the new user to `wheel` (sudo) and installs limon in their home. Root stays locked. The installer never asks for an account: it refuses to start if the package is missing from the ISO, and after installing it checks that `plasma-setup.service` is present and enabled and reports a failure otherwise. Plasma Setup is still marked as under active development upstream.
- Swap: when swap is enabled, a zram device (`zram-generator`, zstd, up to half of RAM, max 4 GiB, priority 100) is used first and the on-disk swapfile is only the fallback (`vm.swappiness=100`, `vm.page-cluster=0`).
- `os-prober` is disabled in `GRUB_DISABLE_OS_PROBER` unless the installer is in a dual-boot mode (free-space or existing-partition); with it on, every `grub-mkconfig` (including those triggered by `grub-btrfsd` for each snapper snapshot) scans all partitions. Snapper keeps fewer snapshots (hourly 5, daily 7, monthly 3, number 10).
- Root filesystem can be ext4 or btrfs. Btrfs creates `@`, `@home`, `@var` and `@snapshots` subvolumes with zstd compression. Enabling snapshots installs snapper, snap-pac and grub-btrfs, creates an initial snapshot, enables timed snapshots and adds bootable snapshots to the GRUB menu (`horos-snapshot list|create|restore`).
- Boot and installer startup are tuned for speed: both the initramfs and the live squashfs use zstd instead of xz.
- The live ISO runs from RAM (archiso), so an installation with only 2 GB is slow; 4 GB is safer for KDE Plasma.
- An installed desktop feels comfortable with 4 GB or more, especially with a browser open. UEFI firmware must be 64-bit (32-bit UEFI is not supported).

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

```bash
sudo ./make-offline-repo.sh --refresh  # refresh package versions/wheels
```

The generated repository lives in `offline/` and is git-ignored. `build.sh` copies it into `airootfs/usr/share/horos/offline/`, builds the ISO, then removes the temporary copy. The ISO is written to `out/`.

Builds start clean by default because `mkarchiso` caches steps in `work/` and can silently skip profile changes.
Boot uses the bundled HorOS Plymouth theme with `quiet splash`; systemd status messages are hidden (`Esc` shows details). The initial ramdisk includes `bochs`, `vmwgfx` and `vboxvideo` so the theme renders under QEMU, VMware and VirtualBox; the build verifies the theme assets inside `initramfs-linux.img`.

## Test

```bash
./test-qemu.sh            # BIOS
UEFI=1 ./test-qemu.sh     # UEFI (requires edk2-ovmf)

```
