#!/usr/bin/env bash
# Corre las pruebas en una pantalla aislada (Xvfb), sin tocar la sesión abierta.
# Uso: bash probar.sh RUTA/xfwm4 [centrada|colgada|sin-archivo] [NUMERO_DE_PANTALLA]   (centrada: Golden Gate; colgada: Catalina)
# Necesita: xvfb xdotool x11-utils python3-gi gir1.2-gtk-3.0 dbus
set -uo pipefail
export BIN="${1:?falta la ruta del xfwm4}" MODO="${2:-centrada}"; N="${3:-91}"
export AQUI="$(cd "$(dirname "$0")" && pwd)" PY="${PYTHON:-/usr/bin/python3}"
T="$(mktemp -d)"; export HOME="$T/casa" XDG_RUNTIME_DIR="$T/run" XDG_CONFIG_HOME="$T/casa/.config" LOG="$T/xfwm4.log"
mkdir -p "$XDG_CONFIG_HOME/mint-macos" "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
V=catalina-10.15; [ "$MODO" = centrada ] && V=macos-27
if [ "$MODO" = sin-archivo ]; then export MODO=centrada; else echo "{\"version\": \"$V\"}" > "$XDG_CONFIG_HOME/mint-macos/macos.json"; fi
SAL=0
for P in ${PRUEBAS:-contrato casos genie}; do
  [ $P = genie ] && export SAPOS_MINIMIZAR_MS=1500 || unset SAPOS_MINIMIZAR_MS
  Xvfb ":$N" -screen 0 1280x800x24 +extension GLX +extension Composite >/dev/null 2>&1 & X=$!
  sleep 1
  echo "== $P ($MODO)"
  P=$P DISPLAY=":$N" timeout 60 dbus-run-session -- bash -c '
    "$BIN" --compositor=on --vblank=off >>"$LOG" 2>&1 & W=$!; sleep 1.5
    "$PY" "$AQUI/pruebas/$P.py" "$MODO" 2>/dev/null; S=$?
    kill -0 $W 2>/dev/null || { echo "FALLA el xfwm4 se cayó"; S=1; }
    kill $W 2>/dev/null; exit $S' 2>/dev/null || SAL=1
  kill $X; wait $X 2>/dev/null; sleep 1
done
echo "Registro: $LOG"; exit $SAL
