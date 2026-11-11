#!/usr/bin/env bash
# install-sapos/calamares/guiones/preparar-destino.sh ROOT — el kernel de la ISO en /boot del destino (el squashfs
# de Mint no lo trae) y la ISO montada en ROOT/media/cdrom, con sus pools. Lo mismo que hace Ubuntu en
# before_bootloader_mkdirs_context.conf. El umount de Calamares la desmonta al final.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
K="$ROOT/boot/vmlinuz-$(uname -r)"
if [ ! -e "$K" ]; then cp /cdrom/casper/vmlinuz "$K"; dice "kernel: $(basename "$K")"; fi
mkdir -p "$ROOT/media/cdrom"
mountpoint -q "$ROOT/media/cdrom" || mount --bind /cdrom "$ROOT/media/cdrom"
dice "la ISO, en /media/cdrom del destino"
