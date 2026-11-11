#!/usr/bin/env bash
# install-sapos/imagen/armar-pool.sh SALIDA — corre DENTRO del chroot de la imagen, al final (lo llama construir.sh).
# Baja a SALIDA/pool los .deb del pool de sapOS de la ISO (/sapos), para instalar sin internet (José, 11-11-2026:
# «Incluye todos los debs que necesita para correr y los drivers. Pero estos solo se instalan los necesarios»):
#
#   - lo que drivers-mac.sh y grub-efi.sh pueden instalar y le falta al sistema (este mismo chroot es el que se
#     copia al disco): bcmwl-kernel-source (con dkms, headers y gcc), mbpfan y grub-efi-amd64. «--download-only»
#     calcula contra lo instalado: baja justo eso, con sus dependencias, en las versiones que casan con el resto
#     (el pool de la ISO de Mint es de la imagen original y puede quedarse atrás);
#   - los .deb de sapOS que ya están instalados, para reinstalarlos sin red.
#
# El índice (Packages, Release) lo arma construir.sh fuera del chroot. Lo que se instala de verdad en cada máquina lo
# decide drivers-mac.sh al instalar, según el equipo.
set -euo pipefail
SALIDA="${1:?uso: armar-pool.sh SALIDA}"
mkdir -p "$SALIDA/pool"

# Lo que puede hacer falta en alguna máquina (DISENO-INSTALADOR.md, 4). Para sumar uno, va aquí y en drivers-mac.sh.
DRIVERS=(bcmwl-kernel-source mbpfan grub-efi-amd64 grub-efi-amd64-bin)

echo "▸ (chroot) el pool de sapOS: ${DRIVERS[*]}"
apt-get -o Dir::Cache::archives="$SALIDA/pool" install -y --download-only --no-install-recommends "${DRIVERS[@]}"
rm -rf -- "${SALIDA:?}/pool/partial" "$SALIDA/pool/lock"

echo "▸ (chroot) los .deb de sapOS"
mapfile -t PROPIOS < <(dpkg-query -W -f='${Package} ${Status}\n' 'mint-macos-*' sapos 2>/dev/null | awk '$4 == "installed" {print $1}')
if [ ${#PROPIOS[@]} -gt 0 ]; then
  (cd "$SALIDA/pool" && apt-get download "${PROPIOS[@]}")
fi
echo "  $(find "$SALIDA/pool" -name '*.deb' | wc -l) .deb, $(du -sh "$SALIDA/pool" | cut -f1)"
