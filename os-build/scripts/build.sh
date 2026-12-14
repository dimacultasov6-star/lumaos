#!/usr/bin/env bash
set -euo pipefail

# LumaOS ISO builder
# Remasters an official Ubuntu 24.04 Desktop (amd64) ISO into LumaOS.
# Run on Ubuntu 22.04/24.04 (amd64) as root:
#   sudo bash scripts/build.sh
#
# Env options:
#   ISO_URL   - source Ubuntu ISO URL (default: Ubuntu 24.04.4 desktop amd64)
#   ISO_IN    - path to already-downloaded source ISO (skips download)
#   WORKDIR   - working directory (default: <project>/work)
#   OUT_DIR   - output directory (default: <project>/out)

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Запустите от root: sudo bash scripts/build.sh" >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CONFIG_DIR="${PROJECT_DIR}/config"
INSTALLER_DIR="${PROJECT_DIR}/installer"

OS_NAME="LumaOS"
OS_VERSION="1.0"
OS_ID="lumaos"
OS_PRETTY="LumaOS 1.0 (на базе Ubuntu 24.04 LTS)"
ISO_LABEL="LUMAOS_1_0"
ISO_NAME="lumaos-amd64.iso"

ISO_URL="${ISO_URL:-https://releases.ubuntu.com/24.04/ubuntu-24.04.5.1-desktop-amd64.iso}"
ISO_IN="${ISO_IN:-}"
WORKDIR="${WORKDIR:-${PROJECT_DIR}/work}"
OUT_DIR="${OUT_DIR:-${PROJECT_DIR}/out}"

ISO_MNT="${WORKDIR}/iso-mnt"
ISO_EXTRACT="${WORKDIR}/iso-extract"
EDIT_DIR="${WORKDIR}/edit"
ROOT_MNT="${WORKDIR}/root-mnt"

log() { echo ""; echo "==> $*"; }

cleanup_mounts() {
  set +e
  for m in "${EDIT_DIR}/sys/firmware/efi/efivars" "${EDIT_DIR}/sys" "${EDIT_DIR}/proc" "${EDIT_DIR}/dev/pts" "${EDIT_DIR}/dev" "${EDIT_DIR}/run" "${ROOT_MNT}" "${ISO_MNT}"; do
    if mountpoint -q "$m" 2>/dev/null; then umount -lf "$m" 2>/dev/null || true; fi
  done
}
trap cleanup_mounts EXIT

log "Установка зависимостей для сборки..."
apt-get update
apt-get install -y --no-install-recommends \
  xorriso rsync squashfs-tools grub-pc-bin grub-efi-amd64-bin \
  grub-efi-amd64-signed shim-signed mtools dosfstools \
  isolinux syslinux-common ca-certificates curl wget p7zip-full \
  gdisk findutils coreutils sed librsvg2-bin imagemagick

mkdir -p "${WORKDIR}" "${OUT_DIR}"
rm -rf "${ISO_EXTRACT}" "${EDIT_DIR}" "${ROOT_MNT}"
mkdir -p "${ISO_MNT}" "${ISO_EXTRACT}" "${EDIT_DIR}" "${ROOT_MNT}"

if [[ -n "${ISO_IN}" && -f "${ISO_IN}" ]]; then
  SRC_ISO="${ISO_IN}"
else
  SRC_ISO="${WORKDIR}/ubuntu-base.iso"
  if [[ ! -f "${SRC_ISO}" ]]; then
    log "Скачивание базового ISO Ubuntu..."
    echo "URL: ${ISO_URL}"
    curl -L --fail --retry 3 -o "${SRC_ISO}.part" "${ISO_URL}"
    mv -f "${SRC_ISO}.part" "${SRC_ISO}"
  else
    log "Используем уже скачанный ISO: ${SRC_ISO}"
  fi
fi

