#!/usr/bin/env bash
# Compila el xfwm4 de sapOS, con todos los parches de esta carpeta en orden, en una carpeta aparte. No instala nada.
# Uso: bash compilar.sh [CARPETA]      (por defecto ~/sapos-xfwm4)
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"; DEST="${1:-$HOME/sapos-xfwm4}"; VER=4.18.0
if [ -e "$DEST/xfwm4-$VER" ]; then echo "Ya existe $DEST/xfwm4-$VER; usa otra carpeta." >&2; exit 1; fi
mkdir -p "$DEST"; cd "$DEST"
PAQ="$(apt-cache showsrc xfwm4 2>/dev/null | awk -v v="$VER" '$1=="Version:" && index($2,v)==1 {print $2; exit}')"
if [ -z "$PAQ" ]; then echo "No aparece el código de xfwm4 $VER: activa los repositorios de código fuente en Orígenes del software." >&2; exit 1; fi
apt-get source --download-only "xfwm4=$PAQ"
dpkg-source --no-check -x xfwm4_$VER*.dsc "xfwm4-$VER"
cd "xfwm4-$VER"
for P in "$AQUI"/0*.patch; do echo "Aplico ${P##*/}"; patch -p1 < "$P"; done
nice -n 19 autoreconf -fi
nice -n 19 ./configure --prefix=/usr --enable-compositor
nice -n 19 make -j2
echo "Listo: $PWD/src/xfwm4"
