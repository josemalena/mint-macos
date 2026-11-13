#!/usr/bin/env bash
# El cargador EFI de sapOS (de Arranque: /media/jmalena/Data/mint-macos-arranque-efi/sapos-arranque, rama driver-ext4;
# ENTREGA.md, «En la ISO de sapOS»). Solo en modo sistema (mint-macos-escritorio, armar-debs.sh): pone en
# /usr/local/lib/sapos el .efi y el driver de ext4 de rEFInd (artefactos: aquí no hay toolchain UEFI; su sha256 se
# verifica) y sus programas. Nada en /etc, en la ESP, en la HFS+ ni en la NVRAM: eso lo hace sapos-arranque-instalar en
# la máquina (Calamares, con «instalador»; el postinst del paquete, con «actualizar»). Sin GRUB (José, 12-11-2026): en
# una Mac arranca por la partición HFS+ «Macintosh HD» que crea Disk Utility (sapos-arranque-hfs y -etiqueta).
#   Fuente del .efi: fuente/ (cargo build --release --target x86_64-unknown-uefi; el .efi trae la fecha de armado,
#   así que otro armado da otro sha256). El del driver: driver/FUENTE.md (va en la ISO, en /sources/refind).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../../../lib/destino.sh"
if ! es_sistema; then
  echo "El cargador de sapOS va solo en el sistema (mint-macos-escritorio); a mano: sistema/sapos-arranque-instalar"
  exit 0
fi
(cd "$AQUI" && sha256sum -c --quiet sapos-arranque.efi.sha256) || { echo "✗ el sha256 de sapos-arranque.efi no cuadra" >&2; exit 1; }
(cd "$AQUI/driver" && sha256sum -c --quiet ext4_x64.efi.sha256) || { echo "✗ el sha256 de driver/ext4_x64.efi no cuadra" >&2; exit 1; }
L="$RAIZ/usr/local/lib/sapos"
install -D -m 644 "$AQUI/sapos-arranque.efi" "$L/sapos-arranque.efi"
install -m 644 "$AQUI/driver/ext4_x64.efi" "$L/ext4_x64.efi"
install -D -m 644 "$AQUI/driver/copyright-refind" "$RAIZ/usr/share/doc/sapos-arranque/copyright-refind"
install -m 644 "$AQUI/driver/FUENTE.md" "$RAIZ/usr/share/doc/sapos-arranque/FUENTE-driver-ext4.md"
install -m 644 "$AQUI/sistema/sapos-arranque-ok.service" "$L/sapos-arranque-ok.service"
for p in instalar sincronizar imagenes ok orden hfs etiqueta; do install -m 755 "$AQUI/sistema/sapos-arranque-$p" "$L/sapos-arranque-$p"; done
echo "Cargador de sapOS en /usr/local/lib/sapos (se instala al instalar sapOS: en una Mac, en la HFS+ de arranque)"
