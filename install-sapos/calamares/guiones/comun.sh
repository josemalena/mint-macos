# install-sapos/calamares/guiones/comun.sh — lo que comparten los guiones que Calamares corre al instalar.
# Cada línea que importa sale con «sapos:» delante: Window ▸ Installer Log las enseña en «Show Errors and
# Progress» (mac-registro-instalador). Se carga con «source»; ROOT es el disco instalado montado.
set -euo pipefail
ROOT="${1:?falta la raíz del disco instalado, la que Calamares pasa como ROOT}"
[ -d "$ROOT/etc" ] || { echo "sapos: ✗ $ROOT no parece un sistema instalado" >&2; exit 1; }
dice() { printf 'sapos: %s\n' "$*"; }
falla() { printf 'sapos: ✗ %s\n' "$*" >&2; exit 1; }
en_destino() { chroot "$ROOT" env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"; }
# Lo que el vivo sabe del equipo (mint-macos-equipo, regla del 18-10: nadie más lee /sys/class/dmi ni lspci).
EQUIPO="${SAPOS_EQUIPO:-/run/mint-macos/equipo.json}"
equipo() { # campo… → el valor (python3 de Mint; sin el archivo, vacío)
  [ -r "$EQUIPO" ] || return 0
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2:]:
    d = d.get(k) if isinstance(d, dict) else None
if isinstance(d, list):
    print("\n".join(str(x.get("pci", "")) if isinstance(x, dict) else str(x) for x in d))
elif d is not None:
    print(d)
' "$EQUIPO" "$@"
}
# Los pools de la ISO (montada en el destino por preparar-destino.sh): el de Mint (/) y el de sapOS (/sapos).
# Solo esas fuentes: sin internet, las demás dejarían candidatos que no se pueden bajar.
LISTA_MEDIO=/etc/apt/sources.list.d/sapos-medio.list
SOLO_MEDIO=(-o "Dir::Etc::sourcelist=$LISTA_MEDIO" -o "Dir::Etc::sourceparts=-" -o "APT::Get::List-Cleanup=0")
CODENAME="$(. "$ROOT/etc/os-release" && echo "${UBUNTU_CODENAME:-noble}")"
medio_poner() {
  mountpoint -q "$ROOT/media/cdrom" || falla "la ISO no está montada en $ROOT/media/cdrom (preparar-destino.sh)"
  {
    echo "deb [trusted=yes] file:/media/cdrom $CODENAME main contrib"
    [ -d "$ROOT/media/cdrom/sapos/dists" ] && echo "deb [trusted=yes] file:/media/cdrom/sapos $CODENAME main"
  } > "$ROOT$LISTA_MEDIO"
  en_destino apt-get "${SOLO_MEDIO[@]}" -qq update
}
medio_quitar() {
  rm -f "$ROOT$LISTA_MEDIO"
  # Las listas de esas fuentes, para que «apt update» no las busque después.
  rm -f "$ROOT"/var/lib/apt/lists/_media_cdrom_*
}
instalar_del_medio() { # paquetes…
  dice "instala del pool de la ISO: $*"
  en_destino apt-get "${SOLO_MEDIO[@]}" install -y --no-install-recommends "$@"
}
