#!/usr/bin/env bash
# PRANIT | Remove the installed KDE/Plasma stack from an already working GNOME system.
# Based on the user's actual pacman -Qi output. No GNOME reinstall, no full upgrade,
# no disk operations, no forced dependency bypass, and no Qt runtime blanket removal.
set -Eeuo pipefail
trap 'echo; echo "Stopped at line $LINENO. Pacman did not force-remove dependencies."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script is for Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v pacman >/dev/null

echo "=== PRANIT | KDE/Plasma stack removal (dependency pass 2) ==="
echo "This uses your actual installed package inventory."
echo "Qt6 runtime libraries (qt6-base/declarative/etc.) are deliberately not targets."
echo "Pacman dependency checks remain enabled."

# KDE/Plasma apps, shell components, and KDE Framework libraries reported
# in your inventory or as direct Plasma/KWin dependencies.
# Generic system packages (kbd, keyutils, kmod, krb5) are intentionally excluded.
CANDIDATES=(
  plasma-workspace plasma-integration plasma-activities plasma-activities-stats
  kwin aurorae breeze breeze-cursors breeze-icons kdecoration
  kactivitymanagerd kglobalaccel kglobalacceld kded kxmlgui
  kde-cli-tools kde-gtk-config kdeconnect kdesu
  xdg-desktop-portal-kde polkit-kde-agent
  karchive kauth kbookmarks kcmutils kcodecs kcolorscheme kcompletion
  kconfig kconfigwidgets kcoreaddons kcrash kdbusaddons kdeclarative
  kdnssd kguiaddons kholidays ki18n kiconthemes kidletime kio kio-extras
  kio-fuse kirigami kirigami-addons kitemmodels kitemviews kjobwidgets
  knewstuff knotifications kpackage kparts kpipewire kpty kquickcharts
  krunner kscreenlocker kservice kstatusnotifieritem ksvg ksystemstats
  ktexteditor ktextwidgets kuserfeedback kwallet kwayland kwidgetsaddons
  kwindowsystem
  libplasma libksysguard libkexiv2 libqaccessibilityclient-qt6
  milou knighttime ocean-sound-theme prison solid union layer-shell-qt
  qqc2-breeze-style qqc2-desktop-style
  kdsoap kdsoap-ws-discovery-client
  syndication frameworkintegration ffmpegthumbs
  qt6-tools qt5ct qt6ct qt5-tools kvantum kvantum-qt5
  dolphin konsole ark kate kwrite gwenview okular spectacle yakuake
  partitionmanager filelight krdc krfb kamoso korganizer kontact kmail
  kaddressbook akregator konversation kcalc kcharselect dragon elisa
  falkon konqueror kfind kruler kwalletmanager print-manager
  systemsettings kinfocenter
  yelp gnome-user-docs gnome-tour malcontent
)

INSTALLED=()
for pkg in "${CANDIDATES[@]}"; do
  if pacman -Qq "$pkg" >/dev/null 2>&1; then
    INSTALLED+=("$pkg")
  fi
done

if (("${#INSTALLED[@]}" == 0)); then
  echo "No target packages are installed."
  exit 0
fi

echo
echo "Installed removal targets (${#INSTALLED[@]}):"
printf '  %s\n' "${INSTALLED[@]}"
echo
echo "Preflight: checking direct reverse dependencies outside the removal set..."
BLOCKERS=()
for pkg in "${INSTALLED[@]}"; do
  required_by="$(pacman -Qi "$pkg" 2>/dev/null | sed -n 's/^Required By[[:space:]]*:[[:space:]]*//p' | head -n1)"
  [[ -z "$required_by" || "$required_by" == "None" ]] && continue
  for dep in $required_by; do
    found=0
    for target in "${INSTALLED[@]}"; do
      [[ "$dep" == "$target" ]] && { found=1; break; }
    done
    if ((found == 0)); then
      BLOCKERS+=("$pkg <- $dep")
    fi
  done
done

if (("${#BLOCKERS[@]}" > 0)); then
  echo
  echo "STOP: these installed packages are required by packages OUTSIDE this removal set:"
  printf '  %s\n' "${BLOCKERS[@]}"
  echo
  echo "Nothing has been removed. This is a dependency report, not a partial cleanup."
  echo "Send this blocker list so the remaining dependent apps can be identified safely."
  exit 2
fi

echo
echo "No direct external reverse dependencies found in pacman metadata."
echo "Starting ONE normal pacman transaction. No -Rdd or --nodeps."
sudo pacman -Rns "${INSTALLED[@]}"

echo
echo "=== Verification ==="
echo "GDM: $(systemctl is-active gdm.service 2>/dev/null || true)"
echo "Remaining targeted KDE packages:"
LEFT=0
for pkg in "${CANDIDATES[@]}"; do
  if pacman -Qq "$pkg" >/dev/null 2>&1; then
    echo "  $pkg"
    LEFT=1
  fi
done
((LEFT == 0)) && echo "  None."
echo
echo "Done. GNOME settings and WhiteSur login theme were not changed."
