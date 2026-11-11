#!/usr/bin/env bash
# Sube los .deb de sapOS al repo de apt de la casa (apt.koralis.internal, distribución noble,
# componente main; reprepro en el servidor, que es el que firma). Uno por llamada, por el comando
# forzado de aptpub (Infra, 11-11-2026), que revisa el nombre y responde «OK: … publicado en noble/main»:
#
#   ssh -i ~/.ssh/koralis-apt aptpub@10.10.10.15 "publicar <paquete>_<versión>_<amd64|all>.deb" < archivo.deb
#
# Uso:
#   SISTEMA_DESDE=… PAQUETE_DESDE=… paquete/publicar-apt.sh [--simular] [CARPETA]
#        arma los .deb (paquete/deb/armar-debs.sh) en CARPETA, que tiene que ser nueva (por omisión
#        ~/.cache/mint-macos/debs/<fecha>), los revisa (paquete/deb/revisar-debs.sh) y sube los que
#        falten
#   paquete/publicar-apt.sh [--simular] --ya-armados CARPETA
#        revisa y sube los .deb que ya están en CARPETA
#   paquete/publicar-apt.sh listar
#        lo que está publicado
#
#   --simular  arma, revisa y compara con «listar», pero no sube nada
#   APT_HOST=10.10.10.15 APT_USUARIO=aptpub APT_LLAVE=~/.ssh/koralis-apt   (se pueden cambiar)
#
# Sin la llave no se sube nada. El repo no acepta la misma versión con otro contenido: lo que ya está
# publicado con esa versión se salta con un aviso (si cambió, hay que subirle la versión: un commit), y
# una versión que no sea mayor que la publicada no se sube (apt no la tomaría). sapos va al final:
# el metapaquete nunca pide una versión que todavía no esté. Al primer error se para.
#
# Ojo: varias conexiones seguidas con una llave que no es la buena y sshd del servidor bloquea un
# rato. Por eso cada corrida pregunta «listar» una sola vez, y solo se usa APT_LLAVE.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
APT_HOST="${APT_HOST:-10.10.10.15}"
APT_USUARIO="${APT_USUARIO:-aptpub}"
APT_LLAVE="${APT_LLAVE:-$HOME/.ssh/koralis-apt}"
APT_LLAVE="${APT_LLAVE/#\~/$HOME}"
# El ssh de verdad: en la terminal de José, «ssh» es el kitten de kitty y falla fuera de kitty.
SSH="${APT_SSH:-/usr/bin/ssh}"
MAXIMO=$((300 * 1024 * 1024))   # lo que acepta el servidor por .deb

SIMULAR=false; ARMAR=true; CARPETA=""; ACCION=publicar
while [ $# -gt 0 ]; do
  case "$1" in
    --simular) SIMULAR=true; shift ;;
    --ya-armados) ARMAR=false; CARPETA="${2:?--ya-armados CARPETA}"; shift 2 ;;
    listar) ACCION=listar; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    -*) echo "opción desconocida: $1" >&2; exit 2 ;;
    *) CARPETA="$1"; shift ;;
  esac
done

paso() { printf '\n▸ %s\n' "$*"; }
falla() { printf '✗ %s\n' "$*" >&2; exit 1; }
servidor() { # orden: una conexión, solo con APT_LLAVE
  "$SSH" -i "$APT_LLAVE" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 \
    "$APT_USUARIO@$APT_HOST" "$1"
}
hay_llave() { [ -n "$APT_HOST" ] && [ -n "$APT_USUARIO" ] && [ -f "$APT_LLAVE" ]; }

if [ "$ACCION" = listar ]; then
  hay_llave || falla "no está la llave $APT_LLAVE (o falta APT_HOST/APT_USUARIO)"
  servidor listar
  exit 0
fi

if $ARMAR; then
  CARPETA="${CARPETA:-$HOME/.cache/mint-macos/debs/$(date +%Y%m%d-%H%M%S)}"
  paso "Armar los .deb en $CARPETA"
  "$REPO/paquete/deb/armar-debs.sh" "$CARPETA"