log "Распаковка исходного ISO..."
mount -o loop,ro "${SRC_ISO}" "${ISO_MNT}"
rsync -a --exclude=/casper/filesystem.squashfs --exclude=/casper/*.squashfs \
  "${ISO_MNT}/" "${ISO_EXTRACT}/" || true
# copy any non-squashfs casper files (manifest, size, initrd, vmlinuz) - already copied; ensure all content copied
rsync -a "${ISO_MNT}/" "${ISO_EXTRACT}/"
cleanup_mounts
# unmount ISO_MNT explicitly
if mountpoint -q "${ISO_MNT}" 2>/dev/null; then umount -lf "${ISO_MNT}"; fi

chmod -R u+w "${ISO_EXTRACT}"

log "Распаковка файловой системы (squashfs)..."
# Ubuntu 24.04 may have layered squashfs files. Unpack in size order (base first) into EDIT_DIR.
SQUASHES=()
while IFS= read -r f; do SQUASHES+=("$f"); done < <(ls -1 "${ISO_EXTRACT}/casper/"*.squashfs 2>/dev/null | sort)
if [[ ${#SQUASHES[@]} -eq 0 ]]; then
  echo "Не найдено squashfs в ${ISO_EXTRACT}/casper/" >&2
  exit 2
fi

# If there's a single filesystem.squashfs, just unsquash it.
# If there are multiple layers (minimal.squashfs, minimal.standard.squashfs, minimal.standard.live.squashfs ...),
# unsquash base first then overlay others in order to get the live desktop content.
if [[ ${#SQUASHES[@]} -eq 1 ]]; then
  unsquashfs -d "${EDIT_DIR}" "${SQUASHES[0]}"
else
  echo "Обнаружены слои squashfs (${#SQUASHES[@]}). Распаковка по порядку..."
  # If present, honor layer list from .disk/casper-virtual-files (first = base, next = overlays).
  if [[ -f "${ISO_EXTRACT}/.disk/casper-virtual-files" ]]; then
    echo "Используем список слоёв из .disk/casper-virtual-files..."
    : > "${WORKDIR}/casper-layers.txt"
    while IFS= read -r line; do
      [[ -z "$line" || "$line" =~ ^# ]] && continue
      sq="${ISO_EXTRACT}/casper/${line}"
      [[ -f "$sq" ]] && echo "$sq" >> "${WORKDIR}/casper-layers.txt"
    done < "${ISO_EXTRACT}/.disk/casper-virtual-files"
    while IFS= read -r sq; do
      echo "  -> $(basename "$sq")"
      unsquashfs -f -d "${EDIT_DIR}" "$sq"
    done < "${WORKDIR}/casper-layers.txt"
  else
    # Heuristic: sort by name so minimal < minimal.standard < minimal.standard.live
    IFS=$'\n' SQUASHES_SORTED=($(printf '%s\n' "${SQUASHES[@]}" | sort -V)); unset IFS
    for sq in "${SQUASHES_SORTED[@]}"; do
      echo "  -> $(basename "$sq")"
      unsquashfs -f -d "${EDIT_DIR}" "$sq"
    done
  fi
fi

log "Подготовка chroot..."
# DNS
if [[ -f /etc/resolv.conf ]]; then
  mkdir -p "${EDIT_DIR}/run/systemd/resolve"
  cp -f /etc/resolv.conf "${EDIT_DIR}/etc/resolv.conf" || true
  cp -f /etc/resolv.conf "${EDIT_DIR}/run/systemd/resolve/stub-resolv.conf" || true
fi

mount --bind /dev "${EDIT_DIR}/dev"
mount --bind /dev/pts "${EDIT_DIR}/dev/pts"
mount --bind /proc "${EDIT_DIR}/proc"
mount --bind /sys "${EDIT_DIR}/sys"
mount --bind /run "${EDIT_DIR}/run"

# Prevent services from starting inside chroot
cat > "${EDIT_DIR}/usr/sbin/policy-rc.d" <<'POL'
#!/bin/sh
exit 101
POL
chmod +x "${EDIT_DIR}/usr/sbin/policy-rc.d"

# Copy config into chroot
mkdir -p "${EDIT_DIR}/tmp/lumaos-config"
cp -a "${CONFIG_DIR}/." "${EDIT_DIR}/tmp/lumaos-config/"
cp -a "${INSTALLER_DIR}/." "${EDIT_DIR}/tmp/lumaos-config/installer/"

# Generate PNG versions of vector branding assets
if [[ -f "${CONFIG_DIR}/branding/wallpaper.svg" ]]; then
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w 1920 -h 1080 "${CONFIG_DIR}/branding/wallpaper.svg" -o "${EDIT_DIR}/tmp/lumaos-config/branding/wallpaper.png"
  elif command -v convert >/dev/null 2>&1; then
    convert -background none -density 96 "${CONFIG_DIR}/branding/wallpaper.svg" -resize 1920x1080! "${EDIT_DIR}/tmp/lumaos-config/branding/wallpaper.png"
  fi
fi

log "Настройка системы внутри chroot (пакеты, бренд, язык, рабочий стол)..."
cat > "${EDIT_DIR}/tmp/lumaos-config/chroot-setup.sh" <<'CHROOT'
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C

OS_NAME="LumaOS"
OS_VERSION="1.0"
OS_ID="lumaos"
OS_PRETTY="LumaOS 1.0 (на базе Ubuntu 24.04 LTS)"

echo "[chroot] Обновление индексов пакетов..."
apt-get update

# Locale: Russian default, keep English available
echo "[chroot] Настройка локали (ru_RU)..."
apt-get install -y --no-install-recommends locales language-pack-ru language-pack-ru-base language-pack-gnome-ru language-pack-gnome-ru-base || true
sed -i 's/^# *ru_RU.UTF-8/ru_RU.UTF-8/' /etc/locale.gen || true
sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen || true
locale-gen ru_RU.UTF-8 en_US.UTF-8 || true
update-locale LANG=ru_RU.UTF-8 LANGUAGE=ru_RU:ru LC_TIME=ru_RU.UTF-8 || true

# Timezone default
ln -sf /usr/share/zoneinfo/Europe/Moscow /etc/localtime || true
echo "Europe/Moscow" > /etc/timezone || true

# Remove unwanted packages
if [[ -f /tmp/lumaos-config/packages/remove.txt ]]; then
  echo "[chroot] Удаление лишних пакетов..."
  # shellcheck disable=SC2046
  while IFS= read -r pkg; do
    [[ -z "$pkg" || "$pkg" =~ ^# ]] && continue
    apt-get purge -y "$pkg" 2>/dev/null || true
  done < /tmp/lumaos-config/packages/remove.txt
  apt-get autoremove -y || true
fi

# Install desired packages
if [[ -f /tmp/lumaos-config/packages/install.txt ]]; then
  echo "[chroot] Установка пакетов..."
  PKGS=()
  while IFS= read -r pkg; do
    [[ -z "$pkg" || "$pkg" =~ ^# ]] && continue
    PKGS+=("$pkg")
  done < /tmp/lumaos-config/packages/install.txt
  if [[ ${#PKGS[@]} -gt 0 ]]; then
    apt-get install -y --no-install-recommends "${PKGS[@]}" || apt-get install -y "${PKGS[@]}" || true
  fi
fi

# Branding: os-release / lsb-release / issue
echo "[chroot] Применение брендинга LumaOS..."
cat > /etc/os-release <<EOF
PRETTY_NAME="${OS_PRETTY}"
NAME="${OS_NAME}"
VERSION_ID="${OS_VERSION}"
VERSION="${OS_VERSION} (Noble)"
ID=${OS_ID}
ID_LIKE=ubuntu
HOME_URL="https://lumaos.local"
SUPPORT_URL="https://lumaos.local"
BUG_REPORT_URL="https://lumaos.local"
PRIVACY_POLICY_URL="https://lumaos.local"
UBUNTU_CODENAME=noble
LOGO=lumaos-logo
EOF

cat > /usr/lib/os-release <<EOF
PRETTY_NAME="${OS_PRETTY}"
NAME="${OS_NAME}"
VERSION_ID="${OS_VERSION}"
VERSION="${OS_VERSION} (Noble)"
ID=${OS_ID}
ID_LIKE=ubuntu
HOME_URL="https://lumaos.local"
SUPPORT_URL="https://lumaos.local"
BUG_REPORT_URL="https://lumaos.local"
PRIVACY_POLICY_URL="https://lumaos.local"
UBUNTU_CODENAME=noble
LOGO=lumaos-logo
EOF

if [[ -f /etc/lsb-release ]]; then
  cat > /etc/lsb-release <<EOF
DISTRIB_ID=${OS_NAME}
DISTRIB_RELEASE=${OS_VERSION}
DISTRIB_CODENAME=noble
DISTRIB_DESCRIPTION="${OS_PRETTY}"
EOF
fi

echo "${OS_PRETTY} \n \l" > /etc/issue
echo "${OS_PRETTY}" > /etc/issue.net

# Hostname for live
echo "${OS_ID}" > /etc/hostname || true

# Install LumaOS logo/wallpaper assets
echo "[chroot] Установка обоев и логотипов..."
mkdir -p /usr/share/backgrounds/lumaos /usr/share/pixmaps /usr/share/icons/hicolor/scalable/apps
if [[ -f /tmp/lumaos-config/branding/wallpaper.png ]]; then
  cp -f /tmp/lumaos-config/branding/wallpaper.png /usr/share/backgrounds/lumaos/lumaos-wallpaper.png
fi
if [[ -f /tmp/lumaos-config/branding/logo.svg ]]; then
  cp -f /tmp/lumaos-config/branding/logo.svg /usr/share/icons/hicolor/scalable/apps/lumaos-logo.svg
  cp -f /tmp/lumaos-config/branding/logo.svg /usr/share/pixmaps/lumaos-logo.svg
fi

# Set wallpaper in common GNOME locations (best-effort)
if [[ -f /usr/share/backgrounds/lumaos/lumaos-wallpaper.png ]]; then
  mkdir -p /usr/share/backgrounds
  cp -f /usr/share/backgrounds/lumaos/lumaos-wallpaper.png /usr/share/backgrounds/warty-final-ubuntu.png 2>/dev/null || true
fi

# dconf defaults (dock, theme, favorites, locale, background)
echo "[chroot] Применение настроек GNOME/dconf..."
mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
cat > /etc/dconf/profile/user <<'PROF'
user-db:user
system-db:local
PROF

cp -f /tmp/lumaos-config/dconf/00-lumaos-defaults.conf /etc/dconf/db/local.d/00-lumaos-defaults
if command -v dconf >/dev/null 2>&1; then
  dconf update || true
fi

# Desktop overrides (rename apps in menus / hide some)
if compgen -G "/tmp/lumaos-config/desktop-overrides/*.desktop" > /dev/null; then
  echo "[chroot] Применение переименований приложений..."
  mkdir -p /usr/local/share/applications
  cp -f /tmp/lumaos-config/desktop-overrides/*.desktop /usr/local/share/applications/
fi

# Default skel (Desktop shortcuts, etc.)
echo "[chroot] Настройка профиля по умолчанию..."
mkdir -p /etc/skel/Desktop /usr/share/lumaos
if [[ -d /tmp/lumaos-config/skel ]]; then
  cp -a /tmp/lumaos-config/skel/. /etc/skel/ || true
  cp -f /tmp/lumaos-config/skel/about.html /usr/share/lumaos/about.html || true
fi

# Keep the standard Desktop folder name (live user). The Russian UI handles labels.
mkdir -p /etc/xdg
if [[ -f /etc/xdg/user-dirs.defaults ]]; then
  sed -i 's/^DESKTOP=.*/DESKTOP=Desktop/' /etc/xdg/user-dirs.defaults || true
