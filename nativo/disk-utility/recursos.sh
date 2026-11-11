#!/usr/bin/env bash
# Los glifos de la barra de Disk Utility (First Aid, Partition, Erase, Restore, Mount, Info y la barra lateral) en
# ~/.local/share/mint-macos/disk-utility, de donde los lee mac-disk-utility. Son arte de Apple: salen de la exportación de los
# nib de Disk Utility 10.15.8 (herramientas/visor-nib, que los saca del disco de la Mac) y nunca van al repo.
# Sin ellos, la barra usa los íconos simbólicos del tema.
#   disk-utility/recursos.sh           los copia
#   disk-utility/recursos.sh --quitar  los quita
set -euo pipefail
DESTINO="${XDG_DATA_HOME:-$HOME/.local/share}/mint-macos/disk-utility"
ORIGEN="${DISK_UTILITY_IMAGENES:-$HOME/.local/share/mint-macos/visor-nib/catalina/Disk Utility.app/imagenes}"
if [ "${1:-}" = "--quitar" ]; then
  rm -rf "${DESTINO:?}"
  echo "glifos quitados: la barra vuelve a los íconos del tema"
  exit 0
fi
[ -d "$ORIGEN" ] || { echo "✗ no está la exportación de los nib ($ORIGEN): corre herramientas/visor-nib/exportar-lote.py" >&2; exit 1; }
mkdir -p "$DESTINO"
for n in firstaid partition erase restore mountUnmount info sidebar; do
  for e in 1x 2x; do
    install -m 644 "$ORIGEN/${n}_enabled@$e.png" "$DESTINO/"
  done
done
echo "glifos de Disk Utility en $DESTINO"
