#!/usr/bin/env bash
# El cargador EFI de sapOS (de Arranque: /media/jmalena/Data/mint-macos-arranque-efi/sapos-arranque, commit 88a8993;
# ENTREGA.md, «En la ISO de sapOS»). Solo en modo sistema (mint-macos-escritorio, armar-debs.sh): pone en
# /usr/local/lib/sapos el .efi (artefacto: aquí no hay toolchain UEFI; su sha256 se verifica) y sus programas. Nada en
# /etc, en la ESP ni en la NVRAM: eso lo hace sapos-arranque-instalar en la máquina (Calamares, después de GRUB, con
# «instalador»; el postinst del paquete, con «actualizar»). GRUB queda siempre instalado, de respaldo.
#   Fuente del .efi: fuente/ (cargo build --release --target x86_64-unknown-uefi).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../../../lib/destino.sh"
if ! es_sistema; then
  echo "El cargador de sapOS va solo en el sistema (mint-macos-escritorio); a mano: sistema/sapos-arranque-instalar"
  exit 0
fi
(cd "$AQUI" && sha256sum -c --quiet sapos-arranque.efi.sha256) || { echo "✗ el sha256 de sapos-arranque.efi no cuadra" >&2; exit 1; }
L="$RAIZ/usr/local/lib/sapos"
install -D -m 644 "$AQUI/sapos-arranque.efi" "$L/sapos-arranque.efi"
install -m 644 "$AQUI/sistema/sapos-arranque-ok.service" "$L/sapos-arranque-ok.service"
for p in instalar sincronizar imagenes ok orden; do install -m 755 "$AQUI/sistema/sapos-arranque-$p" "$L/sapos-arranque-$p"; done
echo "Cargador de sapOS en /usr/local/lib/sapos (se instala en la ESP al instalar sapOS, con GRUB de respaldo)"