fi

# Installer branding (Ubiquity legacy / gtk installer resources) - best effort
echo "[chroot] Настройка брендинга установщика (best-effort)..."
# Ubiquity slideshow
if [[ -d /usr/share/ubiquity-slideshow ]]; then
  mkdir -p /usr/share/ubiquity-slideshow/slides
  if compgen -G "/tmp/lumaos-config/installer/slides/*" > /dev/null; then
    cp -f /tmp/lumaos-config/installer/slides/* /usr/share/ubiquity-slideshow/slides/ 2>/dev/null || true
  fi
fi
# Replace ubuntu logo references where safe
for f in /usr/share/ubiquity/pixmaps/ubuntu_installed.png /usr/share/pixmaps/ubuntu-logo.png; do
  if [[ -f "$f" && -f /usr/share/pixmaps/lumaos-logo.svg ]]; then
    cp -f /usr/share/pixmaps/lumaos-logo.svg "$f" 2>/dev/null || true
  fi
done

# Plymouth theme text (best-effort)
if [[ -f /usr/share/plymouth/themes/ubuntu-text/ubuntu-text.plymouth.in ]]; then
  sed -i 's/Ubuntu/LumaOS/g' /usr/share/plymouth/themes/ubuntu-text/ubuntu-text.plymouth.in 2>/dev/null || true
fi

# Default keyboard/layout hints for installer/live
mkdir -p /etc/default
cat > /etc/default/keyboard <<'KBD'
XKBMODEL="pc105"
XKBLAYOUT="us,ru"
XKBVARIANT=","
XKBOPTIONS="grp:alt_shift_toggle"
BACKSPACE="guess"
KBD

# Make sure casper uses Russian locale by default on boot (we also patch grub later)
mkdir -p /etc/casper.conf.d 2>/dev/null || true

# Clean
echo "[chroot] Очистка..."
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*
rm -f /usr/sbin/policy-rc.d
# remove our config copy
rm -rf /tmp/lumaos-config
history -c || true
CHROOT
chmod +x "${EDIT_DIR}/tmp/lumaos-config/chroot-setup.sh"

chroot "${EDIT_DIR}" /bin/bash /tmp/lumaos-config/chroot-setup.sh

log "Размонтирование chroot..."
cleanup_mounts
rm -f "${EDIT_DIR}/usr/sbin/policy-rc.d" || true

log "Обновление манифестов и размера файловой системы..."
# Recreate manifest
chroot_mount_for_manifest() {
  mount --bind /proc "${EDIT_DIR}/proc"
  mount --bind /sys "${EDIT_DIR}/sys"
  mount --bind /dev "${EDIT_DIR}/dev"
}
chroot_umount_for_manifest() {
  umount -lf "${EDIT_DIR}/dev" 2>/dev/null || true
  umount -lf "${EDIT_DIR}/sys" 2>/dev/null || true
  umount -lf "${EDIT_DIR}/proc" 2>/dev/null || true
}
chroot_mount_for_manifest
chroot "${EDIT_DIR}" dpkg-query -W --showformat='${Package} ${Version}\n' > "${ISO_EXTRACT}/casper/filesystem.manifest" || true
cp -f "${ISO_EXTRACT}/casper/filesystem.manifest" "${ISO_EXTRACT}/casper/filesystem.manifest-desktop" || true
# remove ubiquity/casper from manifest-remove if present (best-effort)
chroot_umount_for_manifest

printf $(du -sx --block-size=1 "${EDIT_DIR}" | cut -f1) > "${ISO_EXTRACT}/casper/filesystem.size"

log "Пересборка squashfs..."
rm -f "${ISO_EXTRACT}/casper/"*.squashfs
mksquashfs "${EDIT_DIR}" "${ISO_EXTRACT}/casper/filesystem.squashfs" \
  -noappend -e boot -comp xz -Xbcj x86 -b 1M

# Update checksums for casper files
(
  cd "${ISO_EXTRACT}"
  find . -type f \( -name 'filesystem.squashfs' -o -name 'filesystem.size' -o -name 'filesystem.manifest' \) -print0 \
    | sort -z | xargs -0 sha256sum > /tmp/casper.sha256
  # merge/update sha256sum.txt
  if [[ -f SHA256SUMS ]]; then
    grep -v "casper/filesystem" SHA256SUMS > /tmp/SHA256SUMS.keep || true
    cat /tmp/SHA256SUMS.keep /tmp/casper.sha256 > SHA256SUMS
  fi
  if [[ -f sha256sum.txt ]]; then
    grep -v "casper/filesystem" sha256sum.txt > /tmp/sha.keep || true
    cat /tmp/sha.keep /tmp/casper.sha256 > sha256sum.txt
  fi
)

log "Обновление конфигурации загрузчика (GRUB/isolinux)..."
# Set default boot language to Russian for live session (Ubuntu casper uses locale=)
# GRUB (Ubuntu 24.04 uses grub.cfg / boot/grub/grub.cfg)
for grubcfg in "${ISO_EXTRACT}/boot/grub/grub.cfg" "${ISO_EXTRACT}/boot/grub/loopback.cfg"; do
  if [[ -f "$grubcfg" ]]; then
    sed -i 's/---/locale=ru_RU.UTF-8 console-setup\/layoutcode=ru ---/g' "$grubcfg" || true
    sed -i 's/set timeout=.*/set timeout=10/' "$grubcfg" || true
    sed -i 's/Ubuntu/LumaOS/g' "$grubcfg" || true
    sed -i 's/Try or Install Ubuntu/Try or Install LumaOS/g' "$grubcfg" || true
  fi
