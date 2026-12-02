# PRANIT Arch post-GNOME cleanup

## Purpose
This is a focused cleanup pass for an already configured Arch + GNOME desktop.

It does not reinstall GNOME, reset GNOME preferences, change the dock/theme/icon/cursor setup, upgrade the whole system, or inspect/modify disks.

## What it removes when installed
- KDE Plasma settings and desktop applications (for example System Settings, Info Center, Dolphin, Konsole, Kate and Spectacle).
- Qt configuration/developer tools (qt5ct, qt6ct, qt5-tools, qt6-tools, Kvantum).
- GNOME Help/documentation and Tour packages (Yelp, gnome-user-docs, gnome-tour).
- GNOME Parental Controls package (malcontent).

## Safety
- Uses individual `pacman -Rns` calls. Pacman dependency checks decide whether a package can be removed.
- Does not use `-Rdd`, `--nodeps`, wildcard package removal, or direct deletion of system files.
- Does not remove Qt runtime libraries or KDE Framework libraries as a blanket operation. A package may remain if another installed package requires it.
- Does not remove Brave, user documents, browser data, or touch any disk partitions.

## Login background
Uses the upstream WhiteSur GTK theme's GDM installer:
`sudo tweaks.sh -g -b default -nd -nb`

This installs the GDM theme with its default Big Sur-like wallpaper, with darkening and blur disabled.

## Run
From a terminal as the normal user `pranit`:

```bash
curl -fsSL "https://raw.githubusercontent.com/pranitdandewarofficial/idea/main/arch-linux-installer/switch-to-gnome.sh" -o /tmp/pranit-cleanup.sh && bash -n /tmp/pranit-cleanup.sh && bash /tmp/pranit-cleanup.sh
```

Then reboot:

```bash
sudo reboot
```

Review the package list and output. A package that pacman refuses to remove is intentionally kept.
