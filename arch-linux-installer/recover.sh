#!/usr/bin/env bash
# Recover PRANIT Arch install after the interactive password step failed.
set -Eeuo pipefail
trap 'echo "RECOVERY FAILED at line $LINENO. Keep the USB booted and share this error."' ERR

[[ $EUID -eq 0 ]] || { echo "Run as root from the Arch ISO."; exit 1; }
command -v arch-chroot >/dev/null || { echo "This must run from the Arch ISO."; exit 1; }
mountpoint -q /mnt || { echo "/mnt is not mounted. Stop; do not repartition."; exit 1; }
mountpoint -q /mnt/boot || { echo "/mnt/boot (EFI) is not mounted. Stop; do not repartition."; exit 1; }
[[ -f /mnt/etc/arch-release ]] || { echo "No Arch installation found at /mnt."; exit 1; }
id -u pranit >/dev/null 2>&1 && echo "Live ISO user check is irrelevant; checking installed system..."
arch-chroot /mnt id pranit >/dev/null 2>&1 || { echo "Installed user pranit not found; stop and share this screen."; exit 1; }

ROOT_SOURCE="$(findmnt -no SOURCE /mnt | sed 's/\[.*//')"
ROOT_UUID="$(blkid -s UUID -o value "$ROOT_SOURCE")"
[[ -n "$ROOT_UUID" ]] || { echo "Could not identify installed Btrfs root UUID."; exit 1; }

echo "Set the password for user pranit. Type it twice carefully; characters will not appear."
arch-chroot /mnt passwd pranit
echo "Set the root password. Type it twice carefully."
arch-chroot /mnt passwd

arch-chroot /mnt /bin/bash -s -- "$ROOT_UUID" <<'CHROOT'
set -Eeuo pipefail
ROOT_UUID="$1"
grep -q '^%wheel ALL=(ALL:ALL) ALL$' /etc/sudoers.d/10-wheel 2>/dev/null || echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel

systemctl enable NetworkManager
systemctl enable sddm
systemctl enable bluetooth
systemctl enable power-profiles-daemon
systemctl enable cups

bootctl --esp-path=/boot install
mkdir -p /boot/loader/entries
cat > /boot/loader/loader.conf <<'EOF'
default arch.conf
timeout 3
console-mode max
editor no
EOF
cat > /boot/loader/entries/arch.conf <<EOF
title Arch Linux
linux /vmlinuz-linux
initrd /intel-ucode.img
initrd /initramfs-linux.img
options root=UUID=$ROOT_UUID rw rootflags=subvol=@
EOF

install -d -m 0755 /home/pranit/.local/bin /home/pranit/.config/autostart
cat > /home/pranit/.local/bin/pranit-first-login.sh <<'FIRSTLOGIN'
#!/usr/bin/env bash
set -Eeuo pipefail
LOG="$HOME/pranit-first-login-setup.log"
exec > >(tee -a "$LOG") 2>&1
trap 'echo "First-login setup stopped at line $LINENO. See $LOG"' ERR
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user --noninteractive -y flathub com.brave.Browser
mkdir -p "$HOME/.local/src"
cd "$HOME/.local/src"
for repo in WhiteSur-kde WhiteSur-icon-theme WhiteSur-cursors; do
  [[ -d "$repo" ]] || git clone --depth 1 "https://github.com/vinceliuice/$repo.git"
done
( cd WhiteSur-kde && ./install.sh ) || echo "WhiteSur KDE theme needs manual review."
( cd WhiteSur-icon-theme && ./install.sh ) || echo "WhiteSur icons need manual review."
( cd WhiteSur-cursors && ./install.sh ) || echo "WhiteSur cursors need manual review."
kwriteconfig6 --file kdeglobals --group General --key ColorScheme BreezeDark || true
kwriteconfig6 --file kdeglobals --group Icons --key Theme WhiteSur || true
rm -f "$HOME/.config/autostart/pranit-first-login.desktop"
echo "First-login setup finished. Log: $LOG"
FIRSTLOGIN
chmod 0755 /home/pranit/.local/bin/pranit-first-login.sh
cat > /home/pranit/.config/autostart/pranit-first-login.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=PRANIT First Login Setup
Exec=/home/pranit/.local/bin/pranit-first-login.sh
Terminal=true
X-KDE-autostart-after=panel
EOF
chown -R pranit:pranit /home/pranit/.local /home/pranit/.config
CHROOT

echo
echo "RECOVERY COMPLETE. No partitions were changed or formatted."
echo "Reboot with: reboot"