done

# isolinux/txt.cfg (legacy BIOS menus) if present
for cfg in "${ISO_EXTRACT}/isolinux/txt.cfg" "${ISO_EXTRACT}/isolinux/isolinux.cfg"; do
  if [[ -f "$cfg" ]]; then
    sed -i 's/Ubuntu/LumaOS/g' "$cfg" || true
    sed -i 's/---/locale=ru_RU.UTF-8 console-setup\/layoutcode=ru ---/g' "$cfg" || true
  fi
done

# disk info
echo "${OS_PRETTY} - amd64 $(date +%Y%m%d)" > "${ISO_EXTRACT}/.disk/info" 2>/dev/null || true
echo "${OS_NAME}" > "${ISO_EXTRACT}/.disk/release_notes_url" 2>/dev/null || true

# Update README.diskdefines if present
if [[ -f "${ISO_EXTRACT}/README.diskdefines" ]]; then
  sed -i "s/^#define DISKNAME.*/#define DISKNAME  ${OS_PRETTY}/" "${ISO_EXTRACT}/README.diskdefines" || true
fi

log "Сборка ISO..."
# Detect boot images from the source layout
MBR_IMG=""
EFI_IMG=""
if [[ -f "${ISO_EXTRACT}/boot/grub/i386-pc/eltorito.img" ]]; then
  MBR_IMG="boot/grub/i386-pc/eltorito.img"
