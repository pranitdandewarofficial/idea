#!/usr/bin/env bash
# PRANIT Arch Linux installer: WD Green 240GB only; Seagate HDD is a protected device.
set -Eeuo pipefail
trap 'echo; echo "INSTALL FAILED at line $LINENO. Do not rerun blindly; inspect the error first."' ERR

[[ $EUID -eq 0 ]] || { echo "Run from the Arch ISO as root."; exit 1; }
[[ -d /sys/firmware/efi/efivars ]] || { echo "UEFI mode required. Reboot the USB in UEFI mode."; exit 1; }
command -v pacstrap >/dev/null || { echo "This script must run in the official Arch ISO."; exit 1; }
ping -c 2 archlinux.org >/dev/null || { echo "Internet connection required."; exit 1; }

SSD_SERIAL="233108A0076A"
HDD_MODEL="ST3500414CS"
HDD_UUID="78269E2A269DEA00"
TARGET=""
PROTECTED_HDD=""

for d in $(lsblk -dnpo NAME,TYPE | awk '$2=="disk"{print $1}'); do
  serial="$(lsblk -dnro SERIAL "$d" | xargs)"
  model="$(lsblk -dnro MODEL "$d" | xargs)"
  [[ "$serial" == "$SSD_SERIAL" ]] && TARGET="$d"
  [[ "$model" == *"$HDD_MODEL"* ]] && PROTECTED_HDD="$d"
done

[[ -n "$TARGET" ]] || { echo "STOP: WD Green SSD serial $SSD_SERIAL not found."; exit 1; }
[[ -n "$PROTECTED_HDD" ]] || { echo "STOP: Seagate HDD not detected; refusing to continue."; exit 1; }
[[ "$TARGET" != "$PROTECTED_HDD" ]] || { echo "STOP: disk identity collision."; exit 1; }

PROTECTED_PART="$(lsblk -lnpo NAME,FSTYPE,UUID "$PROTECTED_HDD" | awk -v u="$HDD_UUID" '$2=="ntfs" && $3==u {print $1; exit}')"
[[ -n "$PROTECTED_PART" ]] || { echo "STOP: expected Seagate NTFS UUID not found."; exit 1; }

echo "===== VERIFIED DEVICES ====="
lsblk -dnro NAME,MODEL,SERIAL,SIZE "$TARGET"
echo "PROTECTED (will not be formatted or mounted):"
lsblk -dnro NAME,MODEL,SERIAL,SIZE "$PROTECTED_HDD"
echo
echo "WARNING: This erases every partition and all data on the WD Green SSD."
read -r -p 'Type ERASE-WD-GREEN-240GB to proceed: ' answer
[[ "$answer" == "ERASE-WD-GREEN-240GB" ]] || { echo "Cancelled."; exit 1; }

# Refuse if any target partition is mounted.
while read -r p; do
  [[ -n "$p" ]] || continue
  if findmnt -rn -S "$p" >/dev/null; then
    echo "STOP: $p is mounted. Unmount target SSD partitions first."; exit 1
  fi
done < <(lsblk -lnpo NAME "$TARGET" | tail -n +2)

# Do not proceed if the protected HDD or its NTFS partition is mounted.
if findmnt -rn -S "$PROTECTED_HDD" >/dev/null || findmnt -rn -S "$PROTECTED_PART" >/dev/null; then
  echo "STOP: Seagate HDD is mounted. Unmount it first; installer will not touch it."; exit 1
fi

