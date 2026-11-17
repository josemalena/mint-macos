#!/usr/bin/env bash
# omdrop/compilar.sh — arma el árbol de sapos-omdrop (AirDrop) desde las fuentes de pins, sin root.
#
#   omdrop/compilar.sh SALIDA
#
# Deja en SALIDA/raiz/ el árbol que va al .deb tal cual, en SALIDA/raiz-apple-ca/ los certificados públicos de Apple
# (sapos-omdrop-apple-ca, solo en la imagen personal: lo de Apple nunca va en la pública; sin ellos el receptor
# funciona como Everyone), y en SALIDA/VERSION la versión de las fuentes. Baja cada
# repo de pins en su commit, aplica los parches de OWL del instalador (patches/owl-0[1-9]) y los de sapOS
# (parches/), compila OWL (lo único que se compila, con dos hilos y la menor prioridad) y pone:
#
#   /usr/lib/omdrop/                 el helper de la radio, owl, owl-profiles, check-nm-unmanaged y las
#                                    herramientas de omdrop-awdl (las que no tocan la radio, sin cambios)
#   /usr/share/omdrop/               el plugin de netmojo: el comando omdrop y el receptor airdrop-serve.py
#   /usr/bin/omdrop                  enlace al comando
#   /usr/lib/systemd/user/           airdrop-receiver.service (con /usr/share/omdrop) y el vigía, habilitado
#                                    para todos en default.target.wants; el receptor no se habilita: lo arranca
#                                    el vigía o «omdrop on»
#   /usr/lib/sapos-omdrop/           sapos-omdrop-vigia
#   polkit, NetworkManager, udev y systemd-networkd: lo de packaging/ del instalador, en sus rutas de siempre
#   /etc/omdrop/exclusive-fallback   «1»: si shared no se puede, exclusive (el helper lo anota en
#                                    /run/omdrop-owl/fallback para avisar)
#   /usr/share/doc/sapos-omdrop/     copyright: de dónde sale cada cosa y su licencia, con los textos
#
# Fuera a propósito: omdrop-tray (dice «OmDrop», pero la interfaz de AirDrop en sapOS es aparte) y el
# instalador (omdrop-installer), que hace con sudo lo que aquí hace el .deb.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
SALIDA="${1:?uso: compilar.sh SALIDA}"
# shellcheck source=pins
source "$AQUI/pins"
mkdir -p "$SALIDA"; SALIDA="$(cd "$SALIDA" && pwd)"
SRC="$SALIDA/fuentes"; RAIZ="$SALIDA/raiz"; RAIZ_CA="$SALIDA/raiz-apple-ca"
rm -rf -- "$RAIZ" "$RAIZ_CA"; mkdir -p "$SRC" "$RAIZ" "$RAIZ_CA"

traer() { # carpeta repo commit [--submodulos]
  local d="$SRC/$1"
  [ -d "$d/.git" ] || git clone -q "$2" "$d"
  git -C "$d" cat-file -e "$3^{commit}" 2>/dev/null || git -C "$d" fetch -q origin
  git -C "$d" checkout -q -f "$3" && git -C "$d" clean -q -fdx
  [ "${4:-}" != --submodulos ] || git -C "$d" submodule update -q --init --recursive
}
traer instalador "$INSTALADOR_REPO" "$INSTALADOR_COMMIT"
traer owl "$OWL_REPO" "$OWL_COMMIT" --submodulos
traer awdl "$OMDROP_AWDL_REPO" "$OMDROP_AWDL_COMMIT"
traer plugin "$PLUGIN_REPO" "$PLUGIN_COMMIT"
patch -s -p1 -d "$SRC/instalador" < "$AQUI/parches/instalador-sapos.patch"
patch -s -p1 -d "$SRC/plugin" < "$AQUI/parches/plugin-sapos.patch"

# OWL con los parches 01-09 del instalador.
for p in "$SRC"/instalador/patches/owl-0[1-9]-*.patch; do git -C "$SRC/owl" apply "$p"; done
cmake -S "$SRC/owl" -B "$SRC/owl/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 >/dev/null
nice -n 19 cmake --build "$SRC/owl/build" --target owl -j2 >/dev/null
case "$("$SRC/owl/build/daemon/owl" -S intersect -R 12 -m 02:00:00:00:00:01 -F -E -h 2>&1 || true)" in
  *"invalid option"*|*"-R takes"*|*"-m takes"*) echo "✗ owl no trae -S, -R, -m, -F o -E: ¿no se aplicaron los parches?" >&2; exit 1 ;;
esac

L="$RAIZ/usr/lib/omdrop"
install -d "$L"
install -m 755 "$SRC/owl/build/daemon/owl" "$SRC/instalador/userspace/omdrop-discoverable" \
  "$SRC/instalador/packaging/check-nm-unmanaged" "$L/"
install -m 644 "$SRC/instalador/userspace/owl-profiles" "$L/"
# Las de omdrop-awdl, las mismas que tools/stage.sh del instalador.
for f in send-to-peer airdrop-send.py awdl-af-parse.py awdl_identity.py awdl_debug.py ble-airdrop-adv.py \
         awdl-airdrop-adv.py awdl-mdns-respond.py; do
  install -m 755 "$SRC/awdl/userspace/$f" "$L/$f"
done

