#!/usr/bin/env bash
# install-sapos/macbook/prueba-hfs-usb.sh — prueba, sin tocar el disco de la Mac, que el nombre «sapOS» sale con ⌥ desde
# una partición HFS+ bendecida y que de ahí arranca el sapOS instalado (plan del 11-11-2026, paso 1).
#
# Se corre EN la MacBook ya instalada, como el usuario (pide sudo), con una memoria USB chica que se BORRA entera:
#
#   bash prueba-hfs-usb.sh sdX              arma la memoria
#   bash prueba-hfs-usb.sh --deshacer sdX   la deja vacía (sin particiones)
#
# La memoria lleva una partición HFS+ de 64 MiB, «sapOS», sin journal, con tipo GPT Apple HFS+ (AF00):
#   /System/Library/CoreServices/boot.efi   GRUB standalone (grub-mkstandalone) con un menú de dos entradas, 10 s:
#                                             1. chainloader al grubx64.efi de la ESP interna (por su UUID): el plan
#                                             2. configfile del grub.cfg de la ESP interna: el plan B
#   …/CoreServices/.disk_label, _2x          el nombre (etiqueta-disco.py), tipo «tbxj» y creador «chrp» como en la ISO
#   …/CoreServices/SystemVersion.plist       como la vista HFS+ de la ISO (imagen/construir.sh)
#   /.VolumeIcon.icns                        el ícono (icono-disco.sh --solo-icns), si está la imagen
# y la bendición de grub-macbless --x86 (las palabras 0, 1 y 5 del finderInfo del volumen), que aquí se revisa.
#
# Qué mirar después: apagar, encender con ⌥. Tiene que salir un disco «sapOS» (además del interno «EFI Boot»).
# Escogerlo: el menú de GRUB de la memoria; la entrada 1 y después (otra vez) la 2 tienen que llegar al GRUB del
# disco interno y arrancar sapOS. Lo que salga en pantalla, una foto.
#
# Hipótesis hasta esa prueba: que la Mac de 2008 cargue el standalone, que lea .disk_label de esta partición, que el
# chainloader de un grubx64.efi funcione en su EFI, y que el tipo y creador de las etiquetas se pongan por el xattr
# osx.com.apple.FinderInfo del driver hfsplus de Linux.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
SAPOS="$(cd "$AQUI/.." && pwd)"          # install-sapos/
NOMBRE="sapOS"
falla() { printf '✗ %s\n' "$*" >&2; exit 1; }
paso() { printf '\n▸ %s\n' "$*"; }

DESHACER=0
[ "${1:-}" = --deshacer ] && { DESHACER=1; shift; }
DEV="${1:-}"; DEV="${DEV#/dev/}"
[ -n "$DEV" ] || falla "uso: bash $0 [--deshacer] sdX   (la memoria USB; lsblk -d -o NAME,TRAN,RM,SIZE,MODEL la muestra)"
[ "$(id -u)" != 0 ] || falla "córrelo como tu usuario, sin sudo: bash $0 $DEV"

# ── los chequeos: que sea una memoria USB extraíble y no el disco de la Mac ──────────────────────────────────────
paso "La memoria: /dev/$DEV"
[ -b "/dev/$DEV" ] && [ -d "/sys/block/$DEV" ] || falla "/dev/$DEV no es un disco entero (sdb, no sdb1)"
[ "$(lsblk -dno TRAN "/dev/$DEV")" = usb ] || falla "/dev/$DEV no está conectado por USB"
[ "$(cat "/sys/block/$DEV/removable")" = 1 ] || falla "/dev/$DEV no es extraíble: no parece una memoria"
TAM=$(( $(cat "/sys/block/$DEV/size") * 512 ))
[ "$TAM" -le $(( 64 * 1024 * 1024 * 1024 )) ] || falla "/dev/$DEV tiene más de 64 GB: usa una memoria chica"
for m in / /boot /boot/efi; do
  PADRE="$(lsblk -no PKNAME "$(findmnt -no SOURCE "$m" 2>/dev/null)" 2>/dev/null || true)"
  [ "$PADRE" != "$DEV" ] || falla "/dev/$DEV tiene $m montado: es el disco del sistema"
done
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "/dev/$DEV"
echo "  $(lsblk -dno MODEL "/dev/$DEV" | xargs) — $(( TAM / 1000000 )) MB"
read -r -p "  TODO lo de esta memoria se borra. Escribe $DEV para seguir: " OK </dev/tty
[ "$OK" = "$DEV" ] || falla "no escribiste $DEV: no se tocó nada"

sudo -v
for p in $(lsblk -nlo NAME "/dev/$DEV" | tail -n +2); do sudo umount "/dev/$p" 2>/dev/null || true; done

