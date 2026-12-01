#!/usr/bin/env bash
# PRANIT GNOME Mac-style finishing setup for the existing Arch installation.
# Safe, repeatable and non-destructive. Run as user pranit, never from Arch ISO.
set -Eeuo pipefail
trap 'echo; echo "Setup stopped at line $LINENO. No partitions were formatted."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as the normal user pranit."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "Installed Arch Linux is required."; exit 1; }
command -v sudo >/dev/null
ping -c 2 archlinux.org >/dev/null || { echo "Connect to the internet first."; exit 1; }

echo "[1/9] Installing only core desktop utilities and Brave build prerequisites..."
sudo pacman -Syu --needed --noconfirm \
  gnome-shell gnome-session gnome-control-center gnome-settings-daemon gdm \
  gnome-keyring xdg-desktop-portal-gnome gnome-tweaks gnome-shell-extensions gnome-extensions-app \
  gtk4 gtk3 sassc git curl wget unzip glib2 python gnome-console nautilus \
  smartmontools base-devel

SRC="$HOME/.local/src"
mkdir -p "$SRC"
cd "$SRC"

echo "[2/9] Getting WhiteSur theme, icons, cursors and wallpapers (reuse existing clones)..."
for repo in WhiteSur-gtk-theme WhiteSur-icon-theme WhiteSur-cursors WhiteSur-wallpapers; do
  if [[ ! -d "$repo/.git" ]]; then
    git clone --depth 1 "https://github.com/vinceliuice/$repo.git"
  fi
done

echo "[3/9] Applying WhiteSur dark blue theme, icons and cursors..."
( cd "$SRC/WhiteSur-gtk-theme" && ./install.sh -c dark -t blue --shell -i apple -l )
( cd "$SRC/WhiteSur-icon-theme" && ./install.sh )
( cd "$SRC/WhiteSur-cursors" && ./install.sh )

echo "[4/9] Installing GNOME extensions matched to this GNOME version..."
SHELL_MAJOR="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
install_extension() {
  local uuid="$1" info path zip dir
  info="$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$uuid&shell_version=$SHELL_MAJOR")"
  path="$(python -c 'import json,sys; print(json.load(sys.stdin).get("download_url") or "")' <<< "$info")"
  [[ -n "$path" ]] || { echo "No compatible release for $uuid on GNOME $SHELL_MAJOR"; return 1; }
  zip="$(mktemp --suffix=.zip)"
  curl -fsSL "https://extensions.gnome.org$path" -o "$zip"
  dir="$HOME/.local/share/gnome-shell/extensions/$uuid"
  mkdir -p "$dir"
  unzip -oq "$zip" -d "$dir"
  [[ ! -d "$dir/schemas" ]] || glib-compile-schemas "$dir/schemas"
  rm -f "$zip"
}
DOCK_UUID="dash-to-dock@micxgx.gmail.com"
USER_UUID="user-theme@gnome-shell-extensions.gcampax.github.com"
BLUR_UUID="blur-my-shell@aunetx"
install_extension "$DOCK_UUID"
install_extension "$USER_UUID"
install_extension "$BLUR_UUID"

echo "[5/9] Applying macOS-like theme, window buttons, dock and top-bar blur..."
# Keep native GNOME animations enabled; avoid heavy animation add-ons on Intel UHD 630.
gsettings set org.gnome.desktop.interface enable-animations true || true
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:' || true
gsettings set org.gnome.shell disable-user-extensions false || true
THEME_NAME="$(find "$HOME/.themes" "$HOME/.local/share/themes" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur-Dark*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$THEME_NAME" ]] || gsettings set org.gnome.desktop.interface gtk-theme "$THEME_NAME" || true
ICON_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$ICON_NAME" ]] || gsettings set org.gnome.desktop.interface icon-theme "$ICON_NAME" || true
CURSOR_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname '*WhiteSur*cursor*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$CURSOR_NAME" ]] || gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_NAME" || true

SHELL_THEME="$(find "$HOME/.themes" "$HOME/.local/share/themes" -mindepth 2 -maxdepth 3 -type d -path '*/gnome-shell' -printf '%h\n' 2>/dev/null | grep -i WhiteSur | head -n1 | xargs -r basename || true)"
if [[ -n "$SHELL_THEME" ]]; then
  gsettings set org.gnome.shell.extensions.user-theme name "$SHELL_THEME" || true
fi
gsettings set org.gnome.shell enabled-extensions "['$DOCK_UUID','$USER_UUID','$BLUR_UUID']" || true

dock_schema='org.gnome.shell.extensions.dash-to-dock'
dock_set() {
  local key="$1" value="$2"
  if gsettings --schemadir "$HOME/.local/share/gnome-shell/extensions/$DOCK_UUID/schemas" list-keys "$dock_schema" 2>/dev/null | grep -qx "$key"; then
    gsettings --schemadir "$HOME/.local/share/gnome-shell/extensions/$DOCK_UUID/schemas" set "$dock_schema" "$key" "$value" || true
  fi
}
dock_set dock-position "'BOTTOM'"
dock_set extend-height false
dock_set dock-fixed false
dock_set autohide true
dock_set intellihide true
dock_set dash-max-icon-size 48
dock_set show-trash false
dock_set show-mounts false
dock_set transparency-mode "'FIXED'"
dock_set background-opacity 0.22
dock_set custom-theme-shrink true
dock_set animation-time 0.22
dock_set animate-show-apps true
dock_set autohide-in-fullscreen true
dock_set show-apps-at-top false

