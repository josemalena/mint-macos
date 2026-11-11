#!/usr/bin/env bash
# Las capturas de Disk Utility, en Xvfb y contra udisks-falso.py: ningún disco de verdad y nada en la pantalla de José.
#   pruebas/capturas.sh BINARIO CARPETA [PANTALLA]     (PANTALLA de Xvfb, :94 por defecto)
# La app corre en un bus de sesión propio (dbus-run-session): ni el menú global ni nada de la sesión de José la ve.
# Las órdenes le llegan por org.gtk.Actions (las mismas acciones de la barra y los menús) y por teclas de xdotool en Xvfb.
set -uo pipefail
BIN="$(realpath "${1:?uso: capturas.sh BINARIO CARPETA [PANTALLA]}")"
OUT="$(mkdir -p "${2:?}" && realpath "$2")"
PANTALLA="${3:-:94}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"
DIR="$(dbus-daemon --config-file="$AQUI/bus-de-prueba.conf" --print-address=1 --print-pid=3 --fork 3>"$T/pid")"
python3 -I "$AQUI/udisks-falso.py" "$DIR" --dañado >"$T/falso.log" 2>&1 &
FALSO=$!
Xvfb "$PANTALLA" -screen 0 1280x800x24 -nolisten tcp >/dev/null 2>&1 &
XV=$!
trap 'kill $FALSO $XV 2>/dev/null; kill "$(cat "$T/pid")" 2>/dev/null; rm -rf "${T:?}"' EXIT INT TERM
mkdir -p "$T/config/gtk-3.0"
printf '[Settings]\ngtk-theme-name=%s\ngtk-icon-theme-name=%s\ngtk-font-name=.SF NS 10\n' \
  "${TEMA:-Constanza-Oscuro}" "${ICONOS:-Mint-Macos-10.15.8}" >"$T/config/gtk-3.0/settings.ini"
sleep 1

cat >"$T/guion.sh" <<EOF
set -u
export DISPLAY=$PANTALLA MINT_MACOS_DU_BUS='$DIR' XDG_CONFIG_HOME='$T/config' GTK_THEME='${TEMA:-Constanza-Oscuro}'
APP=io.github.josemalena.MintMacosDiskUtility
OBJ=/io/github/josemalena/MintMacosDiskUtility/window/1
accion() { gdbus call --session --dest \$APP --object-path \$OBJ --method org.gtk.Actions.Activate "\$1" "\${2:-[]}" '{}' >/dev/null; }
foto() { sleep "\${2:-1.2}"; import -display $PANTALLA -window root "$OUT/\$1.png"; }
"$BIN" --elegir loop50p1 >"$OUT/app.log" 2>&1 &
sleep 3
xdotool search --name '^Disk Utility' windowmove 40 30 2>/dev/null
foto 01-volumen-loop50p1
accion ver "[<'dispositivos'>]"
foto 02-todos-los-dispositivos
"$BIN" --elegir sdb >/dev/null 2>&1; foto 03-disco-sdb
"$BIN" --elegir loop51 >/dev/null 2>&1; sleep 0.5
accion borrar; foto 04-erase-disco-loop51
xdotool key Return; foto 04b-erase-listo 2.5
xdotool key Return; sleep 0.5
"$BIN" --elegir loop50 >/dev/null 2>&1; sleep 0.5
accion particion; foto 05-partition-loop50
# el pastel (287 × 287) queda con el centro en (268, 346) con la ventana en (40, 30): la mitad izquierda es el libre
xdotool mousemove 198 346 click 1; sleep 0.3
xdotool mousemove 216 507 click 1; foto 05b-partition-nueva
xdotool mousemove 818 571 click 1; foto 05c-partition-confirmar
xdotool key Return; foto 05d-partition-listo 2.5
xdotool key Return; sleep 0.5
"$BIN" --elegir loop50p1 >/dev/null 2>&1; sleep 0.5
accion auxilios; foto 06-first-aid-pregunta
xdotool key Return; sleep 3
xdotool search --name '^\$' 2>/dev/null >/dev/null
foto 07-first-aid-listo 0.5
xdotool key Return; sleep 0.5
"$BIN" --elegir sda2 >/dev/null 2>&1; foto 08-volumen-del-sistema
accion info; foto 09-info-sda2
EOF
dbus-run-session --config-file="$AQUI/bus-de-prueba.conf" -- bash "$T/guion.sh"
echo "capturas en $OUT:"; ls "$OUT"
