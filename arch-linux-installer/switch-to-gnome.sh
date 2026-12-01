#!/usr/bin/env bash
# Switch the existing PRANIT Arch desktop from KDE Plasma to GNOME + WhiteSur.
# Run as the normal user "pranit" from the installed Arch desktop, NOT from the ISO.
set -Eeuo pipefail
trap 'echo; echo "GNOME SWITCH FAILED at line $LINENO. Review the error before retrying."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Log in as user pranit and run this from the installed desktop."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script is for the installed Arch Linux system only."; exit 1; }
command -v sudo >/dev/null || { echo "sudo is required."; exit 1; }
ping -c 2 archlinux.org >/dev/null || { echo "Internet is required. Connect Wi-Fi/Ethernet and retry."; exit 1; }

echo "Step 1/5: Installing GNOME, GDM, Tweaks and extension tools..."
sudo pacman -Syu --needed --noconfirm \
  gnome gnome-tweaks gnome-shell-extensions gnome-extensions-app \
  gnome-browser-connector extension-manager sassc gtk-engine-murrine \
  python unzip git curl

echo "Step 2/5: Installing WhiteSur GTK, icons and cursors for this user..."
mkdir -p "$HOME/.local/src"
cd "$HOME/.local/src"
for repo in WhiteSur-gtk-theme WhiteSur-icon-theme WhiteSur-cursors; do
  if [[ ! -d "$repo" ]]; then
    git clone --depth 1 "https://github.com/vinceliuice/$repo.git"
  else
    git -C "$repo" pull --ff-only || true
  fi
done

( cd WhiteSur-gtk-theme && ./install.sh -c dark -t blue --shell -i apple -p 30 -l )
( cd WhiteSur-icon-theme && ./install.sh )
( cd WhiteSur-cursors && ./install.sh )

echo "Step 3/5: Installing a GNOME-version-matched Dash to Dock extension..."
SHELL_MAJOR="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
EXT_UUID="dash-to-dock@micxgx.gmail.com"
INFO="$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$EXT_UUID&shell_version=$SHELL_MAJOR")"
DOWNLOAD_PATH="$(python -c 'import json,sys; print(json.load(sys.stdin)["download_url"])' <<< "$INFO")"
[[ -n "$DOWNLOAD_PATH" ]] || { echo "Could not find a compatible Dash to Dock release for GNOME $SHELL_MAJOR."; exit 1; }
TMP_ZIP="$(mktemp --suffix=.zip)"
curl -fL "https://extensions.gnome.org$DOWNLOAD_PATH" -o "$TMP_ZIP"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"
mkdir -p "$EXT_DIR"
unzip -oq "$TMP_ZIP" -d "$EXT_DIR"
[[ ! -d "$EXT_DIR/schemas" ]] || glib-compile-schemas "$EXT_DIR/schemas"
rm -f "$TMP_ZIP"

echo "Step 4/5: Applying macOS-like GNOME appearance..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:' || true
gsettings set org.gnome.shell disable-user-extensions false || true
gsettings set org.gnome.shell enabled-extensions "['user-theme@gnome-shell-extensions.gcampax.github.com','$EXT_UUID']" || true

THEME_NAME="$(find "$HOME/.themes" -mindepth 1 -maxdepth 1 -type d -name 'WhiteSur-Dark*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
if [[ -n "$THEME_NAME" ]]; then
  gsettings set org.gnome.desktop.interface gtk-theme "$THEME_NAME" || true
  gsettings set org.gnome.shell.extensions.user-theme name "$THEME_NAME" || true
fi
ICON_NAME=""
if [[ -d "$HOME/.local/share/icons/WhiteSur" ]]; then
  ICON_NAME="WhiteSur"
else
  ICON_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
fi
[[ -z "$ICON_NAME" ]] || gsettings set org.gnome.desktop.interface icon-theme "$ICON_NAME" || true

DOCK_SCHEMA='org.gnome.shell.extensions.dash-to-dock'
gsettings set "$DOCK_SCHEMA" dock-position 'BOTTOM' 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" extend-height false 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" dock-fixed false 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" autohide true 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" intellihide true 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" dash-max-icon-size 48 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" show-trash false 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" show-mounts false 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" transparency-mode 'FIXED' 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" background-opacity 0.25 2>/dev/null || true
gsettings set "$DOCK_SCHEMA" custom-theme-shrink true 2>/dev/null || true
gsettings set org.gnome.desktop.interface gtk-decoration-layout 'close,minimize,maximize:' || true

echo "Step 5/5: Switching the login manager to GDM and removing KDE Plasma..."
sudo systemctl disable sddm.service || true
sudo systemctl enable gdm.service

mapfile -t KDE_PKGS < <(pacman -Qq | grep -E '^(plasma-desktop|plasma-workspace|plasma-nm|plasma-pa|sddm|dolphin|konsole|ark|kate|gwenview|okular|spectacle|ffmpegthumbs|kio-extras)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}"
fi

echo
echo "GNOME + GDM installed. KDE Plasma packages removed where present."
echo "WhiteSur dark theme and macOS-style window buttons configured."
echo "Dash to Dock is configured as a floating bottom dock."
echo "Reboot now with: systemctl reboot"
echo "At GDM, choose the 'GNOME' session if more than one session is shown."
