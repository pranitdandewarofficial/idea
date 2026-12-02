#!/usr/bin/env bash
# PRANIT: minimal official Arch GNOME migration. Run as user pranit.
# No disk operations. Keeps personal files and shared runtime dependencies safe.
set -Eeuo pipefail
trap 'echo; echo "Stopped at line $LINENO. No partitions or personal files were changed."; exit 1' ERR
[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "Installed Arch Linux is required."; exit 1; }
command -v sudo >/dev/null
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Connect to the internet first."; exit 1; }

echo "[1/6] Installing minimal GNOME from official Arch repositories..."
sudo pacman -Syu --needed --noconfirm
# Do not install the full GNOME group: that pulls in many optional duplicate apps.
sudo pacman -S --needed --noconfirm \
  gnome-shell gnome-session gdm gnome-control-center gnome-settings-daemon \
  gnome-keyring gnome-terminal nautilus xdg-desktop-portal-gnome \
  gnome-tweaks gnome-shell-extensions gnome-disk-utility gnome-system-monitor \
  gnome-backgrounds gnome-themes-extra \
  gnome-text-editor loupe evince file-roller gnome-calculator \
  networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups smartmontools desktop-file-utils

echo "[2/6] Enabling GNOME login and essential services..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true
sudo systemctl enable --now fstrim.timer

echo "[3/6] Removing KDE Plasma session and installed KDE applications..."
# Remove Plasma/KWin/SDDM and common KDE apps. Shared Qt/KF libraries are not targeted.
KDE_APP_REGEX='^(plasma.*|kwin.*|sddm.*|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kdeconnect|kde-cli-tools|kscreen|partitionmanager|yakuake|kwalletmanager.*|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|kde-gtk-config|systemsettings|kinfocenter|print-manager|kdegraphics-.*|kdenetwork-.*|kdenlive|krita|kmymoney|calligra.*|kdevelop|okteta|qt5-tools|qt6-tools|qt5ct|kvantum.*|qt6ct|qt5-.*tools|qt6-.*tools)
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_APP_REGEX" | grep -vE '^(qt5-base|qt6-base)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Selected KDE packages:\\n'
  printf '  %s\\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages required by other apps."
else
  echo "No matching KDE desktop/app packages found."
fi

echo "[3b/6] Removing optional welcome tours, parental-control UI and hardware topology GUI tools..."
OPTIONAL_REGEX='^(gnome-tour|gnome-characters|malcontent|malcontent-ui|parental-controls|hwloc|lstopo|qt5-tools|qt6-tools)
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[5/6] Keeping Brave and the current GDM login setup untouched..."
# Brave is already installed. Do not install a second browser or overwrite the login theme.
echo "Brave and existing GDM customizations are left untouched."
sudo systemctl enable gdm.service

echo "[6/6] SSD and boot diagnostics (read-only)..."
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then sudo smartctl -a "$SSD_DEV" || true; else echo "Known WD Green SSD serial not detected; skipping SMART."; fi
systemd-analyze || true
systemd-analyze critical-chain || true
systemctl --failed --no-pager || true
sudo journalctl -b -p err --no-pager -n 35 || true
echo "Minimal GNOME migration completed. KDE apps removed where dependency-safe."
echo "GNOME Terminal retained; GNOME Console removed. Brave and current GDM appearance preserved."
echo "No disks or personal files were modified. Reboot with: sudo reboot"

mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_APP_REGEX" | grep -vE '^(qt5-base|qt6-base)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Selected KDE packages:\\n'
  printf '  %s\\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages required by other apps."
else
  echo "No matching KDE desktop/app packages found."
fi

echo "[4/6] Removing duplicate GNOME Console and stale KDE launchers..."
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[5/6] Keeping Brave and the current GDM login setup untouched..."
# Brave is already installed. Do not install a second browser or overwrite the login theme.
echo "Brave and existing GDM customizations are left untouched."
sudo systemctl enable gdm.service

echo "[6/6] SSD and boot diagnostics (read-only)..."
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then sudo smartctl -a "$SSD_DEV" || true; else echo "Known WD Green SSD serial not detected; skipping SMART."; fi
systemd-analyze || true
systemd-analyze critical-chain || true
systemctl --failed --no-pager || true
sudo journalctl -b -p err --no-pager -n 35 || true
echo "Minimal GNOME migration completed. KDE apps removed where dependency-safe."
echo "GNOME Terminal retained; GNOME Console removed. Brave and current GDM appearance preserved."
echo "No disks or personal files were modified. Reboot with: sudo reboot"

mapfile -t OPTIONAL_PKGS < <(pacman -Qq | grep -E "$OPTIONAL_REGEX" || true)
if (("${#OPTIONAL_PKGS[@]}" > 0)); then
  printf 'Optional packages selected for removal:\\n'
  printf '  %s\\n' "${OPTIONAL_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${OPTIONAL_PKGS[@]}" || echo "Some optional packages are dependencies and were retained."
fi

echo "[4/6] Removing duplicate GNOME Console and stale KDE launchers..."
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[5/6] Keeping Brave and the current GDM login setup untouched..."
# Brave is already installed. Do not install a second browser or overwrite the login theme.
echo "Brave and existing GDM customizations are left untouched."
sudo systemctl enable gdm.service

echo "[6/6] SSD and boot diagnostics (read-only)..."
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then sudo smartctl -a "$SSD_DEV" || true; else echo "Known WD Green SSD serial not detected; skipping SMART."; fi
systemd-analyze || true
systemd-analyze critical-chain || true
systemctl --failed --no-pager || true
sudo journalctl -b -p err --no-pager -n 35 || true
echo "Minimal GNOME migration completed. KDE apps removed where dependency-safe."
echo "GNOME Terminal retained; GNOME Console removed. Brave and current GDM appearance preserved."
echo "No disks or personal files were modified. Reboot with: sudo reboot"

mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_APP_REGEX" | grep -vE '^(qt5-base|qt6-base)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Selected KDE packages:\\n'
  printf '  %s\\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages required by other apps."
else
  echo "No matching KDE desktop/app packages found."
fi

echo "[4/6] Removing duplicate GNOME Console and stale KDE launchers..."
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[5/6] Keeping Brave and the current GDM login setup untouched..."
# Brave is already installed. Do not install a second browser or overwrite the login theme.
echo "Brave and existing GDM customizations are left untouched."
sudo systemctl enable gdm.service

echo "[6/6] SSD and boot diagnostics (read-only)..."
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then sudo smartctl -a "$SSD_DEV" || true; else echo "Known WD Green SSD serial not detected; skipping SMART."; fi
systemd-analyze || true
systemd-analyze critical-chain || true
systemctl --failed --no-pager || true
sudo journalctl -b -p err --no-pager -n 35 || true
echo "Minimal GNOME migration completed. KDE apps removed where dependency-safe."
echo "GNOME Terminal retained; GNOME Console removed. Brave and current GDM appearance preserved."
echo "No disks or personal files were modified. Reboot with: sudo reboot"
