#!/usr/bin/env bash
# Recover the existing PRANIT Arch install with automatic KDE login; never repartition.
set -Eeuo pipefail
trap 'echo "RECOVERY FAILED at line $LINENO. Keep the USB booted and share this error."' ERR

[[ $EUID -eq 0 ]] || { echo "Run as root from the Arch ISO."; exit 1; }
command -v arch-chroot >/dev/null || { echo "Boot the official Arch ISO first."; exit 1; }
mountpoint -q /mnt || { echo "/mnt is not mounted. Stop."; exit 1; }
mountpoint -q /mnt/boot || { echo "/mnt/boot is not mounted. Stop."; exit 1; }
[[ -f /mnt/etc/arch-release ]] || { echo "Arch installation not found at /mnt."; exit 1; }
arch-chroot /mnt id pranit >/dev/null 2>&1 || { echo "Installed user pranit not found."; exit 1; }

ROOT_SOURCE="$(findmnt -no SOURCE /mnt | sed 's/\[.*//')"
ROOT_UUID="$(blkid -s UUID -o value "$ROOT_SOURCE")"
[[ -n "$ROOT_UUID" ]] || { echo "Could not identify installed Btrfs root UUID."; exit 1; }

# Generate an undisclosed random account password so SDDM can autologin safely.
# User does not need to type or know it. sudo is configured for passwordless use.
RANDOM_PASS="$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')"
printf 'pranit:%s\n' "$RANDOM_PASS" | arch-chroot /mnt chpasswd
unset RANDOM_PASS

arch-chroot /mnt /bin/bash -s -- "$ROOT_UUID" <<'CHROOT'
set -Eeuo pipefail
ROOT_UUID="$1"
usermod -aG wheel,audio,video,storage pranit
install -d -m 0755 /etc/sudoers.d /etc/sddm.conf.d
echo '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' > /etc/sudoers.d/10-wheel-nopasswd
chmod 440 /etc/sudoers.d/10-wheel-nopasswd

cat > /etc/sddm.conf.d/autologin.conf <<'EOF'
[Autologin]
User=pranit
Session=plasma
Relogin=false
EOF

systemctl enable NetworkManager sddm bluetooth power-profiles-daemon cups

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
echo "RECOVERY COMPLETE. Automatic KDE login for pranit is configured."
echo "No partitions were changed or formatted. Reboot with: reboot"