fi
if [[ -f "${ISO_EXTRACT}/boot/grub/efi.img" ]]; then
  EFI_IMG="boot/grub/efi.img"
elif [[ -f "${ISO_EXTRACT}/EFI/boot/bootx64.efi" ]]; then
  # create efi.img if missing
  EFI_IMG="boot/grub/efi.img"
  mkdir -p "${ISO_EXTRACT}/boot/grub"
  dd if=/dev/zero of="${ISO_EXTRACT}/${EFI_IMG}" bs=1M count=20
  mkfs.vfat "${ISO_EXTRACT}/${EFI_IMG}"
  mmd -i "${ISO_EXTRACT}/${EFI_IMG}" ::/EFI ::/EFI/boot
  mcopy -i "${ISO_EXTRACT}/${EFI_IMG}" "${ISO_EXTRACT}/EFI/boot/bootx64.efi" ::/EFI/boot/
  if [[ -f "${ISO_EXTRACT}/EFI/boot/grubx64.efi" ]]; then
    mcopy -i "${ISO_EXTRACT}/${EFI_IMG}" "${ISO_EXTRACT}/EFI/boot/grubx64.efi" ::/EFI/boot/
  fi
fi

XORRISO_ARGS=(
  -as mkisofs
  -r -V "${ISO_LABEL}"
  -J -joliet-long -l
  -iso-level 3
  -partition_offset 16
)