read -r -p "New Linux username (lowercase): " USERNAME
[[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "Invalid username."; exit 1; }
read -r -p "Hostname [pranit-arch]: " HOSTNAME
HOSTNAME="${HOSTNAME:-pranit-arch}"
[[ "$HOSTNAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]] || { echo "Invalid hostname."; exit 1; }

echo "Partitioning verified WD Green SSD: $TARGET"
wipefs --all --force "$TARGET"
sgdisk --zap-all "$TARGET"
sgdisk -n 1:1MiB:+1GiB -t 1:EF00 -c 1:EFI "$TARGET"
sgdisk -n 2:0:0 -t 2:8300 -c 2:ARCHROOT "$TARGET"
partprobe "$TARGET"
udevadm settle

mapfile -t PARTS < <(lsblk -lnpo NAME "$TARGET" | tail -n +2)
[[ "${#PARTS[@]}" -eq 2 ]] || { echo "Expected exactly two new partitions."; exit 1; }
EFI="${PARTS[0]}"
ROOT="${PARTS[1]}"

mkfs.fat -F32 "$EFI"
mkfs.btrfs -f "$ROOT"

mount "$ROOT" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@log
btrfs subvolume create /mnt/@cache
umount /mnt

mount -o noatime,compress=zstd:3,ssd,discard=async,subvol=@ "$ROOT" /mnt
mkdir -p /mnt/{boot,home,var/log,var/cache}
mount -o noatime,compress=zstd:3,ssd,discard=async,subvol=@home "$ROOT" /mnt/home
mount -o noatime,compress=zstd:3,ssd,discard=async,subvol=@log "$ROOT" /mnt/var/log
mount -o noatime,compress=zstd:3,ssd,discard=async,subvol=@cache "$ROOT" /mnt/var/cache
mount "$EFI" /mnt/boot

sed -i 's/^#ParallelDownloads = 5/ParallelDownloads = 10/' /etc/pacman.conf
timedatectl set-ntp true
pacman -Sy --noconfirm archlinux-keyring

pacstrap -K /mnt \
  base linux linux-firmware intel-ucode btrfs-progs dosfstools \
  networkmanager sudo git curl wget \
  plasma-desktop plasma-workspace plasma-nm plasma-pa sddm \
  dolphin konsole ark kate gwenview okular spectacle ffmpegthumbs kio-extras \
  pipewire pipewire-alsa pipewire-pulse wireplumber \
  mesa vulkan-intel intel-media-driver qt6-wayland \
  xdg-desktop-portal xdg-desktop-portal-kde \
  bluez bluez-utils flatpak vlc mpv ffmpeg \
  noto-fonts noto-fonts-emoji ttf-dejavu ttf-liberation \
  cups system-config-printer power-profiles-daemon \
  unzip p7zip

genfstab -U /mnt >> /mnt/etc/fstab
ROOT_UUID="$(blkid -s UUID -o value "$ROOT")"

arch-chroot /mnt /bin/bash -s -- "$USERNAME" "$HOSTNAME" "$ROOT_UUID" <<'CHROOT'
set -Eeuo pipefail
USERNAME="$1"
HOSTNAME="$2"
ROOT_UUID="$3"

ln -sf /usr/share/zoneinfo/Asia/Kolkata /etc/localtime
hwclock --systohc
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=en_US.UTF-8' > /etc/locale.conf
echo 'KEYMAP=us' > /etc/vconsole.conf
echo "$HOSTNAME" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1 localhost
::1 localhost
127.0.1.1 $HOSTNAME.localdomain $HOSTNAME
EOF

useradd -m -G wheel,audio,video,storage -s /bin/bash "$USERNAME"
echo "Set password for $USERNAME:"
passwd "$USERNAME"
echo "Set root password:"
passwd
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel

systemctl enable NetworkManager
systemctl enable sddm
systemctl enable bluetooth
systemctl enable power-profiles-daemon
systemctl enable cups

bootctl --esp-path=/boot install
mkdir -p /boot/loader/entries
cat > /boot/loader/loader.conf <<EOF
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

# Defer per-user Flatpak and desktop theming until the first KDE login.
# Flatpak system helpers require a running user session on many systems.
install -d -m 0755 "/home/$USERNAME/.local/bin" "/home/$USERNAME/.config/autostart"
cat > "/home/$USERNAME/.local/bin/pranit-first-login.sh" <<'FIRSTLOGIN'
#!/usr/bin/env bash
set -Eeuo pipefail
LOG="$HOME/pranit-first-login-setup.log"
exec > >(tee -a "$LOG") 2>&1
trap 'echo "First-login setup stopped at line $LINENO. See $LOG"' ERR

flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user --noninteractive -y flathub com.brave.Browser

mkdir -p "$HOME/.local/src"
cd "$HOME/.local/src"
if [[ ! -d WhiteSur-kde ]]; then git clone --depth 1 https://github.com/vinceliuice/WhiteSur-kde.git; fi
if [[ ! -d WhiteSur-icon-theme ]]; then git clone --depth 1 https://github.com/vinceliuice/WhiteSur-icon-theme.git; fi
if [[ ! -d WhiteSur-cursors ]]; then git clone --depth 1 https://github.com/vinceliuice/WhiteSur-cursors.git; fi

# Upstream installers use their default options; theme application can be adjusted in KDE settings.
( cd WhiteSur-kde && ./install.sh ) || echo "WhiteSur KDE theme installer needs manual review; see upstream README."
( cd WhiteSur-icon-theme && ./install.sh ) || echo "WhiteSur icon installer needs manual review; see upstream README."
( cd WhiteSur-cursors && ./install.sh ) || echo "WhiteSur cursor installer needs manual review; see upstream README."

kwriteconfig6 --file kdeglobals --group General --key ColorScheme BreezeDark || true
kwriteconfig6 --file kdeglobals --group Icons --key Theme WhiteSur || true

rm -f "$HOME/.config/autostart/pranit-first-login.desktop"
echo "First-login setup finished. Log: $LOG"
FIRSTLOGIN
chmod 0755 "/home/$USERNAME/.local/bin/pranit-first-login.sh"
cat > "/home/$USERNAME/.config/autostart/pranit-first-login.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=PRANIT First Login Setup
Exec=/home/$USERNAME/.local/bin/pranit-first-login.sh
Terminal=true
X-KDE-autostart-after=panel
EOF
chown -R "$USERNAME:$USERNAME" "/home/$USERNAME/.local" "/home/$USERNAME/.config"
CHROOT

echo
echo "===== INSTALL COMPLETE ====="
echo "Installed Arch + KDE Plasma on verified WD Green SSD."
echo "Seagate HDD was not formatted, mounted, or modified."
echo "Remove USB and reboot. Log in as $USERNAME."
echo "For WhiteSur styling and macOS-style dock, follow the post-install README."
echo "Run: reboot"
