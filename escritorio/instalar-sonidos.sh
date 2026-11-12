#!/usr/bin/env bash
# escritorio/instalar-sonidos.sh — sin los sonidos de Mint en sapOS: solo quedan los de sapOS (José, 12-11-2026). Solo en
# modo sistema: lo corre armar-debs.sh para mint-macos-escritorio (paquete/deb/ESCRITORIO-SISTEMA.md).
#
# Cinnamon toca los suyos por org.cinnamon.sounds (claves verificadas en la MacBook5,1 por Infra, 11-11-2026): login,
# logout, conectar y desconectar un USB, notificación, cambiar de escritorio y el mosaico de ventanas. Al salir o
# reiniciar, cinnamon-session toca logout.ogg y espera ~2 s antes de seguir: por eso Restart se sentía lento (el
# reinicio no tiene clave propia: es el logout). close, map, maximize, minimize y unmaximize ya vienen apagados.
# Xfce ya trae EnableEventSounds y EnableInputFeedbackSounds apagados. Los sonidos de sapOS salen de sus propios
# eventos, no de esta lista.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
if ! es_sistema; then
  echo "Los sonidos de Mint se apagan en la imagen (MINT_MACOS_DESTINO=sistema): aquí no se toca nada."; exit 0
fi
for k in login logout plug unplug notification switch tile; do
  ajuste org.cinnamon.sounds "$k-enabled" false
done
echo "Sonidos de Mint apagados en Cinnamon: login, logout, USB, notificación, cambio de escritorio y mosaico"