if [[ -n "${MBR_IMG}" && -f "${ISO_EXTRACT}/${MBR_IMG}" ]]; then
  XORRISO_ARGS+=(
    --grub2-mbr "${ISO_EXTRACT}/${MBR_IMG}"
    -c boot.catalog
    -b "${MBR_IMG}"
    -no-emul-boot -boot-load-size 4 -boot-info-table
  )
fi

if [[ -n "${EFI_IMG}" && -f "${ISO_EXTRACT}/${EFI_IMG}" ]]; then
  XORRISO_ARGS+=(
    -eltorito-alt-boot
    -e "${EFI_IMG}"
    -no-emul-boot -isohybrid-gpt-basdat
  )
fi

mkdir -p "${OUT_DIR}"
xorriso "${XORRISO_ARGS[@]}" -o "${OUT_DIR}/${ISO_NAME}" "${ISO_EXTRACT}"

(
  cd "${OUT_DIR}"
  sha256sum "${ISO_NAME}" > "${ISO_NAME}.sha256"
)

log "Готово!"
echo "ISO: ${OUT_DIR}/${ISO_NAME}"
echo "SHA256: ${OUT_DIR}/${ISO_NAME}.sha256"
echo ""
echo "Запишите ISO на флешку (Rufus / dd) и установите LumaOS."
