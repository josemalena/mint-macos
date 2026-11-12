#!/usr/bin/env bash
# install-sapos/imagen/instalador-calamares.sh PERFIL — el instalador de la imagen: Calamares en lugar de Ubiquity.
# Corre DENTRO del chroot, después de en-chroot.sh (lo llama construir.sh), con el repo en /tmp/mint-macos y lo que
# construir.sh preparó en /tmp/mint-macos/instalador-recursos (el logo, la manzana, el fondo, el .icns del disco).
#   instalador-calamares.sh personal|publica
#
# - sapos-instalador (Calamares, su configuración, la sesión de la memoria) ya lo instaló en-chroot.sh con sapos.
# - Ubiquity fuera: su lugar lo ocupa Calamares. Su lanzador «Install Linux Mint» del vivo también.
# - Lo que no va en el paquete porque es de cada imagen: el logo de la marca y los dibujos de la sesión del
#   instalador. En la personal salen de la Mac (MINT_MACOS_RECURSOS); en la pública, del tema de íconos del sistema.
#   Nada de esto pasa por el repo.
set -euo pipefail
PERFIL="${1:-personal}"
R=/tmp/mint-macos/instalador-recursos
paso() { printf '\n▸ (chroot) %s\n' "$*"; }

paso "Ubiquity fuera"
QUITAR=()
for p in ubiquity ubiquity-casper ubiquity-frontend-gtk ubiquity-slideshow-mint ubiquity-ubuntu-artwork; do
  dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' && QUITAR+=("$p")  # una línea
done
[ ${#QUITAR[@]} -eq 0 ] || DEBIAN_FRONTEND=noninteractive apt-get purge -y "${QUITAR[@]}"

paso "Los dibujos de esta imagen ($PERFIL)"
[ -d /usr/share/calamares/branding/sapos ] || { echo "✗ no está la marca sapos: ¿se instaló sapos-instalador?"; exit 1; }
install -d /usr/share/sapos-instalador/iconos
poner() { # origen destino: si el origen existe
  [ -f "$1" ] || return 1
  install -m 644 "$1" "$2"
}
poner "$R/logo.png" /usr/share/calamares/branding/sapos/logo.png || echo "  ⚠ sin logo: la marca sale sin dibujo"
poner "$R/VolumeIcon.icns" /usr/share/sapos-instalador/VolumeIcon.icns || echo "  ⚠ sin .icns: el disco instalado sale con el ícono genérico"
poner "$R/manzana.png" /usr/share/sapos-instalador/manzana.png || true
poner "$R/fondo.jpg" /usr/share/sapos-instalador/fondo.jpg || true
[ -d "$R/iconos" ] && cp -a "$R/iconos/." /usr/share/sapos-instalador/iconos/
[ -f "$R/ayuda.url" ] && install -m 644 "$R/ayuda.url" /usr/share/sapos-instalador/ayuda.url

mkdir -p /etc/mint-macos
printf 'imagen=%s\ninstalador=calamares\nconstruida=%s\n' "$PERFIL" "$(date -u +%FT%TZ)" > /etc/mint-macos/imagen
