#!/usr/bin/env bash
# Disk Utility contra el udisks de verdad, con un loop de 64 MB armado aquí y nada más:
#   pruebas/loop-real.sh BINARIO
# Solo lo que NO deja un sistema de archivos: la tabla GUID y MBR, una partición vacía («empty»), borrarla y soltar el loop.
# Un sistema de archivos en un loop del usuario lo automonta gvfs y csd-automount abre Fynder en la pantalla (ver
# udisks-falso.py); eso se prueba con el udisks falso (correr.sh).
# Todo va con MINT_MACOS_DU_SOLO_LOOP=1: la app no ve ni toca otra cosa que los loop, y udisks no pide clave (si la pidiera,
# la orden falla y se dice).
set -uo pipefail
BIN="${1:?uso: loop-real.sh BINARIO}"
T="$(mktemp -d)"
IMG="$T/prueba-du.img"
truncate -s 64M "$IMG"
SALIDA="$(udisksctl loop-setup --no-user-interaction -f "$IMG" 2>&1)" || { echo "✗ loop-setup: $SALIDA"; rm -rf "${T:?}"; exit 1; }
DEV="$(grep -o '/dev/loop[0-9]*' <<<"$SALIDA" | head -1)"
N="$(basename "$DEV")"
echo "loop: $DEV ($IMG)"
trap 'udisksctl loop-delete --no-user-interaction -b "$DEV" >/dev/null 2>&1; rm -rf "${T:?}"' EXIT INT TERM
export MINT_MACOS_DU_SOLO_LOOP=1

fallos=0
caso() {   # caso NOMBRE CÓDIGO TEXTO -- argumentos
    local nombre="$1" codigo="$2" texto="$3"; shift 4
    local s; s="$("$BIN" "$@" 2>&1)"; local c=$?
    if [ "$c" = "$codigo" ] && { [ -z "$texto" ] || grep -qF -- "$texto" <<<"$s"; }; then echo "✓ $nombre"
    else echo "✗ $nombre (salió $c, esperaba $codigo «$texto»)"; sed 's/^/    /' <<<"$s"; fallos=$((fallos + 1)); fi
}
lista() { "$BIN" --lista; }

if lista | python3 -I -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if all(u['dispositivo'].startswith('/dev/loop') for u in d['unidades']) else 1)"; then
    echo "✓ en modo loop la lista solo trae loop"
else echo "✗ en modo loop salió otro disco"; fallos=$((fallos + 1)); fi
caso "un disco que no es loop no se encuentra" 3 "no encuentro" -- --hacer crear-tabla sda gpt
caso "tabla GUID en $N" 0 "" -- --hacer crear-tabla "$N" gpt
grep -q '"esquema" : "GUID Partition Map"' <<<"$(lista)" && echo "✓ udisks dice GUID" || { echo "✗ sin GUID"; fallos=$((fallos + 1)); }
caso "el hueco libre: de 1 MiB a 63 MiB" 0 "1 62" -- --hacer huecos "$N"
caso "una partición vacía de 20 MiB" 0 "/org/freedesktop/UDisks2/block_devices/${N}p1" -- --hacer crear-particion "$N" 1 20 empty Prueba
caso "el hueco que queda" 0 "21 42" -- --hacer huecos "$N"
caso "borrar ${N}p1" 0 "" -- --hacer borrar-particion "${N}p1"
caso "tabla MBR en $N" 0 "" -- --hacer crear-tabla "$N" dos
grep -q '"esquema" : "Master Boot Record"' <<<"$(lista)" && echo "✓ udisks dice MBR" || { echo "✗ sin MBR"; fallos=$((fallos + 1)); }
caso "Eject: suelta el loop" 0 "" -- --hacer expulsar "$N"
if [ -e "/sys/block/$N/loop/backing_file" ]; then echo "✗ el loop sigue armado"; fallos=$((fallos + 1)); else echo "✓ el loop ya no está"; fi
echo
[ "$fallos" = 0 ] && echo "todas pasaron" || echo "$fallos fallaron"
exit "$fallos"
