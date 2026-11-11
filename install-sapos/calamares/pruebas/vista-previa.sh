#!/usr/bin/env bash
# install-sapos/calamares/pruebas/vista-previa.sh PASO [SALIDA.png] — una página de «Install sapOS» sin Calamares, con
# los módulos io.calamares.* de mentira de esta carpeta. Con SALIDA, en un Xvfb aparte y a PNG; sin ella, en la
# pantalla que haya (DISPLAY). QMLSCENE=… si qmlscene no está instalado (el paquete qmlscene de noble).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
PASO="${1:?uso: vista-previa.sh PASO [SALIDA.png]}"; SALIDA="${2:-}"
QMLSCENE="${QMLSCENE:-/usr/lib/qt5/bin/qmlscene}"
T="$(mktemp -d)"; trap 'rm -rf -- "${T:?}"' EXIT
printf 'import "file://%s"\nVistaPrevia { paso: %d }\n' "$AQUI" "$PASO" > "$T/p.qml"
export QML2_IMPORT_PATH="$AQUI${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}" QML_XHR_ALLOW_FILE_READ=1
if [ -z "$SALIDA" ]; then exec "$QMLSCENE" "$T/p.qml"; fi
Xvfb :97 -screen 0 1100x620x24 >/dev/null 2>&1 & XV=$!
sleep 1.5
DISPLAY=:97 "$QMLSCENE" "$T/p.qml" & Q=$!
sleep 4
DISPLAY=:97 import -window root -crop 1024x560+0+0 "$SALIDA"
kill "$Q" "$XV" 2>/dev/null || true
