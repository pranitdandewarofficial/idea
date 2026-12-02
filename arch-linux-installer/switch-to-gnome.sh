#!/usr/bin/env bash
# PRANIT | Arch GNOME cleanup + wallpaper + Chrome + Alacritty
# No backup, no home deletion, no disk operations. Brave is never queried or modified.
set -Eeuo pipefail
[[ "$(id -un)" == "pranit" ]] || { echo "Run this as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script requires Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v pacman >/dev/null
# Check credentials before doing work; refresh them during long downloads/builds.
sudo -v
( while true; do sudo -n -v 2>/dev/null || true; sleep 45; done ) &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; rc=$?; echo; echo "FAILED at line $LINENO (exit $rc). No forced dependency removal was used."; exit "$rc"' ERR
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT
WALL="$HOME/Downloads/wp8971577.jpg"
[[ -f "$WALL" ]] || { echo "Wallpaper not found: $WALL. Put wp8971577.jpg in Downloads and run again."; exit 1; }
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Internet connection required."; exit 1; }

echo "[1/6] Install GNOME essentials, Alacritty, build tools and update Arch..."
sudo pacman -Syu --needed --noconfirm \
  gdm gnome-shell gnome-session gnome-control-center gnome-settings-daemon \
  gnome-keyring gnome-terminal nautilus xdg-desktop-portal xdg-desktop-portal-gnome \
  gnome-tweaks gnome-shell-extensions gnome-disk-utility gnome-system-monitor \
  gnome-text-editor loupe evince file-roller gnome-calculator \
  networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups alacritty git base-devel zsh starship fastfetch btop

echo "[2/6] Enable GNOME login and essential services..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true
sudo systemctl enable --now fstrim.timer 2>/dev/null || true

echo "[3/6] Ensure Google Chrome is installed..."
if pacman -Qq google-chrome >/dev/null 2>&1; then
  echo "Google Chrome is already installed; skipping rebuild and download."
elif command -v paru >/dev/null 2>&1; then
  paru -S --needed --noconfirm google-chrome
elif command -v yay >/dev/null 2>&1; then
  yay -S --needed --noconfirm google-chrome
else
  BUILD_DIR="$(mktemp -d /tmp/pranit-google-chrome.XXXXXX)"
  git clone https://aur.archlinux.org/google-chrome.git "$BUILD_DIR/google-chrome"
  (cd "$BUILD_DIR/google-chrome" && makepkg -s --noconfirm)
  CHROME_PKG="$(find "$BUILD_DIR/google-chrome" -maxdepth 1 -type f -name 'google-chrome-*.pkg.tar.*' ! -name '*.sig' | head -n1)"
  [[ -n "$CHROME_PKG" ]] || { echo "Chrome package build did not produce a package."; exit 1; }
  sudo -v
  sudo pacman -U --noconfirm "$CHROME_PKG"
  rm -rf "$BUILD_DIR"
fi

echo "[4/6] Set your Downloads image as the GNOME desktop wallpaper..."
sudo install -Dm644 "$WALL" /usr/share/backgrounds/pranit-macos-wallpaper.jpg
gsettings set org.gnome.desktop.background picture-uri 'file:///usr/share/backgrounds/pranit-macos-wallpaper.jpg'
gsettings set org.gnome.desktop.background picture-uri-dark 'file:///usr/share/backgrounds/pranit-macos-wallpaper.jpg'
gsettings set org.gnome.desktop.background picture-options 'zoom'
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface clock-show-weekday true

echo "[5/6] Remove KDE/Plasma, unused Qt tools, Help/Tour/Parental Controls and selected extras..."
# All removals are one normal pacman transaction. Pacman will refuse if a retained
# application needs a package. No -Rdd, no dependency bypass, no broad orphan sweep.
REMOVE=(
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
 yelp gnome-user-docs gnome-tour malcontent gnome-console hardinfo hardinfo2
)
INSTALLED=()
for p in "${REMOVE[@]}"; do
  if pacman -Qq "$p" >/dev/null 2>&1; then INSTALLED+=("$p"); fi
done
if (("${#INSTALLED[@]}" > 0)); then
  printf 'Removing installed targets (%s):\n' "${#INSTALLED[@]}"
  printf '  %s\n' "${INSTALLED[@]}"
  sudo pacman -Rns --noconfirm "${INSTALLED[@]}"
else
  echo "No listed cleanup targets are installed."
fi

echo "[6/6] Final service check..."
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
echo
echo "Completed requested actions."
echo "Desktop wallpaper: /usr/share/backgrounds/pranit-macos-wallpaper.jpg"
echo "Terminal: Alacritty installed; GNOME Terminal retained as fallback."
echo "Developer tools: Zsh, Starship, Fastfetch and btop installed."
echo "SSD maintenance: fstrim.timer enabled."
echo "Google Chrome: $(pacman -Q google-chrome 2>/dev/null || echo NOT-INSTALLED)"
echo "Brave: untouched."
echo "WhiteSur theme files: untouched."
echo "Reboot: sudo reboot"
