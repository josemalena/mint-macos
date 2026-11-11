#!/usr/bin/env bash
# install-sapos/calamares/guiones/quitar-vivo.sh ROOT — lo que solo sirve en la memoria, fuera del disco instalado,
# antes de que Calamares rehaga el initramfs (casper no debe quedar en él):
#   - el instalador (calamares, sapos-instalador) y la sesión en vivo (casper);
#   - lo de la lista de Mint para el vivo (casper/filesystem.manifest-remove) que no sea idioma ni arranque:
#     Ubiquity, boot-repair, mint-live-session y compañía. GRUB y shim NO: los necesita el disco instalado
#     (grub-efi.sh) y la lista de Mint los trae porque Ubiquity escoge cuál poner.
# Con --autoremove: las dependencias de Calamares (Qt5, kpmcore…) se van con él.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
QUITAR=(calamares sapos-instalador casper)
LISTA=/cdrom/casper/filesystem.manifest-remove
if [ -r "$LISTA" ]; then
  while read -r p; do
    p="${p%%:*}"
    case "$p" in
      grub*|shim*|mokutil|efibootmgr) ;;
      language-pack-*|hunspell-*|hyphen-*|mythes-*|firefox-locale-*|thunderbird-locale-*|libreoffice-*|w[a-z]*) ;;
      *) QUITAR+=("$p") ;;
    esac
  done < "$LISTA"
fi
INSTALADOS=()
for p in "${QUITAR[@]}"; do
  if en_destino dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then INSTALADOS+=("$p"); fi
done
if [ ${#INSTALADOS[@]} -eq 0 ]; then dice "nada del vivo que quitar"; exit 0; fi
dice "quita del disco instalado: ${INSTALADOS[*]}"
en_destino apt-get purge -y --autoremove "${INSTALADOS[@]}"
dice "lo del vivo: fuera"
