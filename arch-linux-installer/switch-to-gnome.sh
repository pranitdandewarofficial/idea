#!/usr/bin/env bash
# PRANIT: minimal official Arch GNOME migration. Run as user pranit.
# No disk operations. Keeps personal files and shared runtime dependencies safe.
set -Eeuo pipefail
trap 'echo; echo "Stopped at line $LINENO. No partitions or personal files were changed."; exit 1' ERR

[[ "$(id -un)" == "pranit" ]] || { echo "Run as user pranit."; exit 1; }
grep -q '^ID=arch$' /etc/os-release || { echo "Installed Arch Linux is required."; exit 1; }
command -v sudo >/dev/null
ping -c 1 -W 5 archlinux.org >/dev/null || { echo "Connect to the internet first."; exit 1; }

echo "[1/6] Installing minimal GNOME from official Arch repositories..."
sudo pacman -Syu --needed --noconfirm
sudo pacman -S --needed --noconfirm \
  gnome-shell gnome-session gdm gnome-control-center gnome-settings-daemon \
  gnome-keyring gnome-terminal nautilus xdg-desktop-portal-gnome \
  gnome-tweaks gnome-shell-extensions gnome-disk-utility gnome-system-monitor \
  gnome-backgrounds gnome-themes-extra gnome-text-editor loupe evince file-roller \
  gnome-calculator networkmanager pipewire pipewire-alsa pipewire-pulse wireplumber \
  bluez bluez-utils cups smartmontools desktop-file-utils

echo "[2/6] Enabling GNOME login and essential services..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable gdm.service
sudo systemctl set-default graphical.target
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service 2>/dev/null || true
sudo systemctl enable --now cups.service 2>/dev/null || true
sudo systemctl enable --now fstrim.timer

echo "[3/6] Removing KDE Plasma and installed KDE applications..."
KDE_APP_REGEX='^(plasma.*|kwin.*|sddm.*|dolphin|konsole|ark|kate|kwrite|gwenview|okular|spectacle|kio-extras|kdeconnect|kde-cli-tools|kscreen|partitionmanager|yakuake|kwalletmanager.*|kcalc|kcharselect|dragon|elisa|falkon|konqueror|kfind|kruler|kamoso|korganizer|kontact|kmail|kaddressbook|akregator|konversation|krdc|krfb|filelight|kde-gtk-config|systemsettings|kinfocenter|print-manager|kdegraphics-.*|kdenetwork-.*|kactivitymanagerd|kglobalaccel.*|kdeclarative|kdecoration|kded|kdesu|libplasma|polkit-kde-agent|xdg-desktop-portal-kde|plasma-activities|kdenlive|krita|kmymoney|calligra.*|kdevelop|okteta|qt5-tools|qt6-tools|qt5ct|kvantum.*|qt6ct|qt5-.*tools|qt6-.*tools)$'
mapfile -t KDE_PKGS < <(pacman -Qq | grep -E "$KDE_APP_REGEX" | grep -vE '^(qt5-base|qt6-base)$' || true)
if (("${#KDE_PKGS[@]}" > 0)); then
  printf 'Selected KDE packages:\n'
  printf '  %s\n' "${KDE_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${KDE_PKGS[@]}" || echo "Pacman retained packages required by other apps."
else
  echo "No matching KDE desktop/app packages found."
fi

echo "[3b/6] Removing optional tours, parental-control UI and topology tools..."
OPTIONAL_REGEX='^(gnome-tour|gnome-characters|malcontent|malcontent-ui|parental-controls|hwloc|lstopo|qt5-tools|qt6-tools)$'
mapfile -t OPTIONAL_PKGS < <(pacman -Qq | grep -E "$OPTIONAL_REGEX" || true)
if (("${#OPTIONAL_PKGS[@]}" > 0)); then
  printf 'Optional packages selected for removal:\n'
  printf '  %s\n' "${OPTIONAL_PKGS[@]}"
  sudo pacman -Rns --noconfirm "${OPTIONAL_PKGS[@]}" || echo "Some optional packages are dependencies and were retained."
else
  echo "No matching optional packages found."
fi

echo "[3c/6] Clearing stale KDE session activation caches (not personal documents)..."
rm -f "$HOME/.cache/ksycoca6_"* "$HOME/.cache/ksycoca5_"* 2>/dev/null || true
rm -f "$HOME/.config/autostart/"*kde*.desktop "$HOME/.config/autostart/"*plasma*.desktop 2>/dev/null || true
systemctl --user reset-failed 2>/dev/null || true

echo "[4/6] Removing GNOME Console and stale KDE launchers..."
sudo pacman -Rns --noconfirm gnome-console 2>/dev/null || true
mkdir -p "$HOME/.local/share/applications"
find "$HOME/.local/share/applications" -maxdepth 1 -type f \
  \( -iname '*dolphin*.desktop' -o -iname '*konsole*.desktop' -o -iname '*ark*.desktop' \
  -o -iname '*kate*.desktop' -o -iname '*kwrite*.desktop' -o -iname '*gwenview*.desktop' \
  -o -iname '*okular*.desktop' -o -iname '*spectacle*.desktop' -o -iname '*systemsettings*.desktop' \
  -o -iname '*kinfocenter*.desktop' -o -iname '*kdeconnect*.desktop' \) -delete
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

echo "[4b/6] Securing the EFI /boot mount permissions..."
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
  echo "EFI /boot permissions tightened. Backup: $FSTAB_BACKUP"
else
  echo "No /boot entry found in /etc/fstab; leaving mount configuration unchanged."
fi

echo "[5/6] Keeping Brave and current GDM login customization untouched..."
echo "Brave and existing GDM customizations are left untouched."
sudo systemctl enable gdm.service

echo "[6/6] SSD, bootloader and remaining-service diagnostics (read-only)..."
echo "--- Boot mount and permissions ---"
findmnt -T /boot -o TARGET,SOURCE,FSTYPE,OPTIONS 2>/dev/null || true
stat -c '%A %a %U:%G %n' /boot /boot/loader /boot/loader/random-seed 2>/dev/null || true
bootctl status --no-pager 2>/dev/null || true
echo "--- Remaining KDE packages ---"
pacman -Qq | grep -Ei '^(plasma|kwin|kde|kactivity|kglobalaccel)' || true
echo "--- Remaining KDE user services ---"
systemctl --user list-units --all --no-pager 2>/dev/null | grep -Ei 'kde|plasma' || true
echo "--- GNOME keyring process ---"
pgrep -a gnome-keyring-daemon || true

lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,TYPE,MOUNTPOINTS
SSD_DEV="$(lsblk -dnpo NAME,SERIAL | awk '$2=="233108A0076A" {print $1; exit}')"
if [[ -n "$SSD_DEV" ]]; then
  sudo smartctl -x "$SSD_DEV" || true
else
  echo "Known WD Green SSD serial not detected; skipping SMART."
fi
systemd-analyze || true
systemd-analyze critical-chain || true
systemctl --failed --no-pager || true
sudo journalctl -b -p err --no-pager -n 35 || true

echo "Minimal GNOME migration completed. KDE apps removed where dependency-safe."
echo "GNOME Terminal retained; GNOME Console removal attempted. Brave and current GDM appearance preserved."
echo "No disks or personal files were modified. Reboot with: sudo reboot"
