#!/usr/bin/env bash
# PRANIT Arch: GNOME + WhiteSur macOS-style desktop, KDE cleanup and safe SSD/boot tuning.
# Run as user pranit from the installed Arch desktop. Never run from the Arch ISO.
set -Eeuo pipefail
trap 'echo; echo "SETUP FAILED at line $LINENO. No disk partitions are modified by this script."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Log in as user pranit, then run this script."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script only supports the installed Arch Linux system."; exit 1; }
command -v sudo >/dev/null || { echo "sudo is required."; exit 1; }
ping -c 2 archlinux.org >/dev/null || { echo "Connect to the internet and retry."; exit 1; }

echo "1/7 Installing GNOME, GDM and required utilities (already-installed packages are reused)..."
sudo pacman -Syu --needed --noconfirm \
  gnome gdm gnome-tweaks gnome-shell-extensions gnome-extensions-app \
  gtk4 gtk3 sassc git curl wget unzip glib2 python gnome-console nautilus \
  smartmontools

echo "2/7 Installing/updating WhiteSur theme sources only when missing..."
mkdir -p "$HOME/.local/src"
cd "$HOME/.local/src"
for repo in WhiteSur-gtk-theme WhiteSur-icon-theme WhiteSur-cursors; do
  if [[ ! -d "$repo/.git" ]]; then
    git clone --depth 1 "https://github.com/vinceliuice/$repo.git"
  fi
done

echo "3/7 Applying WhiteSur dark theme, icons and cursors..."
( cd WhiteSur-gtk-theme && ./install.sh -c dark -t blue --shell -i apple -l )
( cd WhiteSur-icon-theme && ./install.sh )
( cd WhiteSur-cursors && ./install.sh )

echo "4/7 Installing Dash to Dock for the detected GNOME Shell version..."
SHELL_MAJOR="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
EXT_UUID="dash-to-dock@micxgx.gmail.com"
INFO="$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$EXT_UUID&shell_version=$SHELL_MAJOR")"
DOWNLOAD_PATH="$(python -c 'import json,sys; print(json.load(sys.stdin)["download_url"] or "")' <<< "$INFO")"
[[ -n "$DOWNLOAD_PATH" ]] || { echo "No compatible Dash to Dock release found for GNOME $SHELL_MAJOR."; exit 1; }
TMP_ZIP="$(mktemp --suffix=.zip)"
curl -fL "https://extensions.gnome.org$DOWNLOAD_PATH" -o "$TMP_ZIP"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"
mkdir -p "$EXT_DIR"
unzip -oq "$TMP_ZIP" -d "$EXT_DIR"
[[ ! -d "$EXT_DIR/schemas" ]] || glib-compile-schemas "$EXT_DIR/schemas"
rm -f "$TMP_ZIP"

echo "5/7 Applying GNOME dark mode, WhiteSur and floating dock..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:' || true
gsettings set org.gnome.shell disable-user-extensions false || true
THEME_NAME="$(find "$HOME/.themes" "$HOME/.local/share/themes" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur-Dark*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$THEME_NAME" ]] || gsettings set org.gnome.desktop.interface gtk-theme "$THEME_NAME" || true
ICON_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname 'WhiteSur*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$ICON_NAME" ]] || gsettings set org.gnome.desktop.interface icon-theme "$ICON_NAME" || true
CURSOR_NAME="$(find "$HOME/.local/share/icons" -mindepth 1 -maxdepth 1 -type d -iname '*WhiteSur*cursor*' -printf '%f\n' 2>/dev/null | head -n1 || true)"
[[ -z "$CURSOR_NAME" ]] || gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_NAME" || true
gsettings set org.gnome.shell enabled-extensions "['$EXT_UUID']" || true

DOCK_SCHEMA='org.gnome.shell.extensions.dash-to-dock'
dock_set() {
  local key="$1" value="$2"
  if gsettings --schemadir "$EXT_DIR/schemas" list-keys "$DOCK_SCHEMA" 2>/dev/null | grep -qx "$key"; then
    gsettings --schemadir "$EXT_DIR/schemas" set "$DOCK_SCHEMA" "$key" "$value" || true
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

echo "Applying WhiteSur GDM login theme where supported..."
if [[ -x "$HOME/.local/src/WhiteSur-gtk-theme/tweaks.sh" ]]; then
  sudo "$HOME/.local/src/WhiteSur-gtk-theme/tweaks.sh" -g || echo "GDM theme customization skipped; standard GDM login remains enabled."
fi

echo "6/7 Switching to GDM and removing installed KDE/Plasma apps..."
sudo systemctl disable sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target

# Curated desktop/app packages only. Do not remove KDE Framework libraries or shared dependencies.
KDE_REGEX='^(plasma-desktop|plasma-workspace|plasma-nm|plasma-pa|plasma-browser-integration|plasma-systemmonitor|plasma-disks|plasma-firewall|plasma-vault|plasma-thunderbolt|sddm|dolphin|konsole|ark|kate|gwenview|okular|spectacle|kio-extras|kdeconnect|kde-cli-tools|kscreen|partitionmanager|yakuake|kwalletmanager|kcalc|kcharselect|dragon|elisa)$'
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_REGEX" || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Removing these installed KDE desktop/app packages:\n'
  printf '  %s\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}"
else
  echo "No packages from the KDE cleanup list are installed."
fi

echo "7/7 Enabling safe SSD maintenance and collecting boot/drive diagnostics..."
sudo systemctl enable --now fstrim.timer
echo "Current boot timing:"
systemd-analyze || true
echo "Top boot services:"
systemd-analyze blame | head -12 || true
echo "Detected drives:"
lsblk -o NAME,MODEL,SERIAL,SIZE,ROTA,TYPE,MOUNTPOINTS
echo "SMART device scan:"
sudo smartctl --scan-open || true
echo "Failed services:"
systemctl --failed --no-pager || true

echo
echo "PRANIT GNOME setup and safe SSD maintenance configured."
echo "KDE desktop/apps removed from the curated list; shared KDE libraries were not targeted."
echo "No partitions were formatted and no filesystem repair was attempted."
echo "Reboot with: sudo systemctl reboot"
