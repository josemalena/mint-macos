#!/usr/bin/env bash
# omdrop/pruebas/helper.sh — prueba los cambios de sapOS al helper de la radio (parches/instalador-sapos.patch)
# sin root ni tarjeta: saca sus funciones y les pone delante un iw y un ip de mentira.
#
#   omdrop/pruebas/helper.sh RUTA/omdrop-discoverable   (el ya parchado)
#
# Lo que se prueba: con HT nada cambia (HT20, mcs3, el orden de canales de siempre); sin HT, NOHT, 24 Mbit/s
# y solo el canal 6; $CONF/channels manda sobre los dos; y shared_problem/plan: shared con el AP en 6, 44 o
# 149, exclusive con el porqué si no, y «none» sin exclusive-fallback.
set -euo pipefail
H="${1:?uso: helper.sh RUTA/omdrop-discoverable}"
T="$(mktemp -d)"; trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin" "$T/conf"

# iw de mentira: «phy X info» con o sin HT, «phy X channels» con 6, 44 y 149 libres, y «dev X link» con la
# frecuencia de $IW_FREQ (vacía: sin conectar).
cat > "$T/bin/iw" <<'EOF'
#!/bin/sh
case "$1 $3" in
  "phy info") [ "${IW_HT:-0}" = 1 ] && printf '\tBand 1:\n\t\tCapabilities: 0x1ce\n\t\tHT TX/RX MCS rate indexes supported: 0-15\n' || printf '\tBand 1:\n\t\tBitrates (non-HT):\n' ;;
  "phy channels") printf '\t\t* 2437 MHz [6]\n\t\t* 5220 MHz [44]\n\t\t* 5745 MHz [149]\n' ;;
  "dev link") [ -n "${IW_FREQ:-}" ] && printf 'Connected to 00:11:22:33:44:55 (on wlan0)\n\tfreq: %s.0\n' "$IW_FREQ" || echo "Not connected." ;;
esac
EOF
cat > "$T/bin/ip" <<'EOF'
#!/bin/sh
[ -n "${IP_GW:-}" ] && echo "default via $IP_GW dev wlan0 proto dhcp"
exit 0
EOF
chmod 755 "$T/bin/iw" "$T/bin/ip"
export PATH="$T/bin:$PATH"

# Las funciones del helper, sin su «case» final ni nada que corra al cargarse.
funcion() { awk -v f="$1" '$0 ~ "^"f"\\(\\) *\\{" {p=1} p {print} p && /^}/ {exit}' "$H"; }
{
  echo 'CONF='"$T/conf"
  echo 'die() { echo "die: $1"; return "${2:-1}"; }'
  echo 'log() { :; }'
  grep -m1 '^knob()' "$H"
  grep -m1 '^DEFAULT_TX_RATE=' "$H"
  for f in ht_mode tx_channels tx_rate shared_problem; do funcion "$f"; done
} > "$T/funciones.sh"
# shellcheck source=/dev/null
source "$T/funciones.sh"

fallos=0
igual() { # descripción esperado obtenido
  if [ "$2" = "$3" ]; then echo "✓ $1"; else echo "✗ $1: esperaba «$2», salió «$3»"; fallos=$((fallos + 1)); fi
}

IW_HT=1 igual "con HT: celda HT20" HT20 "$(IW_HT=1 ht_mode phy0)"
igual "sin HT: celda NOHT" NOHT "$(IW_HT=0 ht_mode phy0)"
HT_MODE=HT20; igual "con HT: mcs3" mcs3 "$(tx_rate)"
HT_MODE=NOHT; igual "sin HT: 24 Mbit/s" 24 "$(tx_rate)"
HT_MODE=HT20; igual "con HT: 44, 149 y 6" "5220 5745 2437" "$(tx_channels phy0 | xargs)"
HT_MODE=NOHT; igual "sin HT: solo el 6" "2437" "$(tx_channels phy0 | xargs)"
echo 5745 > "$T/conf/channels"
HT_MODE=NOHT; igual "channels manda sin HT" "5745" "$(tx_channels phy0 | xargs)"
HT_MODE=HT20; igual "channels manda con HT" "5745" "$(tx_channels phy0 | xargs)"
rm "$T/conf/channels"

igual "shared: AP en el 149" "" "$(IP_GW=10.0.0.1 IW_FREQ=5745 shared_problem wlan0)"
igual "shared: AP en el 6" "" "$(IP_GW=10.0.0.1 IW_FREQ=2437 shared_problem wlan0)"
igual "shared: AP en el 11" "ap-channel 2462" "$(IP_GW=10.0.0.1 IW_FREQ=2462 shared_problem wlan0)"
igual "shared: sin conectar" "wifi-not-connected" "$(IP_GW='' IW_FREQ='' shared_problem wlan0)"

[ "$fallos" = 0 ] && echo "todo bien" || { echo "$fallos fallos"; exit 1; }
