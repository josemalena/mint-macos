#!/usr/bin/env bash
# Las pruebas del motor de Disk Utility contra udisks-falso.py, en un bus propio: ningún disco de verdad, nada en la pantalla.
#   pruebas/correr.sh BINARIO        (BINARIO: el mac-disk-utility compilado)
# Cada caso dice qué pide, qué espera y si pasó; al final, cuántos fallaron (y sale con ese número).
set -uo pipefail
BIN="${1:?uso: correr.sh BINARIO}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"
DIR="$(dbus-daemon --config-file="$AQUI/bus-de-prueba.conf" --print-address=1 --print-pid=3 --fork 3>"$T/pid")"
python3 -I "$AQUI/udisks-falso.py" "$DIR" --dañado >"$T/falso.log" 2>&1 &
FALSO=$!
trap 'kill $FALSO 2>/dev/null; kill "$(cat "$T/pid")" 2>/dev/null; rm -rf "${T:?}"' EXIT INT TERM
for _ in $(seq 20); do grep -q listo "$T/falso.log" && break; sleep 0.2; done

fallos=0
du() { MINT_MACOS_DU_BUS="$DIR" "$BIN" "$@"; }
caso() {   # caso NOMBRE CÓDIGO_ESPERADO TEXTO_ESPERADO -- argumentos
    local nombre="$1" codigo="$2" texto="$3"; shift 4
    local salida; salida="$(du "$@" 2>&1)"; local c=$?
    if [ "$c" = "$codigo" ] && { [ -z "$texto" ] || grep -qF -- "$texto" <<<"$salida"; }; then
        echo "✓ $nombre"
    else
        echo "✗ $nombre (salió $c, esperaba $codigo «$texto»)"; sed 's/^/    /' <<<"$salida"; fallos=$((fallos + 1))
    fi
}
lista() { du --lista; }
tiene() {  # tiene NOMBRE EXPRESIÓN_PYTHON (d = el JSON de --lista)
    if lista | python3 -I -c "import json,sys; d=json.load(sys.stdin); u={x['dispositivo']:x for x in d['unidades']}; v={y['dispositivo']:y for x in d['unidades'] for y in x['volumenes']}; sys.exit(0 if ($2) else 1)"; then
        echo "✓ $1"
    else
        echo "✗ $1"; fallos=$((fallos + 1))
    fi
}
llamado() {  # llamado NOMBRE TEXTO: udisks-falso recibió una llamada con ese texto
    if grep -qF -- "$2" "$T/falso.log"; then echo "✓ $1"; else echo "✗ $1 (no está «$2» en el registro)"; fallos=$((fallos + 1)); fi
}

echo "— las guardas"
caso "Erase del disco del sistema: no" 1 "holds the running system" -- --hacer borrar-disco sda ext4 gpt Nuevo
caso "Erase de un volumen del disco del sistema: no" 1 "holds the running system" -- --hacer borrar-volumen sda2 ext4 Nuevo
caso "Partition en el disco del sistema: no" 1 "holds the running system" -- --hacer crear-particion sda 1 10 ext4 X
caso "Unmount de /: el texto de la Mac" 1 "you can’t unmount the startup volume" -- --hacer desmontar sda2
caso "modo loop: un disco USB no se ve" 3 "no encuentro" -- --solo-loop --hacer borrar-disco sdz ext4 gpt X
MINT_MACOS_DU_BUS="" "$BIN" --hacer huecos loop50 >/dev/null 2>&1; [ $? = 2 ] && echo "✓ --hacer contra el udisks de verdad, sin modo loop: no" || { echo "✗ --hacer real sin modo loop"; fallos=$((fallos + 1)); }

echo "— Erase"
caso "Erase de loop51 entero (GUID, Linux Extended)" 0 "" -- --solo-loop --hacer borrar-disco loop51 ext4 gpt Nuevo
tiene "loop51 tiene GUID y «Nuevo» en Linux Extended" "u['/dev/loop51']['esquema']=='GUID Partition Map' and v['/dev/loop51p1']['nombre']=='Nuevo' and v['/dev/loop51p1']['formato']=='Linux Extended (Journaled)'"
llamado "la partición nueva empieza en 1 MiB y deja 1 MiB al final" "CreatePartitionAndFormat (1048576, 1071644672, '0fc63daf-8483-4772-8e79-3d69d8477de4', 'Nuevo'"
llamado "ext4 queda del usuario (take-ownership)" "'take-ownership': True"
caso "Erase de un volumen montado (loop52 → MS-DOS)" 0 "" -- --solo-loop --hacer borrar-volumen loop52 vfat memoria
tiene "loop52 en MS-DOS (FAT), nombre en mayúsculas" "v['/dev/loop52']['formato']=='MS-DOS (FAT)' and v['/dev/loop52']['nombre']=='MEMORIA'"
llamado "se desmontó antes de borrar" "loop52 Unmount"

echo "— Partition"
caso "huecos de loop50" 0 "1025 1022" -- --solo-loop --hacer huecos loop50
caso "una partición ExFAT en el hueco" 0 "loop50p2" -- --solo-loop --hacer crear-particion loop50 1025 512 exfat FOTOS
tiene "loop50p2 «FOTOS» en ExFAT, 512 MiB" "v['/dev/loop50p2']['formato']=='ExFAT' and v['/dev/loop50p2']['tamano']==512*1048576"
llamado "tipo de partición de datos básicos (exFAT en GUID)" "'ebd0a0a2-b9e5-4433-87c0-68b6b72699c7', 'FOTOS'"
caso "encima de otra: udisks dice que no" 1 "overlaps" -- --solo-loop --hacer crear-particion loop50 1 10 ext4 X
caso "borrar loop50p2" 0 "" -- --solo-loop --hacer borrar-particion loop50p2
tiene "loop50p2 ya no está" "'/dev/loop50p2' not in v"

echo "— First Aid, Mount y Eject"
caso "First Aid repara loop50p1 (dañado)" 0 "sano: true" -- --solo-loop --hacer first-aid loop50p1
llamado "revisó y después reparó" "loop50p1 Repair"
caso "Mount de loop50p1" 0 "/media/falso/Datos" -- --solo-loop --hacer montar loop50p1
caso "First Aid con el volumen montado: desmonta, revisa y vuelve a montar" 0 "sano: true" -- --solo-loop --hacer first-aid loop50p1
tiene "loop50p1 sigue montado después de First Aid" "v['/dev/loop50p1']['montaje']=='/media/falso/Datos'"
caso "Unmount de loop50p1" 0 "" -- --solo-loop --hacer desmontar loop50p1
caso "Eject de loop51" 0 "" -- --solo-loop --hacer expulsar loop51
tiene "loop51 ya no está" "'/dev/loop51' not in u"
caso "tabla MBR nueva en loop50" 0 "" -- --solo-loop --hacer crear-tabla loop50 dos
tiene "loop50 con MBR y sin particiones" "u['/dev/loop50']['esquema']=='Master Boot Record' and not u['/dev/loop50']['volumenes']"

echo
[ "$fallos" = 0 ] && echo "todas pasaron" || echo "$fallos fallaron"
exit "$fallos"
