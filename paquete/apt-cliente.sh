#!/usr/bin/env bash
# El repo de apt de sapOS (apt.koralis.internal) en esta computadora, y sapos desde ahí: Fynder,
# Muelle, la pantalla de inicio, keyd, libfsapfs y los programas de mint-macos se actualizan con
#
#     sudo apt update && sudo apt upgrade
#
# sin pasar la memoria a cada lado (José, 11-11-2026). Lo de cada usuario (el tema, dconf, las
# etiquetas) sigue en instalar-aqui.sh. instalar-todo.sh lo corre antes de instalar-aqui.sh.
#
#   sudo ./apt-cliente.sh                  pone la llave y el .sources, e instala sapos
#   sudo ./apt-cliente.sh --sin-instalar   solo la llave y el .sources
#   ./apt-cliente.sh --simular             revisa la llave y dice lo que haría, sin root ni cambios
#   sudo ./apt-cliente.sh --quitar         quita el .sources y la llave (los paquetes se quedan)
#
# La llave sale de http://apt.koralis.internal/sapos.gpg o, si no contesta, de un sapos.gpg al lado
# de este guion. Vale solo si su huella es SAPOS_HUELLA, que está fija aquí y no se pide al servidor:
# si alguien cambia la llave del servidor, esto se niega.
#
# Sale con 0 si sapos quedó instalado (o, con --sin-instalar, el repo puesto). Si el repo no contesta
# o la llave no es la buena, sale con 3 sin dejar nada puesto, e instalar-todo.sh sigue con el paquete
# de la memoria, como antes. Fuera de la casa, «apt update» avisa que no llega a apt.koralis.internal
# y sigue con lo demás.
set -euo pipefail

# La de Infra (11-11-2026; vence el 09-11-2031). Vacía, el repo no se usa.
SAPOS_HUELLA="71170F96906B97A1134A1AAFAAB3E3EDB64980F7"
URL="http://apt.koralis.internal"
LLAVERO=/usr/share/keyrings/sapos.gpg
FUENTES=/etc/apt/sources.list.d/sapos.sources
AQUI="$(cd "$(dirname "$0")" && pwd)"

ACCION=instalar
case "${1:-}" in
  "") ;;
  --sin-instalar) ACCION=repo ;;
  --simular) ACCION=simular ;;
  --quitar) ACCION=quitar ;;
  -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
  *) echo "opción desconocida: $1" >&2; exit 2 ;;
esac
[ "$ACCION" = simular ] || [ "$(id -u)" = 0 ] || { echo "✗ córrelo con sudo (o con --simular)" >&2; exit 1; }

if [ "$ACCION" = quitar ]; then
  rm -f "$FUENTES" "$LLAVERO"
  echo "  quitados $FUENTES y $LLAVERO. Los paquetes se quedan; para quitarlos también:"
  echo "    sudo apt remove sapos 'mint-macos-*'"
  exit 0
fi

[ -n "$SAPOS_HUELLA" ] || { echo "  el repo de apt de sapOS todavía no tiene llave (SAPOS_HUELLA vacía): se sigue sin él"; exit 3; }

TMP="$(mktemp -d)"; trap 'rm -rf -- "$TMP"' EXIT
if curl -fsS --max-time 10 -o "$TMP/sapos.gpg" "$URL/sapos.gpg" 2>/dev/null; then
  DE="$URL/sapos.gpg"
elif [ -f "$AQUI/sapos.gpg" ]; then
  cp "$AQUI/sapos.gpg" "$TMP/sapos.gpg"; DE="$AQUI/sapos.gpg"
else
  echo "  $URL no contesta (¿fuera de la casa?) y no hay un sapos.gpg al lado: se sigue sin el repo de apt"
  exit 3
fi
# Si viniera en texto (ASCII armor), a binaria: apt la quiere así en Signed-By.
export GNUPGHOME="$TMP/gnupg"; mkdir -m 700 "$GNUPGHOME"
if grep -q -- '-----BEGIN PGP PUBLIC KEY BLOCK-----' "$TMP/sapos.gpg"; then
  gpg --batch --dearmor < "$TMP/sapos.gpg" > "$TMP/sapos.bin"; mv "$TMP/sapos.bin" "$TMP/sapos.gpg"
