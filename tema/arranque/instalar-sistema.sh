#!/usr/bin/env bash
# tema/arranque/instalar-sistema.sh — el arranque de sapOS en la imagen (sapos-arranque.sh), para mint-macos-escritorio.
# Solo en modo sistema: lo corre armar-debs.sh (paquete/deb/ESCRITORIO-SISTEMA.md). En una máquina instalada a mano lo
# pone silencio.sh. update-initramfs lo hace el trigger del paquete y Calamares; update-grub, el bootloader de
# Calamares (o escritorio.postinst en una máquina que ya arrancó).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../../lib/destino.sh"
if ! es_sistema; then
  echo "El arranque de sapOS en una máquina instalada a mano lo pone silencio.sh (con sudo): aquí no se toca nada."; exit 0
fi
bash "$AQUI/sapos-arranque.sh" "$RAIZ"
