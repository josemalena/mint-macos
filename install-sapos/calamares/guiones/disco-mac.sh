#!/usr/bin/env bash
# install-sapos/calamares/guiones/disco-mac.sh ROOT — el ícono del disco en el Startup Manager de la Mac (⌥ al
# encender): .VolumeIcon.icns en la raíz de la EFI del destino. El firmware lo lee en cualquier sistema de
# archivos (verificado en la MacBook5,1, 10-11-2026). El nombre (.disk_label) NO va: solo se lee en un HFS+
# bendecido y la EFI es FAT, donde la Mac pone «EFI Boot» (hallazgo del 11-11-2026, ver DISENO-INSTALADOR.md).
# El .icns lo armó construir.sh al hacer la imagen (en la pública, sin la manzana). En un PC no hace nada.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
[ "$(equipo tipo)" = mac ] || { dice "no es una Mac: sin ícono del disco"; exit 0; }
ICNS=/usr/share/sapos-instalador/VolumeIcon.icns
EFI="$ROOT/boot/efi"
[ -f "$ICNS" ] || { dice "⚠ la imagen no trae $ICNS: el disco sale con el ícono genérico"; exit 0; }
mountpoint -q "$EFI" || { dice "⚠ la EFI no está montada en $EFI"; exit 0; }
cp "$ICNS" "$EFI/.VolumeIcon.icns"
dice "el ícono del disco, en la EFI"