P="$RAIZ/usr/share/omdrop"
install -d "$P/bin"
install -m 755 "$SRC/plugin/bin/omdrop" "$P/bin/"
install -m 644 "$SRC"/plugin/bin/*.py "$P/bin/"
chmod 755 "$P/bin/airdrop-serve.py" "$P/bin/pick.py"
cp -r --no-preserve=ownership "$SRC/plugin/share" "$P/"
# Los de Apple, aparte (sapos-omdrop-apple-ca).
install -d "$RAIZ_CA/usr/share/omdrop/bin/apple-ca" "$RAIZ_CA/usr/share/omdrop/share/certs"
install -m 644 "$SRC"/plugin/bin/apple-ca/*.pem "$RAIZ_CA/usr/share/omdrop/bin/apple-ca/"
mv "$P/share/certs/apple_root_ca.pem" "$RAIZ_CA/usr/share/omdrop/share/certs/"
rmdir "$P/share/certs"
[ -z "$(find "$RAIZ" -name '*.pem' -print -quit)" ] || { echo "✗ quedó un certificado de Apple en sapos-omdrop" >&2; exit 1; }
install -d "$RAIZ_CA/usr/share/doc/sapos-omdrop-apple-ca"
{
  echo "sapos-omdrop-apple-ca: los certificados públicos de Apple con que el receptor de AirDrop verifica a quien"
  echo "manda en «Contacts Only». Vienen con netmojo-systems/omdrop-plugin $PLUGIN_COMMIT (MIT), que los"
  echo "distribuye; son de Apple Inc. Solo en la imagen personal de sapOS."
} > "$RAIZ_CA/usr/share/doc/sapos-omdrop-apple-ca/copyright"
install -m 644 "$SRC/plugin/manifest.json" "$SRC/plugin/README.md" "$SRC/plugin/LICENSE" "$P/"
install -d "$RAIZ/usr/bin"
ln -s /usr/share/omdrop/bin/omdrop "$RAIZ/usr/bin/omdrop"

U="$RAIZ/usr/lib/systemd/user"
install -d "$U/default.target.wants"
unidad="$(cat "$SRC/plugin/share/airdrop-receiver.service")"
printf '%s\n' "${unidad//@PLUGIN_DIR@//usr/share/omdrop}" > "$U/airdrop-receiver.service"
! grep -q @PLUGIN_DIR@ "$U/airdrop-receiver.service" || { echo "✗ quedó @PLUGIN_DIR@ en la unidad" >&2; exit 1; }
install -m 644 "$AQUI/sapos-omdrop-vigia.service" "$U/"
ln -s ../sapos-omdrop-vigia.service "$U/default.target.wants/sapos-omdrop-vigia.service"
install -D -m 755 "$AQUI/sapos-omdrop-vigia" "$RAIZ/usr/lib/sapos-omdrop/sapos-omdrop-vigia"

install -D -m 644 "$SRC/instalador/packaging/omdrop-owl.policy" "$RAIZ/usr/share/polkit-1/actions/io.github.t4t5.omdrop-owl.policy"
install -D -m 644 "$SRC/instalador/packaging/99-omdrop-owl-unmanaged.conf" "$RAIZ/usr/lib/NetworkManager/conf.d/99-omdrop-owl-unmanaged.conf"
install -D -m 644 "$SRC/instalador/packaging/86-omdrop-owl-unmanaged.rules" "$RAIZ/usr/lib/udev/rules.d/86-omdrop-owl-unmanaged.rules"
install -D -m 644 "$SRC/instalador/packaging/10-omdrop-owl-awdl0.link" "$RAIZ/usr/lib/systemd/network/10-omdrop-owl-awdl0.link"
install -d "$RAIZ/etc/omdrop"
echo 1 > "$RAIZ/etc/omdrop/exclusive-fallback"

D="$RAIZ/usr/share/doc/sapos-omdrop"
install -d "$D"
{
  echo "sapos-omdrop: AirDrop en sapOS. Programas separados, cada uno con su licencia; ninguno se enlaza con otro."
  echo
  echo "kwilliam208/mint-omdrop-T4T5 $INSTALADOR_COMMIT (GPL-3.0-or-later), con parches de sapOS"
  echo "  /usr/lib/omdrop/omdrop-discoverable, owl-profiles, check-nm-unmanaged y lo de polkit, NetworkManager, udev y networkd"
  echo "jedbillyb/owl $OWL_COMMIT (GPL-3.0), con los parches owl-01..09 del anterior"
  echo "  /usr/lib/omdrop/owl"
  echo "brentkearney/omdrop-awdl $OMDROP_AWDL_COMMIT (GPL-2.0-only), sin cambios"
  echo "  /usr/lib/omdrop/send-to-peer y sus ayudantes de Python"
  echo "netmojo-systems/omdrop-plugin $PLUGIN_COMMIT (MIT), con un parche de sapOS"
  echo "  /usr/share/omdrop"
  echo "mint-macos (sapOS): /usr/lib/sapos-omdrop/sapos-omdrop-vigia y los parches de omdrop/parches"
  echo
  echo "AWDL, AirDrop, iPhone y Apple son marcas de Apple Inc.; ninguno de estos proyectos está afiliado a Apple."
  echo "radiotap-library (ISC), dentro de owl"
  for par in "instalador/LICENSE:GPL-3.0-or-later" "owl/COPYING:GPL-3.0" "owl/radiotap/COPYING:ISC" \
             "awdl/LICENSE:GPL-2.0-only" "plugin/LICENSE:MIT"; do
    echo; echo "──── ${par#*:} (${par%%:*}) ────"; cat "$SRC/${par%%:*}"
  done
} > "$D/copyright"

echo "$(date -u -d @"$(git -C "$SRC/plugin" log -1 --format=%ct)" +%Y%m%d).${PLUGIN_COMMIT:0:7}.${OWL_COMMIT:0:7}" > "$SALIDA/VERSION"
echo "listo: $RAIZ ($(find "$RAIZ" -type f | wc -l) archivos)"
