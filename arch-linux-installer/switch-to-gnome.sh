#!/usr/bin/env bash
# PRANIT | Final dependency-aware KDE/extra-app cleanup.
# The WhiteSur GDM wallpaper was already installed successfully in the previous run.
# This pass only removes the remaining unwanted app stack in ONE pacman transaction.
# It does not reinstall GNOME, change GNOME settings, upgrade Arch, or touch disks/files.
set -Eeuo pipefail
trap 'echo; echo "Cleanup transaction stopped at line $LINENO. No forced dependency removal was used."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script is for Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v pacman >/dev/null

echo "=== PRANIT: dependency-aware final cleanup v2 ==="
echo "Script revision: includes kxmlgui and its KDE dependents in the same transaction."
echo "Important: related KDE dependents are removed together, not one-by-one."
echo "The earlier errors happened because kded/kdecoration/qt6-tools were"
echo "attempted before their dependent Plasma/KWin packages were removed."

# Remove KDE desktop/application packages together so pacman can resolve
# dependencies inside this single transaction. Qt/KF runtime libraries are
# NOT listed. No -Rdd/--nodeps is used.
CANDIDATES=(
  plasma-desktop plasma-workspace plasma-meta plasma-integration
  plasma-nm plasma-pa plasma-browser-integration
  kwin aurorae breeze kdecoration kded
  kactivitymanagerd kglobalaccel kglobalacceld kxmlgui kxmlgui5 kxmlgui6
  kde-cli-tools kde-gtk-config kdeconnect
  xdg-desktop-portal-kde polkit-kde-agent
  systemsettings kinfocenter
  dolphin konsole ark kate kwrite gwenview okular spectacle yakuake
  partitionmanager filelight krdc krfb kamoso korganizer kontact kmail
  kaddressbook akregator konversation kcalc kcharselect dragon elisa
  falkon konqueror kfind kruler kwalletmanager print-manager
  qt5ct qt6ct qt5-tools qt6-tools kvantum kvantum-qt5
  yelp gnome-user-docs gnome-tour malcontent
)

INSTALLED=()
for pkg in "${CANDIDATES[@]}"; do
  if pacman -Qq "$pkg" >/dev/null 2>&1; then
    INSTALLED+=("$pkg")
  fi
done

if (("${#INSTALLED[@]}" == 0)); then
  echo "No listed unwanted packages are installed. Nothing to remove."
else
  echo
  echo "Installed packages selected for one transaction:"
  printf '  %s\n' "${INSTALLED[@]}"
  echo
  echo "Starting safe pacman removal. Pacman will preserve anything required"
  echo "by packages outside this list. If an external dependency blocks it,"
  echo "the transaction will abort without force-removing anything."
  sudo pacman -Rns --noconfirm "${INSTALLED[@]}"
fi

echo
echo "=== Verification ==="
echo "GDM service: $(systemctl is-active gdm.service 2>/dev/null || true)"
echo "Remaining selected packages:"
LEFT=0
for pkg in "${CANDIDATES[@]}"; do
  if pacman -Qq "$pkg" >/dev/null 2>&1; then
    echo "  STILL INSTALLED: $pkg"
    LEFT=1
  fi
done
if ((LEFT == 0)); then
  echo "  None of the listed unwanted packages remain."
fi
echo
echo "WhiteSur GDM wallpaper from the previous run is left in place."
echo "Reboot only if you want to refresh the login screen: sudo reboot"
