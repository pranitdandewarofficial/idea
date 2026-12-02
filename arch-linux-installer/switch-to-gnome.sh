#!/usr/bin/env bash
# PRANIT | Post-GNOME cleanup + restore the colourful WhiteSur GDM login wallpaper.
# Run as the normal desktop user "pranit" on Arch Linux.
# This script intentionally does NOT reinstall/configure GNOME or upgrade Arch.
# It does NOT inspect, mount, format, or modify any disk or personal files.
set -Eeuo pipefail
trap 'echo; echo "ERROR at line $LINENO. Read the pacman/theme message above."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script is for Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v git >/dev/null || { echo "git is required. Install with: sudo pacman -S git"; exit 1; }
command -v pacman >/dev/null
ping -c 1 -W 5 github.com >/dev/null || { echo "Internet connection required."; exit 1; }

echo "=============================================================="
echo " PRANIT | Safe post-GNOME cleanup + WhiteSur GDM wallpaper"
echo "=============================================================="
echo "GNOME settings, dock, icons, cursors and Brave will be left alone."
echo "No full upgrade. No disk operations. No blanket Qt-library removal."

# Exact app/configuration packages only. Shared Qt and KDE Framework libraries
# are deliberately excluded; pacman will refuse any unsafe dependency removal.
REMOVE_CANDIDATES=(
  systemsettings kinfocenter plasma-desktop plasma-workspace plasma-meta
  plasma-nm plasma-pa plasma-browser-integration plasma-integration
  kde-cli-tools kde-gtk-config kdeconnect kactivitymanagerd kglobalaccel
  kglobalacceld kded kdecoration polkit-kde-agent xdg-desktop-portal-kde
  dolphin konsole ark kate kwrite gwenview okular spectacle yakuake
  partitionmanager filelight krdc krfb kamoso korganizer kontact kmail
  kaddressbook akregator konversation kcalc kcharselect dragon elisa
  falkon konqueror kfind kruler kwalletmanager print-manager
  qt5ct qt6ct qt5-tools qt6-tools kvantum kvantum-qt5
  yelp gnome-user-docs gnome-tour malcontent
)

echo
echo "[1/3] Removing only installed unwanted applications..."
REMOVED=()
KEPT=()
for pkg in "${REMOVE_CANDIDATES[@]}"; do
  if pacman -Qq "$pkg" >/dev/null 2>&1; then
    echo
    echo "-> Attempting safe removal: $pkg"
    if sudo pacman -Rns --noconfirm "$pkg"; then
      REMOVED+=("$pkg")
    else
      KEPT+=("$pkg")
      echo "   Kept: pacman blocked removal or reported an error."
    fi
  fi
done

echo
echo "[2/3] Restoring WhiteSur GDM login screen and Big Sur wallpaper..."
WORK="$HOME/.cache/pranit-macos-setup"
THEME_DIR="$WORK/WhiteSur-gtk-theme"
mkdir -p "$WORK"
if [[ ! -d "$THEME_DIR/.git" ]]; then
  rm -rf "$THEME_DIR"
  git clone --depth=1 https://github.com/vinceliuice/WhiteSur-gtk-theme.git "$THEME_DIR"
else
  git -C "$THEME_DIR" pull --ff-only
fi

# Upstream syntax: -g installs GDM theme; -b default selects Big-Sur-like
# wallpaper; -nd disables darkening; -nb disables blur.
sudo "$THEME_DIR/tweaks.sh" -g -b default -nd -nb

echo
echo "[3/3] Verification..."
echo "--- GDM ---"
systemctl is-active gdm.service || true
echo "--- Remaining named KDE / unwanted app packages ---"
for pkg in "${REMOVE_CANDIDATES[@]}"; do
  pacman -Qq "$pkg" >/dev/null 2>&1 && echo "STILL INSTALLED: $pkg" || true
done
echo "--- Removed during this run ---"
(("${#REMOVED[@]}" == 0)) || printf '  %s\n' "${REMOVED[@]}"
echo "--- Kept because pacman did not remove them ---"
(("${#KEPT[@]}" == 0)) || printf '  %s\n' "${KEPT[@]}"
echo
echo "Finished. Reboot to see the restored GDM login background:"
echo "sudo reboot"
