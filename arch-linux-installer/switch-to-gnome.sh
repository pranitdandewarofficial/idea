#!/usr/bin/env bash
# PRANIT Arch GNOME + WhiteSur macOS-style setup.
# Run as the logged-in user "pranit" from a GNOME terminal.
# Never formats disks, never touches user documents, never removes shared libraries forcibly.
set -Eeuo pipefail
trap 'echo; echo "ERROR at line $LINENO. Review the message above; disk partitions and personal files were not changed."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run this as user pranit, not root."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "This script requires installed Arch Linux."; exit 1; }
command -v sudo >/dev/null
command -v git >/dev/null || { echo "Install git first: sudo pacman -S git"; exit 1; }
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Internet connection required."; exit 1; }

WORK="$HOME/.cache/pranit-macos-setup"
mkdir -p "$WORK"
echo "======================================================"
echo " PRANIT | GNOME + WhiteSur macOS-style desktop setup"
echo "======================================================"

echo "[1/8] Updating Arch and installing GNOME essentials..."
sudo pacman -Syu --needed --noconfirm
sudo pacman -S --needed --noconfirm \
  gnome-shell gnome-session gdm gnome-control-center gnome-settings-daemon \
  gnome-keyring gnome-terminal nautilus xdg-desktop-portal-gnome \
  gnome-tweaks gnome-shell-extensions gnome-disk-utility gnome-system-monitor \
  gnome-text-editor loupe evince file-roller gnome-calculator \
  networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups git sassc glib2 imagemagick curl unzip \
  gnome-shell-extension-dash-to-dock

echo "[2/8] Selecting GDM and essential desktop services..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true
sudo systemctl enable --now fstrim.timer

echo "[3/8] Removing KDE Plasma, KDE apps and KDE session services..."
# Match KDE desktop/application packages, not shared Qt/KF runtime libraries.
KDE_REGEX='^(plasma-[[:alnum:]_.+-]+|plasma[0-9]+support|kwin([[:alnum:]_.+-]*)|kde-[[:alnum:]_.+-]+|kde[a-z][[:alnum:]_.+-]*|kactivitymanagerd|kglobalaccel(d)?|kded|kdecoration|kdesu|libplasma|polkit-kde-agent|xdg-desktop-portal-kde|sddm|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kscreen|partitionmanager|yakuake|kwalletmanager([[:alnum:]_.+-]*)|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|systemsettings|kinfocenter|print-manager|kdenlive|krita|kmymoney|calligra([[:alnum:]_.+-]*)|kdevelop|okteta|qt5-tools|qt6-tools|qt5ct|qt6ct|kvantum([[:alnum:]_.+-]*))$'
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_REGEX" || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'KDE packages selected (%s):\n' "${#KDE_PKGS[@]}"
  printf '  %s\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || {
    echo "Pacman protected dependencies. Remaining packages will be reported at the end."
  }
else
  echo "No matching KDE desktop/application packages found."
fi
# Remove only KDE-specific user session settings/caches, not documents or general app data.
rm -f "$HOME/.cache/ksycoca5_"* "$HOME/.cache/ksycoca6_"* 2>/dev/null || true
rm -f "$HOME/.config/autostart/"*kde*.desktop "$HOME/.config/autostart/"*plasma*.desktop 2>/dev/null || true
rm -f "$HOME/.config/kactivitymanagerdrc" "$HOME/.config/kglobalshortcutsrc" \
      "$HOME/.config/kwinrc" "$HOME/.config/ksmserverrc" "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null || true
rm -rf "$HOME/.local/share/kactivitymanagerd" "$HOME/.cache/plasma" 2>/dev/null || true
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete

echo "[4/8] Installing WhiteSur dark GTK/GNOME theme with blue accent..."
if [[ ! -d "$WORK/WhiteSur-gtk-theme/.git" ]]; then
  rm -rf "$WORK/WhiteSur-gtk-theme"
  git clone --depth=1 https://github.com/vinceliuice/WhiteSur-gtk-theme.git "$WORK/WhiteSur-gtk-theme"
else
  git -C "$WORK/WhiteSur-gtk-theme" pull --ff-only
fi
(
  cd "$WORK/WhiteSur-gtk-theme"
  ./install.sh -c dark -t blue -l --shell -i arch -b default
  sudo ./tweaks.sh -g -b default
)

echo "[5/8] Installing WhiteSur macOS icons and cursors..."
if [[ ! -d "$WORK/WhiteSur-icon-theme/.git" ]]; then
  rm -rf "$WORK/WhiteSur-icon-theme"
  git clone --depth=1 https://github.com/vinceliuice/WhiteSur-icon-theme.git "$WORK/WhiteSur-icon-theme"
else
  git -C "$WORK/WhiteSur-icon-theme" pull --ff-only
fi
(
  cd "$WORK/WhiteSur-icon-theme"
  ./install.sh -t default -a
)
if [[ ! -d "$WORK/WhiteSur-cursors/.git" ]]; then
  rm -rf "$WORK/WhiteSur-cursors"
  git clone --depth=1 https://github.com/vinceliuice/WhiteSur-cursors.git "$WORK/WhiteSur-cursors"
else
  git -C "$WORK/WhiteSur-cursors" pull --ff-only
