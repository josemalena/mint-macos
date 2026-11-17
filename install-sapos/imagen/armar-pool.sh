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
# b43-fwcutter y firmware-b43-installer: el Wi-Fi de la BCM4322 y la BCM4331 con b43 (José, 16-11-2026: b43 siempre en
# esos chips, por AirDrop). El firmware de Broadcom no viene: firmware-b43-installer lo baja al instalar, o la personal
# lo trae en /sapos/b43-firmware (construir.sh).
DRIVERS=(bcmwl-kernel-source mbpfan grub-efi-amd64 grub-efi-amd64-bin b43-fwcutter firmware-b43-installer)

echo "▸ (chroot) el pool de sapOS: ${DRIVERS[*]}"
apt-get -o Dir::Cache::archives="$SALIDA/pool" install -y --download-only --no-install-recommends "${DRIVERS[@]}"
rm -rf -- "${SALIDA:?}/pool/partial" "$SALIDA/pool/lock"

echo "▸ (chroot) los .deb de sapOS"
mapfile -t PROPIOS < <(dpkg-query -W -f='${Package} ${Status}\n' 'mint-macos-*' sapos 'sapos-omdrop*' 2>/dev/null | awk '$4 == "installed" {print $1}')
# Y nuestros Muffin, xfwm4 y xfdesktop (tema/muffin, tema/xfwm4, tema/xfdesktop), si en-chroot.sh los puso con hold.
mapfile -t -O "${#PROPIOS[@]}" PROPIOS < <(apt-mark showhold \
  | grep -E '^(muffin|libmuffin0|muffin-common|gir1\.2-meta-muffin-0\.0|xfwm4|xfdesktop4|xfdesktop4-data)$' || true)
# Con DEBS (construir.sh) la fuente local ya se quitó y el repo de la casa puede no tenerlos: se copian los mismos
# .deb que se instalaron. Sin DEBS se bajan del repo.
LOCALES=/tmp/mint-macos/debs-locales
if [ ${#PROPIOS[@]} -gt 0 ]; then
  if [ -d "$LOCALES" ]; then
    for p in "${PROPIOS[@]}"; do
      v=$(dpkg-query -W -f='${Version}' "$p")
      f=$(ls "$LOCALES/${p}_${v//:/%3a}"_*.deb 2>/dev/null | head -n1 || true)
      [ -n "$f" ] || { echo "✗ $p $v no está en $LOCALES"; exit 1; }
      cp "$f" "$SALIDA/pool/"
    done
  else
    (cd "$SALIDA/pool" && apt-get download "${PROPIOS[@]}")
  fi
fi
# sapos-b43-dkms no está instalado en la imagen (solo va donde hay una BCM4322 o BCM4331): de los .deb locales si
# los hay, si no del repo de la casa. Sin él, drivers-mac.sh se queda con wl en esos chips.
B43=$(ls "$LOCALES"/sapos-b43-dkms_*.deb 2>/dev/null | sort -V | tail -1 || true)
if [ -n "$B43" ]; then cp "$B43" "$SALIDA/pool/"
elif ! (cd "$SALIDA/pool" && apt-get download sapos-b43-dkms 2>/dev/null); then
  echo "  ⚠ sin sapos-b43-dkms: la BCM4322 y la BCM4331 se quedan con wl"
fi
echo "  $(find "$SALIDA/pool" -name '*.deb' | wc -l) .deb, $(du -sh "$SALIDA/pool" | cut -f1)"
