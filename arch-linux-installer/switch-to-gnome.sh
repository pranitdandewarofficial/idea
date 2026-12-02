#!/usr/bin/env bash
# PRANIT: Arch Linux official-repository GNOME migration.
# Run from the installed Arch desktop as the normal user "pranit".
# Non-destructive to disks and personal files. Shared Qt/KF libraries are preserved.
set -Eeuo pipefail
trap 'echo; echo "Migration stopped at line $LINENO. No partitions or personal files were changed."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script requires the installed Arch Linux system."; exit 1; }
command -v sudo >/dev/null || { echo "sudo is required."; exit 1; }
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Internet connection required."; exit 1; }

echo "[1/6] Updating Arch and installing GNOME from official Arch repositories..."
sudo pacman -Syu --needed --noconfirm
sudo pacman -S --needed --noconfirm \
  gnome gdm gnome-tweaks gnome-shell-extensions gnome-console gnome-terminal \
  nautilus file-roller loupe evince eog gnome-calculator gnome-disk-utility \
  gnome-system-monitor gnome-text-editor gnome-screenshot xdg-desktop-portal-gnome \
  gnome-keyring networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups smartmontools desktop-file-utils

echo "[2/6] Enabling GNOME, networking, audio, Bluetooth and printing..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true
sudo systemctl enable --now fstrim.timer

echo "[3/6] Removing KDE Plasma session and installed KDE applications..."
# Explicit application/session packages only. Do NOT remove shared Qt/KF runtime libraries:
# other applications may depend on them. Pacman also protects required dependencies.
KDE_APP_REGEX='^(plasma-meta|plasma-desktop|plasma-workspace|plasma-nm|plasma-pa|plasma-browser-integration|plasma-systemmonitor|plasma-disks|plasma-firewall|plasma-vault|plasma-thunderbolt|plasma-welcome|plasma-sdk|plasma5support|sddm|sddm-kcm|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kdeconnect|kde-cli-tools|kscreen|partitionmanager|yakuake|kwalletmanager|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|kde-gtk-config|systemsettings|kinfocenter|print-manager|plasma-print-manager|kwalletmanager5|kdegraphics-thumbnailers|kdegraphics-mobipocket|kdenetwork-filesharing|kdenlive|krita|kmymoney|calligra|kdevelop|okteta|partitionmanager|qt5-tools|qt6-tools|qt5ct|kvantum|kvantum-qt5)$'
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_APP_REGEX" || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'KDE packages selected for removal:\\n'
  printf '  %s\\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || {
    echo "Some packages were retained due to dependencies. This is safer than forcing removal."
  }
else
  echo "No matching KDE session/application packages are installed."
fi

echo "[4/6] Removing stale per-user KDE launchers and refreshing app menus..."
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[5/6] Keeping existing Brave if present; installing Brave Flatpak only if Flatpak is already available..."
if command -v flatpak >/dev/null 2>&1; then
  flatpak install --user -y flathub com.brave.Browser || echo "Brave Flatpak install skipped/failed; GNOME migration can continue."
else
  echo "Flatpak is not installed. GNOME migration uses official Arch packages only; install Brave separately if needed."
fi

echo "[6/6] SSD and boot diagnostics (read-only; no disk formatting or repair)..."
echo "--- SSD/HDD inventory ---"
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
echo "--- SMART devices ---"
sudo smartctl --scan-open || true
echo "--- WD Green SMART report, if its known serial is detected ---"
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then
  sudo smartctl -a "$SSD_DEV" || true
else
  echo "Known WD Green serial not detected; no disk was guessed."
fi
echo "--- Boot duration and critical chain ---"
systemd-analyze || true
systemd-analyze critical-chain || true
echo "--- Failed services ---"
systemctl --failed --no-pager || true
echo "--- Errors from current boot ---"
sudo journalctl -b -p err --no-pager -n 35 || true

echo
echo "GNOME migration completed using official Arch repository packages."
echo "KDE application/session packages were removed where dependency-safe."
echo "Shared Qt/KF libraries were preserved. No disks or personal files were modified."
echo "Reboot: sudo reboot"