fi
# Una sola llave, y con la huella fija: un llavero con otra llave más no pasa.
gpg --batch --show-keys --with-colons "$TMP/sapos.gpg" > "$TMP/llaves" 2>/dev/null || true
PRINCIPALES="$(grep -c '^pub:' "$TMP/llaves" || true)"
HUELLA="$(awk -F: '$1 == "fpr" {print $10; exit}' "$TMP/llaves")"
if [ "$PRINCIPALES" != 1 ] || [ "$HUELLA" != "${SAPOS_HUELLA// /}" ]; then
  echo "  ✗ la llave de $DE no es la de sapOS (${PRINCIPALES} llaves, huella ${HUELLA:-ninguna}; se espera $SAPOS_HUELLA)."
  echo "    No se pone nada: se sigue sin el repo de apt."
  exit 3
fi
echo "  la llave de $DE es la de sapOS ($HUELLA)"

sources() {
  cat <<EOF
Types: deb
URIs: $URL
Suites: noble
Components: main
Architectures: amd64
Signed-By: $LLAVERO
EOF
}

if [ "$ACCION" = simular ]; then
  echo "  (simulado) se pondría la llave en $LLAVERO y esto en $FUENTES:"
  sources | sed 's/^/      /'
  echo "  (simulado) y luego: apt-get update y apt-get install sapos"
  exit 0
fi

YA_ESTABA=false; [ -f "$FUENTES" ] && YA_ESTABA=true
deshacer() { $YA_ESTABA || rm -f "$FUENTES" "$LLAVERO"; }
install -D -m 644 "$TMP/sapos.gpg" "$LLAVERO"
sources > "$TMP/sapos.sources"; install -m 644 "$TMP/sapos.sources" "$FUENTES"
# Primero solo este repo, con cualquier error como error: así se sabe que contesta y que la firma
# cuadra antes de dejarlo puesto.
if ! apt-get update -q --error-on=any -o Dir::Etc::sourcelist="$FUENTES" -o Dir::Etc::sourceparts=- \
     -o APT::Get::List-Cleanup=0; then
  deshacer
  echo "  ✗ apt no pudo leer $URL (o la firma no cuadra): se sigue sin el repo de apt"
  exit 3
fi
# ¿El repo trae sapos? Se mira la tabla de versiones de «apt-cache policy»: alguna tiene que venir de $URL. No se mira
# el Candidate: con sapos ya instalado y más nuevo que el del repo (una ISO armada con DEBS que todavía no se
# publicaron), el Candidate es el instalado y el repo sigue siendo bueno (MacBook5,1, 11-11-2026). La salida va a una
# variable y no a «| grep -q»: con pipefail, grep -q cierra la tubería, apt-cache muere por SIGPIPE y la tubería
# entera da falso (fallaba 20 de 20 veces en macmini-1; así salía «no tiene sapos» con el repo bien).
POLITICA="$(LC_ALL=C apt-cache policy sapos 2>/dev/null || true)"
DEL_REPO="$(awk -v u="$URL" '
  /^ +(\*\*\* )?[0-9][^ ]* [0-9]+$/ { v = ($1 == "***") ? $2 : $1; next }
  index($0, u) && v != "" { print v; exit }' <<<"$POLITICA")"
if [ -z "$DEL_REPO" ]; then
  deshacer
  echo "  ✗ el repo contesta pero no tiene sapos todavía: se sigue sin el repo de apt"
  exit 3
fi
INSTALADO="$(sed -n 's/^ *Installed: //p' <<<"$POLITICA")"
echo "  repo puesto: $FUENTES (sapos $DEL_REPO en el repo${INSTALADO:+; instalado: $INSTALADO})"
[ "$ACCION" = instalar ] || exit 0

# Los Depends de sapos (las librerías) salen de los repos de Mint: la lista completa, al día.
apt-get update -q || echo "  ⚠ algún repo no contestó; se intenta igual"
apt-get install -y sapos
echo "  sapos instalado. Para actualizar:  sudo apt update && sudo apt upgrade"