# Set blur on the top panel only when the installed extension exposes the keys.
BLUR_SCHEMA='org.gnome.shell.extensions.blur-my-shell'
BLUR_DIR="$HOME/.local/share/gnome-shell/extensions/$BLUR_UUID/schemas"
if gsettings --schemadir "$BLUR_DIR" list-schemas 2>/dev/null | grep -qx "$BLUR_SCHEMA"; then
  gsettings --schemadir "$BLUR_DIR" set "$BLUR_SCHEMA" panel true 2>/dev/null || true
fi

echo "[6/9] Installing a macOS-inspired wallpaper and applying it..."
WALL="$(find "$SRC/WhiteSur-wallpapers" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | head -n1 || true)"
if [[ -n "$WALL" ]]; then
  mkdir -p "$HOME/Pictures/Wallpapers"
  cp -n "$WALL" "$HOME/Pictures/Wallpapers/PRANIT-WhiteSur-Wallpaper.${WALL##*.}" || true
  WALL_DEST="$HOME/Pictures/Wallpapers/PRANIT-WhiteSur-Wallpaper.${WALL##*.}"
  gsettings set org.gnome.desktop.background picture-uri "file://$WALL_DEST" || true
  gsettings set org.gnome.desktop.background picture-uri-dark "file://$WALL_DEST" || true
  gsettings set org.gnome.desktop.background picture-options 'zoom' || true
fi

echo "[7/9] Installing Brave Browser from the Arch User Repository..."
if ! command -v brave >/dev/null && ! pacman -Q brave-bin >/dev/null 2>&1; then
  if command -v paru >/dev/null; then
    paru -S --needed --noconfirm brave-bin
  elif command -v yay >/dev/null; then
    yay -S --needed --noconfirm brave-bin
  else
    mkdir -p "$SRC/brave-bin"
    if [[ ! -f "$SRC/brave-bin/PKGBUILD" ]]; then
      git clone https://aur.archlinux.org/brave-bin.git "$SRC/brave-bin"
    fi
    ( cd "$SRC/brave-bin" && makepkg -si --noconfirm )
  fi
else
  echo "Brave is already installed; skipping."
fi

echo "[8/9] Removing installed KDE/Plasma desktop components and common KDE user apps..."
# Remove the Plasma session and end-user apps only. Keep shared Qt/KDE Framework libraries.
KDE_REGEX='^(plasma-meta|plasma-desktop|plasma-workspace|plasma-nm|plasma-pa|plasma-browser-integration|plasma-systemmonitor|plasma-disks|plasma-firewall|plasma-vault|plasma-thunderbolt|plasma-welcome|sddm|sddm-kcm|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kdeconnect|kde-cli-tools|kscreen|partitionmanager|yakuake|kwalletmanager|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|kde-gtk-config|systemsettings|kinfocenter|print-manager|plasma-print-manager|qt5-tools|qt6-tools|qt5ct|kvantum-qt5|kvantum)
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_REGEX" || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Removing selected KDE desktop/apps:\n'
  printf '  %s\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages needed by other installed software."
else
  echo "No selected KDE desktop/apps are installed."
fi
echo "Shared Qt/KDE Framework libraries are intentionally preserved."
echo "Refreshing desktop application database..."
sudo pacman -S --needed --noconfirm desktop-file-utils
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
update-desktop-database /usr/share/applications 2>/dev/null || true

sudo systemctl disable sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target

echo "[9/9] Enabling safe SSD TRIM and checking startup/drive status..."
sudo systemctl enable --now fstrim.timer
echo "--- Boot time ---"
systemd-analyze || true
echo "--- Slow services ---"
systemd-analyze blame | head -12 || true
echo "--- Drives (verify Seagate HDD remains present) ---"
lsblk -o NAME,MODEL,SERIAL,SIZE,ROTA,TYPE,MOUNTPOINTS
echo "--- SMART scan ---"
sudo smartctl --scan-open || true
echo "--- Failed services ---"
systemctl --failed --no-pager || true

echo
echo "PRANIT GNOME Mac-style finishing setup completed."
echo "Brave, WhiteSur icons/theme/wallpaper, dock, top-bar blur and GDM configured where supported."
echo "Selected KDE apps removed; shared libraries and personal files preserved."
echo "No partitions formatted. Reboot with: sudo systemctl reboot"

mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_REGEX" || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Removing selected KDE desktop/apps:\\n'
  printf '  %s\\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages needed by other installed software."
else
  echo "No selected KDE desktop/apps are installed."
fi
echo "Shared Qt/KDE Framework libraries are intentionally preserved."
sudo systemctl disable sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target

echo "[9/9] Enabling safe SSD TRIM and checking startup/drive status..."
sudo systemctl enable --now fstrim.timer
echo "--- Boot time ---"
systemd-analyze || true
echo "--- Slow services ---"
systemd-analyze blame | head -12 || true
echo "--- Drives (verify Seagate HDD remains present) ---"
lsblk -o NAME,MODEL,SERIAL,SIZE,ROTA,TYPE,MOUNTPOINTS
echo "--- SMART scan ---"
sudo smartctl --scan-open || true
echo "--- Failed services ---"
systemctl --failed --no-pager || true

echo
echo "PRANIT GNOME Mac-style finishing setup completed."
echo "Brave, WhiteSur icons/theme/wallpaper, dock, top-bar blur and GDM configured where supported."
echo "Selected KDE apps removed; shared libraries and personal files preserved."
echo "No partitions formatted. Reboot with: sudo systemctl reboot"
