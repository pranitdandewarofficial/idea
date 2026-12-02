#!/usr/bin/env bash
# PRANIT | Existing Arch -> clean GNOME core + KDE removal.
# No backup created. No disk/partition/home deletion. Brave package/profile protected.
set -Eeuo pipefail
trap 'echo; echo "STOPPED at line $LINENO. No dependency bypass was used."; exit 1' ERR
[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "Arch Linux required."; exit 1; }
command -v sudo >/dev/null; command -v pacman >/dev/null
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Internet required."; exit 1; }

echo "PRANIT CLEAN GNOME REBUILD | NO BACKUP MODE"
BRAVE=()
for p in brave brave-bin brave-beta brave-nightly; do pacman -Qq "$p" >/dev/null 2>&1 && BRAVE+=("$p"); done
(("${#BRAVE[@]}" == 0)) || sudo pacman -D --asexplicit "${BRAVE[@]}"

echo "[1/4] Install/repair GNOME core and update Arch consistently..."
sudo pacman -Syu --needed --noconfirm \
  gdm gnome-shell gnome-session gnome-control-center gnome-settings-daemon \
  gnome-keyring gnome-terminal nautilus xdg-desktop-portal xdg-desktop-portal-gnome \
  gnome-tweaks gnome-shell-extensions gnome-disk-utility gnome-system-monitor \
  gnome-text-editor loupe evince file-roller gnome-calculator \
  networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups

echo "[2/4] Enable GDM and essential services..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true

echo "[3/4] Prepare one KDE removal transaction..."
CANDIDATES=(
 plasma-workspace plasma-integration plasma-activities plasma-activities-stats
 plasma-desktop plasma-nm plasma-pa plasma-browser-integration plasma-meta
 kwin aurorae breeze breeze-cursors breeze-icons kdecoration
 kactivitymanagerd kglobalaccel kglobalacceld kded kxmlgui
 kde-cli-tools kde-gtk-config kdeconnect kdesu xdg-desktop-portal-kde polkit-kde-agent
 karchive kauth kbookmarks kcmutils kcodecs kcolorscheme kcompletion kconfig
 kconfigwidgets kcoreaddons kcrash kdbusaddons kdeclarative kdnssd kguiaddons
 kholidays ki18n kiconthemes kidletime kio kio-extras kio-fuse kirigami
 kirigami-addons kitemmodels kitemviews kjobwidgets knewstuff knotifications
 kpackage kparts kpipewire kpty kquickcharts krunner kscreenlocker kservice
 kstatusnotifieritem ksvg ksystemstats ktexteditor ktextwidgets kuserfeedback
 kwallet kwayland kwidgetsaddons kwindowsystem libplasma libksysguard libkexiv2
 libqaccessibilityclient-qt6 milou knighttime ocean-sound-theme prison solid union
 layer-shell-qt qqc2-breeze-style qqc2-desktop-style kdsoap kdsoap-ws-discovery-client
 frameworkintegration ffmpegthumbs syndication qt6-tools
 qt5ct qt6ct qt5-tools kvantum kvantum-qt5
 systemsettings kinfocenter dolphin konsole ark kate kwrite gwenview okular
 spectacle yakuake partitionmanager filelight krdc krfb kamoso korganizer
 kontact kmail kaddressbook akregator konversation kcalc kcharselect dragon
 elisa falkon konqueror kfind kruler kwalletmanager print-manager
 yelp gnome-user-docs gnome-tour malcontent gnome-console
)
TARGETS=()
for p in "${CANDIDATES[@]}"; do
  case " ${BRAVE[*]} " in *" $p "*) continue ;; esac
  pacman -Qq "$p" >/dev/null 2>&1 && TARGETS+=("$p")
done

# Stop before removal if an installed package outside the removal set
# requires any package we plan to remove.
BLOCKERS=()
for p in "${TARGETS[@]}"; do
  req="$(pacman -Qi "$p" 2>/dev/null | sed -n 's/^Required By[[:space:]]*:[[:space:]]*//p' | head -n1)"
  [[ -z "$req" || "$req" == "None" ]] && continue
  for d in $req; do
    found=0
    for t in "${TARGETS[@]}"; do [[ "$d" == "$t" ]] && { found=1; break; }; done
    ((found)) || BLOCKERS+=("$p <- $d")
  done
done
if (("${#BLOCKERS[@]}" > 0)); then
  echo "STOP: external packages still depend on KDE targets:"
  printf '  %s\n' "${BLOCKERS[@]}"
  echo "No KDE package removal attempted. No -Rdd used."
  exit 2
fi
if (("${#TARGETS[@]}" > 0)); then
  printf 'Removing packages (%s):\n' "${#TARGETS[@]}"
  printf '  %s\n' "${TARGETS[@]}"
  sudo pacman -Rns --noconfirm "${TARGETS[@]}"
fi

echo "[4/4] Remove only newly orphaned dependency packages..."
(("${#BRAVE[@]}" == 0)) || sudo pacman -D --asexplicit "${BRAVE[@]}"
mapfile -t ORPHANS < <(pacman -Qdtq 2>/dev/null || true)
SAFE=()
for p in "${ORPHANS[@]}"; do
  case " ${BRAVE[*]} " in *" $p "*) continue ;; esac
  SAFE+=("$p")
done
(("${#SAFE[@]}" == 0)) || sudo pacman -Rns --noconfirm "${SAFE[@]}"

sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
echo "GDM: $(systemctl is-active gdm.service 2>/dev/null || true)"
echo "Brave protected: ${BRAVE[*]:-package name not detected}"
echo "Remaining target packages:"
for p in "${CANDIDATES[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 && echo "  $p" || true; done
echo "Finished. Reboot with: sudo reboot"
