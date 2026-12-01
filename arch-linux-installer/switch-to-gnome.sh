#!/usr/bin/env bash
# PRANIT GNOME macOS-style migration for the already-installed Arch system.
# Run as user pranit from the installed KDE desktop, not from Arch ISO.
set -Euo pipefail
set +e
trap 'echo; echo "SETUP STOPPED at line $LINENO. No disk partitions were changed."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Log in as pranit first."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script only runs on installed Arch Linux."; exit 1; }
command -v sudo >/dev/null || { echo "sudo is required."; exit 1; }
ping -c 2 archlinux.org >/dev/null || { echo "Connect to the internet, then retry."; exit 1; }

echo "1/6 Installing the GNOME desktop and only the required setup utilities..."
sudo pacman -Syu --needed --noconfirm -- \
  gnome-shell gnome-session gnome-control-center gnome-settings-daemon \
  gdm gnome-tweaks gnome-shell-extensions gnome-extensions-app \
  gtk4 gtk3 sassc git curl wget unzip glib2 python gnome-console nautilus

echo "2/6 Downloading the WhiteSur theme sources (only if not already present)..."
mkdir -p "$HOME/.local/src"
cd "$HOME/.local/src"
for repo in WhiteSur-gtk-theme WhiteSur-icon-theme WhiteSur-cursors; do
  if [[ ! -d "$repo/.git" ]]; then
    rm -rf "$repo"
    git clone --depth 1 "https://github.com/vinceliuice/$repo.git"
  fi
done

echo "3/6 Installing WhiteSur dark GTK theme, icons and cursors..."
( cd WhiteSur-gtk-theme && ./install.sh -c dark -t blue --shell -i apple -l )
( cd WhiteSur-icon-theme && ./install.sh )
( cd WhiteSur-cursors && ./install.sh )

echo "4/6 Installing Dash to Dock compatible with this GNOME version..."
SHELL_MAJOR="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
EXT_UUID="dash-to-dock@micxgx.gmail.com"
INFO="$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$EXT_UUID&shell_version=$SHELL_MAJOR")"
DOWNLOAD_PATH="$(python -c 'import json,sys; print(json.load(sys.stdin)["download_url"])' <<< "$INFO")"
[[ -n "$DOWNLOAD_PATH" ]] || { echo "No Dash to Dock release found for GNOME $SHELL_MAJOR."; exit 1; }
TMP_ZIP="$(mktemp --suffix=.zip)"
curl -fL "https://extensions.gnome.org$DOWNLOAD_PATH" -o "$TMP_ZIP"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"
mkdir -p "$EXT_DIR"
unzip -oq "$TMP_ZIP" -d "$EXT_DIR"
[[ ! -d "$EXT_DIR/schemas" ]] || glib-compile-schemas "$EXT_DIR/schemas"
rm -f "$TMP_ZIP"

echo "5/6 Applying WhiteSur, macOS-style controls and floating dock..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:' 2>/dev/null || true
gsettings set org.gnome.shell disable-user-extensions false 2>/dev/null || true

THEME_NAME="$(find "$HOME/.themes" "$HOME/.local/share/themes" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur-Dark*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$THEME_NAME" ]] || gsettings set org.gnome.desktop.interface gtk-theme "$THEME_NAME" 2>/dev/null || true
ICON_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$ICON_NAME" ]] || gsettings set org.gnome.desktop.interface icon-theme "$ICON_NAME" 2>/dev/null || true
CURSOR_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname '*WhiteSur*cursor*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$CURSOR_NAME" ]] || gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_NAME" 2>/dev/null || true

gsettings set org.gnome.shell enabled-extensions "['$EXT_UUID']" 2>/dev/null || true
DOCK_SCHEMA='org.gnome.shell.extensions.dash-to-dock'
dock_set() {
  local key="$1" value="$2"
  if gsettings --schemadir "$EXT_DIR/schemas" list-keys "$DOCK_SCHEMA" 2>/dev/null | grep -qx "$key"; then
    gsettings --schemadir "$EXT_DIR/schemas" set "$DOCK_SCHEMA" "$key" "$value" 2>/dev/null || true
  else
    echo "Skipping unsupported Dash to Dock setting: $key"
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
dock_set background-opacity 0.25
dock_set custom-theme-shrink true

echo "Applying WhiteSur GDM login-screen theme..."
if [[ -x "$HOME/.local/src/WhiteSur-gtk-theme/tweaks.sh" ]]; then
  sudo "$HOME/.local/src/WhiteSur-gtk-theme/tweaks.sh" -g || echo "GDM theme tweak was skipped; default GDM remains usable."
fi

echo "6/6 Switching display manager to GDM and removing KDE desktop packages..."
sudo systemctl disable sddm.service || true
sudo systemctl enable gdm.service
# Remove only the Plasma desktop/session and SDDM. Keep shared apps and dependencies safe.
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E '^(plasma-desktop|plasma-workspace|plasma-nm|plasma-pa|sddm)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}"
fi

echo
echo "GNOME + GDM configured. WhiteSur and Dash to Dock installed."
echo "KDE Plasma session packages removed where present; shared apps were preserved."
echo "Reboot with: sudo systemctl reboot"
