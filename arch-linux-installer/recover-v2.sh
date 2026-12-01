#!/usr/bin/env bash
# PRANIT Arch recovery v2: set passwords without interactive passwd typing mismatch.
set -Eeuo pipefail
trap 'echo "RECOVERY FAILED at line $LINENO. Do not reboot; share this error."' ERR

[[ $EUID -eq 0 ]] || { echo "Run as root from Arch ISO."; exit 1; }
command -v arch-chroot >/dev/null || { echo "Boot the official Arch ISO first."; exit 1; }
mountpoint -q /mnt || { echo "/mnt is not mounted. Stop."; exit 1; }
mountpoint -q /mnt/boot || { echo "/mnt/boot is not mounted. Stop."; exit 1; }
[[ -f /mnt/etc/arch-release ]] || { echo "Arch installation not found at /mnt."; exit 1; }
arch-chroot /mnt id pranit >/dev/null 2>&1 || { echo "User pranit not found in installed system."; exit 1; }

get_password() {
  local label="$1" a b
  while true; do
    printf '%s' "$label"
    IFS= read -r -s a
    printf '\nRetype password: '
    IFS= read -r -s b
    printf '\n'
    if [[ -n "$a" && "$a" == "$b" ]]; then
      REPLY="$a"
      unset a b
      return 0
    fi
    echo "Passwords were empty or did not match. Try again."
    unset a b
  done
}

echo "Set a simple password using English letters and numbers for now. Input is hidden."
get_password "New password for pranit: "
USER_PASS="$REPLY"
get_password "New root password: "
ROOT_PASS="$REPLY"

printf 'pranit:%s\nroot:%s\n' "$USER_PASS" "$ROOT_PASS" | arch-chroot /mnt chpasswd
unset USER_PASS ROOT_PASS

ROOT_SOURCE="$(findmnt -no SOURCE /mnt | sed 's/\[.*//')"
ROOT_UUID="$(blkid -s UUID -o value "$ROOT_SOURCE")"
[[ -n "$ROOT_UUID" ]] || { echo "Could not detect root filesystem UUID."; exit 1; }

arch-chroot /mnt /bin/bash -s -- "$ROOT_UUID" <<'CHROOT'
set -Eeuo pipefail
ROOT_UUID="$1"
install -d -m 0755 /etc/sudoers.d
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel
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
CHROOT

echo
echo "RECOVERY COMPLETE. Passwords set; bootloader and services configured."
echo "No partitioning or formatting was performed."
echo "Now run: reboot"
