#!/usr/bin/env bash
# install-sapos/calamares/guiones/grub-efi.sh ROOT — en una máquina con EFI (todas las Mac de sapOS), el paquete
# grub-efi-amd64 en vez de grub-pc, del pool de la ISO: así una actualización de GRUB o del kernel reinstala y
# rehace lo que toca. Sin EFI (un PC con BIOS) se queda grub-pc.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
if [ ! -d /sys/firmware/efi ]; then dice "arranque BIOS: se queda grub-pc"; exit 0; fi
if en_destino dpkg-query -W -f='${Status}' grub-efi-amd64 2>/dev/null | grep -q 'install ok installed'; then
  dice "grub-efi-amd64 ya estaba"; exit 0
fi
medio_poner
trap medio_quitar EXIT
instalar_del_medio grub-efi-amd64 grub-efi-amd64-bin