fi
[ -n "$CARPETA" ] && [ -d "$CARPETA" ] || falla "no existe la carpeta de los .deb (${CARPETA:-?})"
CARPETA="$(cd "$CARPETA" && pwd)"

paso "Revisarlos"
"$REPO/paquete/deb/revisar-debs.sh" "$CARPETA"

# sapos al final; los demás, en orden de nombre.
DEBS=()
for d in "$CARPETA"/*.deb; do [[ "${d##*/}" == sapos_* ]] || DEBS+=("$d"); done
for d in "$CARPETA"/sapos_*.deb; do [ ! -e "$d" ] || DEBS+=("$d"); done
for d in "${DEBS[@]}"; do
  base="${d##*/}"
  [[ "$base" =~ ^[a-z0-9][a-z0-9.+-]*_[0-9][A-Za-z0-9.+~]*_(amd64|all)\.deb$ ]] || falla "$base: el servidor no acepta ese nombre"
  [[ "$base" != *"~prueba"* ]] || falla "$base es de prueba (armar-debs.sh --prueba): esos no se publican"
  [ "$(stat -c %s "$d")" -le "$MAXIMO" ] || falla "$base pasa de 300 MB"
done

paso "Lo publicado (listar en $APT_USUARIO@$APT_HOST)"
PUBLICADO=""
if hay_llave; then
  PUBLICADO="$(servidor listar)" || falla "el servidor no contestó a «listar»: no se sube nada"
  echo "$PUBLICADO" | sed 's/^/  /'
elif $SIMULAR; then
  echo "  ⚠ no está la llave $APT_LLAVE: se simula sin comparar con lo publicado"
else
  falla "no está la llave $APT_LLAVE (o falta APT_HOST/APT_USUARIO): no se sube nada"
fi
# La versión publicada de un paquete. Sirve con lo que dice reprepro («noble|main|amd64: nombre versión»)
# y con nombres de archivo («nombre_versión_arq.deb»).
publicada() {
  printf '%s\n' "$PUBLICADO" | awk -v n="$1" '
    { for (i = 1; i < NF; i++) if ($i == n) { print $(i + 1); exit } }
    { f = $NF; sub(/.*\//, "", f); m = split(f, p, "_"); if (m == 3 && p[1] == n) { print p[2]; exit } }'
}

paso "Publicar"
SUBIDOS=0; SALTADOS=0
for d in "${DEBS[@]}"; do
  base="${d##*/}"; n="${base%%_*}"; v="${base#*_}"; v="${v%_*}"
  ya="$(publicada "$n")"
  if [ "$ya" = "$v" ]; then
    echo "  = $base ya está publicado: se salta (si su contenido cambió, súbele la versión con un commit)"
    SALTADOS=$((SALTADOS + 1)); continue
  fi
  if [ -n "$ya" ] && dpkg --compare-versions "$v" le "$ya"; then
    falla "$base: la versión no es mayor que la publicada ($ya); apt no la tomaría"
  fi
  if $SIMULAR; then
    echo "  (simulado) $SSH -i $APT_LLAVE $APT_USUARIO@$APT_HOST \"publicar $base\" < $d${ya:+   (reemplaza $ya)}"
    continue
  fi
  respuesta="$(servidor "publicar $base" < "$d")" || falla "$base: el servidor no lo aceptó: $respuesta"
  # reprepro escribe antes lo suyo («Exporting indices...»): el OK es la última línea, no la primera.
  ok="$(printf '%s\n' "$respuesta" | grep '^OK: ' | tail -1 || true)"
  [ -n "$ok" ] || falla "$base: el servidor no dijo OK: $respuesta"
  echo "  ✓ $ok"
  SUBIDOS=$((SUBIDOS + 1))
done

paso "Listo"
if $SIMULAR; then echo "  nada subió (simulado); ${#DEBS[@]} .deb revisados, $SALTADOS ya estaban"
else
  echo "  $SUBIDOS subidos, $SALTADOS ya estaban"
  echo "  En cada computadora con el repo puesto (paquete/apt-cliente.sh):  sudo apt update && sudo apt upgrade"
fi