if [ "$DESHACER" = 1 ]; then
  sudo sgdisk -Z "/dev/$DEV" >/dev/null
  echo "✓ /dev/$DEV quedó sin particiones"
  exit 0
fi

# ── lo que hace falta ────────────────────────────────────────────────────────────────────────────────────────────
paso "Los programas (hfsprogs, grub-efi-amd64-bin, gdisk)"
FALTAN=()
command -v mkfs.hfsplus >/dev/null || FALTAN+=(hfsprogs)
[ -d /usr/lib/grub/x86_64-efi ] || FALTAN+=(grub-efi-amd64-bin)
command -v sgdisk >/dev/null || FALTAN+=(gdisk)
command -v setfattr >/dev/null || FALTAN+=(attr)
if [ ${#FALTAN[@]} -gt 0 ]; then sudo apt-get install -y "${FALTAN[@]}"; else echo "  ya estaban"; fi
command -v grub-mkstandalone >/dev/null && command -v grub-macbless >/dev/null || falla "faltan grub-mkstandalone o grub-macbless (grub-common)"

# ── la ESP interna: adónde salta el trampolín ────────────────────────────────────────────────────────────────────
paso "La EFI del disco de la Mac"
ESP_UUID="$(findmnt -no UUID /boot/efi)" || true
[ -n "$ESP_UUID" ] || falla "/boot/efi no está montada: no sé cuál es la EFI del sistema"
CARGADOR="$(cd /boot/efi && ls EFI/*/grubx64.efi 2>/dev/null | grep -iv '^EFI/boot/' | head -1 || true)"
[ -n "$CARGADOR" ] || falla "no encuentro EFI/<distro>/grubx64.efi en /boot/efi"
CFG_ESP="$(dirname "$CARGADOR")/grub.cfg"
[ -f "/boot/efi/$CFG_ESP" ] || falla "no está /boot/efi/$CFG_ESP"
echo "  UUID $ESP_UUID: /$CARGADOR y /$CFG_ESP"

# ── el trampolín ─────────────────────────────────────────────────────────────────────────────────────────────────
paso "boot.efi (GRUB standalone)"
T="$(mktemp -d)"; trap 'sudo umount "$T/hfs" 2>/dev/null || true; rm -rf "$T"' EXIT
cat > "$T/grub.cfg" <<EOF
# prueba-hfs-usb.sh: el trampolín de la partición HFS+ «$NOMBRE» a la EFI del disco de la Mac
insmod part_gpt
insmod fat
insmod chain
set timeout=10
set default=0
search --no-floppy --fs-uuid --set=esp $ESP_UUID
menuentry "1. $NOMBRE (chainloader /$CARGADOR)" {
  chainloader (\$esp)/$CARGADOR
  boot
}
menuentry "2. $NOMBRE (configfile /$CFG_ESP)" {
  set root=\$esp
  set prefix=(\$esp)/$(dirname "$CARGADOR")
  configfile (\$esp)/$CFG_ESP
}
EOF
grub-mkstandalone -O x86_64-efi -o "$T/boot.efi" "boot/grub/grub.cfg=$T/grub.cfg"
echo "  $(du -h "$T/boot.efi" | cut -f1)"

# ── la partición ─────────────────────────────────────────────────────────────────────────────────────────────────
paso "La partición HFS+ «$NOMBRE» (64 MiB, AF00)"
sudo sgdisk -Z "/dev/$DEV" >/dev/null
sudo sgdisk -n 1:0:+64M -t 1:AF00 -c "1:$NOMBRE" "/dev/$DEV" >/dev/null
sudo partprobe "/dev/$DEV" 2>/dev/null || true; sudo udevadm settle
PART="$(lsblk -nlo NAME "/dev/$DEV" | sed -n 2p)"
[ -n "$PART" ] && [ -b "/dev/$PART" ] || falla "no apareció la partición nueva en /dev/$DEV"
sudo mkfs.hfsplus -v "$NOMBRE" "/dev/$PART" >/dev/null
mkdir -p "$T/hfs"
sudo mount -t hfsplus "/dev/$PART" "$T/hfs"
grep -q " $T/hfs hfsplus rw" /proc/mounts || falla "la HFS+ no se montó para escribir (¿quedó con journal?)"

paso "Lo de adentro"
CS="$T/hfs/System/Library/CoreServices"
sudo install -d "$CS"
sudo install -m 644 "$T/boot.efi" "$CS/boot.efi"
python3 -I "$SAPOS/etiqueta-disco.py" "$NOMBRE" "$T"
sudo install -m 644 "$T/.disk_label" "$T/.disk_label_2x" "$CS/"
printf '%s' "$NOMBRE" | sudo tee "$CS/.disk_label.contentDetails" >/dev/null
sudo tee "$CS/SystemVersion.plist" >/dev/null <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>ProductBuildVersion</key>
	<string></string>
	<key>ProductName</key>
	<string>sapOS</string>
	<key>ProductVersion</key>
	<string></string>
</dict>
</plist>
PLIST
sudo touch "$T/hfs/mach_kernel"
# Tipo «tbxj» y creador «chrp» en las etiquetas, como la ISO (xorriso set_hfs_crtp): los 32 bytes de FinderInfo.
FI="0x$(printf 'tbxjchrp' | od -An -tx1 | tr -d ' \n')$(printf '0%.0s' $(seq 48))"
for e in .disk_label .disk_label_2x; do
  sudo setfattr -n osx.com.apple.FinderInfo -v "$FI" "$CS/$e" 2>/dev/null \
    || echo "  ⚠ no se pudo poner tipo y creador a $e (hipótesis: el firmware lo lee igual)"
done
IMAGEN=""
for i in "$HOME/.local/share/mint-macos/arranque/icono-disco.png" "$SAPOS/icono-disco.png"; do [ -f "$i" ] && { IMAGEN="$i"; break; }; done
if [ -n "$IMAGEN" ]; then
  bash "$SAPOS/icono-disco.sh" --solo-icns "$IMAGEN" "$T/VolumeIcon.icns" >/dev/null
  sudo install -m 644 "$T/VolumeIcon.icns" "$T/hfs/.VolumeIcon.icns"
  echo "  el ícono, de $IMAGEN"
else
  echo "  ⚠ sin icono-disco.png: el disco sale con el ícono genérico (el nombre es lo que se prueba)"
fi

paso "La bendición (grub-macbless --x86)"
sudo grub-macbless --x86 "$CS/boot.efi"
# Los CNID (en hfsplus, el número de inodo) de la carpeta y de boot.efi, por si hay que escribir la bendición a mano.
CS_ID="$(stat -c %i "$CS")"; EFI_ID="$(stat -c %i "$CS/boot.efi")"
sync
sudo umount "$T/hfs"
# El finderInfo del encabezado del volumen (offset 1024 + 80) y de su copia (1024 antes del final de la partición):
# [0] carpeta, [1] boot.efi, [5] carpeta.
FINAL=$(( $(sudo blockdev --getsize64 "/dev/$PART") - 1024 ))
palabras() { sudo dd if="/dev/$PART" bs=1 skip=$(( $1 + 80 )) count=32 status=none | od -An -tu4 --endian=big; }
bendecido() { local w; read -r -a w <<<"$(palabras "$1")"; [ "${w[0]}" = "$CS_ID" ] && [ "${w[1]}" = "$EFI_ID" ] && [ "${w[5]}" = "$CS_ID" ]; }
echo "  CNID: CoreServices $CS_ID, boot.efi $EFI_ID"
echo "  finderInfo: $(palabras 1024 | xargs)"
if ! bendecido 1024 || ! bendecido "$FINAL"; then
  # Hipótesis: el driver hfsplus vuelve a escribir el encabezado al desmontar y se lleva la bendición. Se escribe
  # a mano, como bendecir-hfs.py en la ISO: las palabras 0, 1 y 5, en big-endian, en los dos encabezados.
  echo "  la bendición no quedó al desmontar: la escribo en el encabezado"
  be32() { printf '%08x' "$1" | sed 's/../\\x&/g'; }
  for base in 1024 "$FINAL"; do
    for par in "0 $CS_ID" "1 $EFI_ID" "5 $CS_ID"; do
      set -- $par
      printf "$(be32 "$2")" | sudo dd of="/dev/$PART" bs=1 seek=$(( base + 80 + 4 * $1 )) conv=notrunc status=none
    done
  done
  sync
  echo "  finderInfo: $(palabras 1024 | xargs)"
fi
bendecido 1024 && bendecido "$FINAL" \
  || falla "la bendición no quedó como en la Mac ([0] carpeta $CS_ID, [1] boot.efi $EFI_ID, [5] = [0]), ni a mano"
sudo fsck.hfsplus -n "/dev/$PART" >/dev/null 2>&1 && echo "  fsck.hfsplus: bien" || echo "  ⚠ fsck.hfsplus se quejó (sudo fsck.hfsplus -n /dev/$PART)"

echo
echo "✓ Lista. Apaga, enciende con ⌥ y busca el disco «$NOMBRE»; en su menú prueba la 1 y, en otro arranque, la 2."
echo "  Para borrarla: bash $0 --deshacer $DEV"