fi
(
  cd "$WORK/WhiteSur-cursors"
  ./install.sh
)

echo "[6/8] Applying macOS-style GNOME layout..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
gsettings set org.gnome.desktop.interface gtk-theme 'WhiteSur-Dark' || true
gsettings set org.gnome.desktop.interface icon-theme 'WhiteSur' || true
gsettings set org.gnome.desktop.interface cursor-theme 'WhiteSur-cursors' || true
gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:' || true
gsettings set org.gnome.desktop.interface enable-animations true || true

# Enable extensions only when installed and compatible with this GNOME release.
gnome-extensions enable user-theme@gnome-shell-extensions.gcampax.github.com 2>/dev/null || true
gnome-extensions enable dash-to-dock@micxgx.gmail.com 2>/dev/null || true
if gsettings list-schemas | grep -qx 'org.gnome.shell.extensions.dash-to-dock'; then
  gsettings set org.gnome.shell.extensions.dash-to-dock dock-position 'BOTTOM' || true
  gsettings set org.gnome.shell.extensions.dash-to-dock extend-height false || true
  gsettings set org.gnome.shell.extensions.dash-to-dock dock-fixed true || true
  gsettings set org.gnome.shell.extensions.dash-to-dock autohide true || true
  gsettings set org.gnome.shell.extensions.dash-to-dock intellihide true || true
  gsettings set org.gnome.shell.extensions.dash-to-dock transparency-mode 'FIXED' || true
  gsettings set org.gnome.shell.extensions.dash-to-dock background-opacity 0.28 || true
  gsettings set org.gnome.shell.extensions.dash-to-dock dash-max-icon-size 48 || true
  gsettings set org.gnome.shell.extensions.dash-to-dock show-trash false || true
  gsettings set org.gnome.shell.extensions.dash-to-dock show-mounts false || true
fi

# Set a matching WhiteSur wallpaper if the upstream theme repository includes one.
WALLPAPER="$(find "$WORK/WhiteSur-gtk-theme" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) 2>/dev/null | grep -Ei 'wallpaper|background|big.?sur' | head -n 1 || true)"
if [[ -n "$WALLPAPER" ]]; then
  gsettings set org.gnome.desktop.background picture-uri "file://$WALLPAPER" || true
  gsettings set org.gnome.desktop.background picture-uri-dark "file://$WALLPAPER" || true
  gsettings set org.gnome.desktop.background picture-options 'zoom' || true
fi

echo "[7/8] Securing systemd-boot EFI mount permissions..."
if grep -qE '^[[:space:]]*[^#[:space:]]+[[:space:]]+/boot[[:space:]]' /etc/fstab; then
  FSTAB_BACKUP="/etc/fstab.pranit-backup.$(date +%Y%m%d-%H%M%S)"
  sudo cp -a /etc/fstab "$FSTAB_BACKUP"
  TMP_FSTAB="$(mktemp)"
  awk '
    $2 == "/boot" {
      count = split($4, opts, ",")
      newopts = ""
      for (i = 1; i <= count; i++) {
        if (opts[i] !~ /^(fmask|dmask|umask)=/) {
          newopts = newopts (newopts == "" ? "" : ",") opts[i]
        }
      }
      newopts = newopts (newopts == "" ? "" : ",") "fmask=0177,dmask=0077"
      $4 = newopts
    }
    { print }
  ' /etc/fstab > "$TMP_FSTAB"
  sudo install -o root -g root -m 644 "$TMP_FSTAB" /etc/fstab
  rm -f "$TMP_FSTAB"
  sudo mount -o remount /boot
  echo "EFI /boot permissions secured. Original fstab backup: $FSTAB_BACKUP"
else
  echo "No /boot fstab entry found; no mount configuration changed."
fi

echo "[8/8] Final verification..."
sudo update-desktop-database /usr/share/applications 2>/dev/null || true
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
echo "--- Active desktop and display manager ---"
echo "Desktop: ${XDG_CURRENT_DESKTOP:-unknown}"
systemctl is-active gdm.service || true
echo "--- KDE desktop/application packages still installed (dependency-protected items may remain) ---"
pacman -Qq | grep -Ei '^(plasma|kwin|kde-|kde[a-z]|kactivitymanagerd|kglobalaccel|kded|kdecoration|kdesu|libplasma|polkit-kde-agent|xdg-desktop-portal-kde)' || true
echo "--- WhiteSur settings ---"
gsettings get org.gnome.desktop.interface gtk-theme || true
gsettings get org.gnome.desktop.interface icon-theme || true
gsettings get org.gnome.desktop.interface cursor-theme || true
echo "--- EFI permissions ---"
findmnt -T /boot -o TARGET,SOURCE,FSTYPE,OPTIONS || true
stat -c '%A %a %U:%G %n' /boot /boot/loader /boot/loader/random-seed 2>/dev/null || true
echo "--- Boot time and failed services ---"
systemd-analyze || true
systemctl --failed --no-pager || true
echo "--- Current boot errors (hardware firmware warnings may remain) ---"
sudo journalctl -b -p err --no-pager -n 25 || true

echo
echo "SETUP FINISHED. Reboot to apply the WhiteSur GDM/login screen and shell theme:"
echo "sudo reboot"
echo "Brave and user documents were not removed. No SSD/HDD diagnostics or disk formatting were run."
