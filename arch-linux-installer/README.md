# PRANIT Arch Linux Installer

A focused Arch Linux + KDE Plasma setup for the WD Green 240GB SATA SSD.

## Hardware safety

- Install target is matched by exact SSD serial: `233108A0076A`.
- Seagate HDD is separately identified by model `ST3500414CS` and NTFS UUID `78269E2A269DEA00`.
- The script refuses to continue if either disk identity check fails.
- The Seagate HDD is never partitioned, formatted, mounted, or written by this installer.
- The installer erases the entire WD Green SSD. Back up its contents first.

## One-command install from the official Arch ISO

Boot the USB in UEFI mode, connect to the internet, then run:

```bash
curl -fsSL https://raw.githubusercontent.com/pranitdandewarofficial/idea/main/arch-linux-installer/install.sh -o /root/pranit-arch-install.sh
bash /root/pranit-arch-install.sh
```

The script asks for an explicit erase confirmation, Linux username, hostname, and account passwords. After the first KDE login, a one-time autostart task installs Brave from Flathub and downloads/runs the WhiteSur theme, icon and cursor installers. Its log is saved as `~/pranit-first-login-setup.log`.

## Included

- Arch Linux, Linux kernel, Intel microcode
- Btrfs with Zstandard compression and @, @home, @log, @cache subvolumes
- systemd-boot (UEFI)
- KDE Plasma desktop, SDDM, Wayland support
- Intel UHD graphics stack (Mesa, Vulkan Intel, Intel media driver)
- NetworkManager, PipeWire, Bluetooth, CUPS
- Dolphin, Konsole, Ark, Kate, Gwenview, Okular, Spectacle
- VLC, MPV
- Brave Browser via official Flathub Flatpak

## After first boot

1. Log in to KDE Plasma.
2. Open System Settings → Appearance → Global Theme and configure your preferred dark appearance.
3. The first-login setup task automatically attempts the WhiteSur KDE theme, icons, cursor and Brave installation. Check `~/pranit-first-login-setup.log` if anything fails.
4. Add a floating panel at the bottom, add Icons-only Task Manager, and set icon-only launchers for a macOS-style dock.
   - https://github.com/vinceliuice/WhiteSur-kde
   - https://github.com/vinceliuice/WhiteSur-icon-theme
   - https://github.com/vinceliuice/WhiteSur-cursors

The installer intentionally avoids third-party AUR helpers and does not silently install development or cybersecurity tool collections.

## Notes

- This is a destructive OS installer. Read the script before running it.
- Do not rerun after a partial failure without checking the current partition/mount state.
- The installer requires internet access and a UEFI-booted official Arch ISO.
