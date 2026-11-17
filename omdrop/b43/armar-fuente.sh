#!/usr/bin/env bash
# omdrop/b43/armar-fuente.sh — arma la fuente DKMS de b43 con los parches de sapOS (sapos-b43-dkms).
#
#   omdrop/b43/armar-fuente.sh SALIDA
#
# Deja en SALIDA/usr/src/sapos-b43-<versión>/ el b43 del kernel $B43_KERNEL (los 62 archivos de
# drivers/net/wireless/broadcom/b43, bajados de gregkh/linux en esa etiqueta y comprobados contra
# fuentes.sha256), con los parches 0*.patch de esta carpeta aplicados y su dkms.conf. DKMS lo compila para
# cada kernel 7.0.x que se instale y lo pone en updates/dkms, que va delante del b43 del kernel.
#
# Los parches (MacBook5,1 con BCM4322, 16-11-2026):
#   0001  las tramas 802.11n se leían como OFDM de las de antes: con MCS 0-7 se botaban después del ACK
#         (AirDrop desde un iPhone se quedaba en «Waiting» y terminaba en «Declined»)
#   0002  FIF_OTHER_BSS nunca prendía PROMISC: un monitor junto a la estación conectada no veía otras redes
#         (AirDrop con el Wi-Fi conectado, el modo shared de OmDrop)
#
# Solo para 7.0.x (BUILD_EXCLUSIVE_KERNEL): otro kernel se queda con su b43 de siempre, sin los arreglos.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
SALIDA="${1:?uso: armar-fuente.sh SALIDA}"
B43_KERNEL=7.0.14
VERSION="$B43_KERNEL+sapos2"   # +sapos<n>: n = cuántos parches lleva
ORIGEN="https://raw.githubusercontent.com/gregkh/linux/v$B43_KERNEL/drivers/net/wireless/broadcom/b43"

DEST="$SALIDA/usr/src/sapos-b43-$VERSION"
rm -rf -- "$DEST"
mkdir -p "$DEST"
while read -r suma nombre; do
  curl -fsSL --retry 3 -o "$DEST/$nombre" "$ORIGEN/$nombre"
  echo "$suma  $DEST/$nombre" | sha256sum -c --quiet - || { echo "✗ $nombre no es el de v$B43_KERNEL" >&2; exit 1; }
done < "$AQUI/fuentes.sha256"
for p in "$AQUI"/0*.patch; do
  # Las rutas de los parches son las del árbol del kernel (a/drivers/net/wireless/broadcom/b43/…).
  patch -s -p6 -d "$DEST" < "$p"
done
cat > "$DEST/dkms.conf" <<EOF
PACKAGE_NAME="sapos-b43"
PACKAGE_VERSION="$VERSION"
BUILT_MODULE_NAME[0]="b43"
DEST_MODULE_LOCATION[0]="/updates/dkms"
MAKE[0]="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build modules"
CLEAN="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build clean"
BUILD_EXCLUSIVE_KERNEL="^7\.0\."
AUTOINSTALL="yes"
EOF
echo "$VERSION"
