#!/usr/bin/env bash
# paquete/deb/sin-sigpipe.sh [COMMIT] — frena un «… | grep -q» nuevo en los guiones que corren con pipefail.
#
# grep -q sale en cuanto encuentra la línea y cierra la tubería; si lo de la izquierda sigue escribiendo, muere por
# SIGPIPE y, con pipefail, la tubería entera da falso aunque grep sí la encontró. Así «apt-cache policy sapos | grep -q
# …» fallaba 20 de 20 veces y apt-cliente.sh decía que el repo no tenía sapos (MacBook5,1, 11-11-2026). Lo que se lee
# va a una variable o a un here-string: «grep -q PATRÓN <<<"$(comando)"».
# Se permite cuando lo de la izquierda escribe una sola línea corta (id -nG, echo "$x", dpkg-query -W -f, gsettings get):
# esa línea lleva el comentario «# una línea» al final, a propósito, para que se vea que alguien lo pensó.
#
# No cuenta «||» ni lo que va entre comillas angulares («| grep -q», como en los mensajes de este mismo guion).
# Sin COMMIT, el árbol de trabajo; armar-debs.sh lo corre con el commit del paquete. Sale con 1 y la lista si hay alguno.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
DE=(); [ -z "${1:-}" ] || DE=("$1")
mapfile -t ARCHIVOS < <(git -C "$REPO" grep -l -E 'set -[a-z]*o pipefail|set -o pipefail' "${DE[@]}" -- '*.sh' ':!extraer-mac' \
  | sed "s|^${1:-}:||" || true)
[ ${#ARCHIVOS[@]} -gt 0 ] || exit 0
MALOS="$(git -C "$REPO" grep -n -E '(^|[^|«])\|[[:space:]]*grep[[:space:]]+-[A-Za-z]*q' "${DE[@]}" -- "${ARCHIVOS[@]}" \
  | grep -v -E '^([^:]+:){2,3}[[:space:]]*#' | grep -v -F '# una línea' || true)"
if [ -n "$MALOS" ]; then
  echo "✗ «| grep -q» en guiones con pipefail (puede dar falso al azar por SIGPIPE): léelo a una variable o a un"
  echo "  here-string, o márcalo «# una línea» si lo de la izquierda escribe una sola línea corta:"
  printf '%s\n' "$MALOS" | sed 's/^/    /'
  exit 1
fi
