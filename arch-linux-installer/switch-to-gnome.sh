#!/usr/bin/env bash
# PRANIT: focused post-GNOME cleanup + restore the WhiteSur GDM wallpaper.
# Run as user "pranit" from the installed Arch GNOME desktop.
# Does NOT reinstall GNOME, change desktop settings, upgrade the system, or touch disks.
set -Eeuo pipefail
trap 'echo; echo "Stopped at line $LINENO. Review the error above."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script is for Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v git >/dev/null || { echo "git is required: sudo pacman -S git"; exit 1; }
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Internet connection required."; exit 1; }

WORK="$HOME/.cache/pranit-macos-setup"
mkdir -p "$WORK"
echo "=== PRANIT: focused KDE/extra-app cleanup + GDM wallpaper restore ==="
echo "No GNOME reinstall, no full system upgrade, no disk operations."

echo
echo "[1/3] Finding installed KDE apps, Qt configuration tools, Help/Tour and Parental Controls..."
# These are app/config packages, not shared Qt/KF runtime libraries.
APP_REGEX='^(plasma-[[:alnum:]_.+-]+|plasma[0-9]+support|kwin([[:alnum:]_.+-]*)|kde-[[:alnum:]_.+-]+|kde[a-z][[:alnum:]_.+-]*|kactivitymanagerd|kglobalaccel(d)?|kded|kdecoration|kdesu|libplasma|polkit-kde-agent|xdg-desktop-portal-kde|sddm|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kscreen|partitionmanager|yakuake|kwalletmanager([[:alnum:]_.+-]*)|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|systemsettings|kinfocenter|print-manager|kdenlive|krita|kmymoney|calligra([[:alnum:]_.+-]*)|kdevelop|okteta|qt5-tools|qt6-tools|qt5ct|qt6ct|kvantum([[:alnum:]_.+-]*)|yelp|gnome-user-docs|gnome-tour|malcontent|malcontent-control)$'
mapfile -t REMOVE_PKGS < <(pacman -Qq | grep -E "$APP_REGEX" || true)

if (("${#REMOVE_PKGS[@]}" == 0)); then
  echo "No matching removable apps found."
else
  printf 'Removal candidates:\n'
  printf '  %s\n' "${REMOVE_PKGS[@]}"
  echo
  echo "Removing each candidate with pacman dependency checks. Shared dependencies are retained."
  REMOVED=()
  BLOCKED=()
  for pkg in "${REMOVE_PKGS[@]}"; do
    if sudo pacman -Rns --noconfirm "$pkg"; then
      REMOVED+=("$pkg")
    else
      BLOCKED+=("$pkg")
      echo "Keeping $pkg because pacman reported a dependency/conflict or removal error."
    fi
  done
  echo
  printf 'Removed (%s):\n' "${#REMOVED[@]}"
  (("${#REMOVED[@]}" == 0)) || printf '  %s\n' "${REMOVED[@]}"
  printf 'Kept/blocked (%s):\n' "${#BLOCKED[@]}"
  (("${#BLOCKED[@]}" == 0)) || printf '  %s\n' "${BLOCKED[@]}"
fi

echo
echo "[2/3] Restoring the colourful macOS-style WhiteSur GDM login background..."
THEME_DIR="$WORK/WhiteSur-gtk-theme"
if [[ ! -d "$THEME_DIR/.git" ]]; then
  rm -rf "$THEME_DIR"
  git clone --depth=1 https://github.com/vinceliuice/WhiteSur-gtk-theme.git "$THEME_DIR"
fi
# Apply only the GDM login theme/background. Do not reinstall or alter the user's GNOME desktop theme.
sudo "$THEME_DIR/tweaks.sh" -g -b default -N -nb

echo
echo "[3/3] Checking remaining KDE desktop packages and GDM..."
echo "--- Remaining KDE/Plasma app packages (some may be dependency-protected) ---"
pacman -Qq | grep -Ei '^(plasma|kwin|kde-|kde[a-z]|kactivitymanagerd|kglobalaccel|kded|kdecoration|kdesu|libplasma|polkit-kde-agent|xdg-desktop-portal-kde|systemsettings|kinfocenter|qt5-tools|qt6-tools|qt5ct|qt6ct|kvantum)' || true
echo "--- GDM service ---"
systemctl is-active gdm.service || true
echo
echo "DONE. GNOME desktop settings were left untouched."
echo "The WhiteSur GDM theme has been reapplied with its default Big Sur-style wallpaper, without darkening or blur."
echo "Reboot to view the login screen: sudo reboot"
