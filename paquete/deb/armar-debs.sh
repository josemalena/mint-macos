#!/usr/bin/env bash
# Arma los .deb de sapOS para el repo de apt de la casa (apt.koralis.internal), sin debhelper y sin
# compilar nada: empaqueta lo que ya compiló paquete/compilar-sistema.sh y los binarios de nativo/ y
# de rust/ que trae un paquete de paquete.sh (José, 11-11-2026: «actualizar los programas sin tener
# que estar pasando la memoria a cada lado»). Los sube paquete/publicar-apt.sh.
#
#   SISTEMA_DESDE=… PAQUETE_DESDE=… paquete/deb/armar-debs.sh SALIDA [--prueba]
#
#   SISTEMA_DESDE  la SALIDA de compilar-sistema.sh (fynder-muelle, keyd, fsapfs, greeter, VERSIONES);
#                  por omisión la de paquete.sh, ~/.cache/mint-macos/build-sistema
#   PAQUETE_DESDE  un paquete de paquete.sh: nativo-binarios.tar.gz, rust-binarios.tar.gz y origen.txt
#   SALIDA         una carpeta sin .deb: quedan ahí, con el nombre <paquete>_<versión>_<arq>.deb
#   --prueba       arma aunque paquete/deb o versiones.sh tengan cambios sin commitear, o aunque
#                  nativo/ o rust/ hayan cambiado después del paquete; la versión lleva «~prueba»
#                  (queda por debajo de la de verdad) y publicar-apt.sh no la sube
#
# Los paquetes. Todo lo que es programa va en /usr/local, como en compilado.tar.gz, para no chocar
# con la libplank ni el nemo de Mint; lo de cada usuario (el tema, dconf, las etiquetas) sigue en
# instalar-aqui.sh:
#   mint-macos-fynder     Fynder (el fork de Nemo) y el módulo de GTK del selector de Open/Save
#   mint-macos-muelle     Muelle (el fork de plank-reloaded), con su libplank y sus docklets
#   mint-macos-greeter    slick-greeter-mac. No la activa: eso sigue en login/instalar.sh --activar
#   mint-macos-keyd       keyd, su unidad y su grupo, y el default.conf de mint-macos si no hay uno
#   mint-macos-fsapfs     fsapfsinfo, fsapfsmount y la libfsapfs, sin lo de desarrollo, y mount.fsapfs
#   mint-macos-spotlyte   Spotlyte, el Spotlight (fork de Ulauncher 5, en Python: no se compila), del SPOTLYTE_HASH de
#                         versiones.sh, con ⌘Espacio y su tema la primera vez, y su autoarranque
#   mint-macos-nativo     los programas en Vala (mac-*), en /usr/local/bin
#   mint-macos-servicios  los de Rust: los servicios de D-Bus en /usr/local/lib/mint-macos, y los
#                         ayudantes de root en /usr/libexec/mint-macos con sus .policy (las rutas que
#                         fijan las .policy) y la unidad de equipo
#   mint-macos-escritorio la configuración del escritorio en modo sistema: lo que deja cada instalar.sh que ya carga
#                         lib/destino.sh (los .desktop, el autoarranque en /etc/xdg, las unidades de usuario
#                         habilitadas para todos, los valores por defecto de dconf, /etc/skel), corrido aquí sobre una
#                         raíz falsa con los binarios del paquete; sin lo que ya trae otro .deb. Así un sapOS
#                         instalado desde la ISO no tiene nada en ~/.local y «apt upgrade» actualiza también esto
#                         (José, 11-11-2026). Los instalar.sh que todavía son solo de usuario no entran: ver
#                         install-sapos/DISENO-INSTALADOR.md, 7
#   sapos-omdrop          AirDrop (omdrop/compilar.sh): el helper de la radio, OWL, el receptor y el vigía que lo pone con
#                         el usuario frente a la pantalla. No lo prende: solo a pedido, con tiempo límite
#   sapos-omdrop-apple-ca los certificados públicos de Apple del receptor («Contacts Only»): solo la imagen personal
#                         lo instala (en-chroot.sh); sin él, el receptor funciona como Everyone
#   sapos-b43-dkms        b43 con los arreglos de sapOS (omdrop/b43), por DKMS; no va en el metapaquete: lo pone
#                         drivers-mac.sh donde hay una BCM4322 o BCM4331
#   sapos-instalador      solo para la memoria (Architecture: all): Calamares con los pasos de la Mac, la sesión
#                         del instalador y los guiones de la instalación (install-sapos/calamares, install-sapos/vivo);
#                         quitar-vivo.sh lo quita del disco instalado
#   sapos                 el metapaquete (Architecture: all): depende de todos menos sapos-instalador
# Nada de Apple: ni las SF ni los fondos ni los íconos de la Mac (esos los pone login/instalar.sh
# desde el disco de la Mac de cada quien).
#
# Lo de mint-macos (las .policy, la unidad de equipo, el default.conf de keyd, mount.fsapfs) sale del
# commit del paquete (origen.txt), el mismo de sus binarios: apt queda igual que la memoria. Lo que
# vino después va en el próximo paquete.sh.
#
# Las versiones: <versión del programa>+<AAAAMMDDHHMMSS, en UTC>.<hash de 8> del commit de donde sale (Fynder,
# Muelle y el greeter, de su repo; keyd y libfsapfs, del último commit de mint-macos que cambió lo que
# les pone mint-macos, o sus guiones de aquí). Lo que no tiene versión propia lleva
# 0.<commits de mint-macos>+…, que siempre sube. El repo no acepta la misma versión con otro
# contenido: por eso todo sale de commits, nunca de la carpeta de trabajo.
#
# El Depends de cada uno: el de versiones.sh (EJECUCION_FYNDER…) y lo que piden las NEEDED de sus
# ELF, buscadas con dpkg -S. Los guiones de dpkg (postinst, prerm, postrm) están en scripts/.
set -euo pipefail
shopt -s inherit_errexit

AQUI="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$AQUI/../.." && pwd)"
source "$REPO/versiones.sh"

PRUEBA=false; SALIDA=""
for a in "$@"; do
  case "$a" in
    --prueba) PRUEBA=true ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    -*) echo "opción desconocida: $a" >&2; exit 2 ;;
    *) SALIDA="$a" ;;
  esac
done
[ -n "$SALIDA" ] || { echo "uso: SISTEMA_DESDE=… PAQUETE_DESDE=… paquete/deb/armar-debs.sh SALIDA [--prueba]" >&2; exit 2; }
SISTEMA="${SISTEMA_DESDE:-$HOME/.cache/mint-macos/build-sistema}"
PAQ="${PAQUETE_DESDE:-}"

paso() { printf '\n▸ %s\n' "$*"; }
falla() { printf '✗ %s\n' "$*" >&2; exit 1; }

[ -n "$PAQ" ] || falla "falta PAQUETE_DESDE=<un paquete de paquete.sh> (nativo-binarios.tar.gz y rust-binarios.tar.gz)"
for f in VERSIONES fynder-muelle/usr/local keyd/usr/local fsapfs/usr/local greeter/slick-greeter-mac; do
  [ -e "$SISTEMA/$f" ] || falla "falta $SISTEMA/$f: paquete/compilar-sistema.sh $SISTEMA"
done
for f in nativo-binarios.tar.gz rust-binarios.tar.gz origen.txt; do
  [ -f "$PAQ/$f" ] || falla "falta $PAQ/$f: PAQUETE_DESDE tiene que ser un paquete de paquete.sh"
done
compilado() { sed -n "s/^$1=//p" "$SISTEMA/VERSIONES"; }

# Una versión sale de un commit: los guiones de aquí y versiones.sh tienen que estar commiteados.
ORIGEN="$(sed -n 's/^repo=//p' "$PAQ/origen.txt")"
git -C "$REPO" cat-file -e "$ORIGEN^{commit}" 2>/dev/null || falla "el commit del paquete (${ORIGEN:-?}, origen.txt) no está en $REPO"
# Ningún «| grep -q» nuevo en los guiones con pipefail del commit del paquete (sin-sigpipe.sh explica por qué).
bash "$REPO/paquete/deb/sin-sigpipe.sh" "$ORIGEN" || falla "hay «| grep -q» con pipefail en ${ORIGEN:0:8}"
SUCIO="$(git -C "$REPO" status --porcelain -- paquete/deb versiones.sh)"
if [ -n "$SUCIO" ]; then
  $PRUEBA || falla "paquete/deb o versiones.sh tienen cambios sin commitear (para probar: --prueba)"$'\n'"$SUCIO"
  echo "⚠ cambios sin commitear en paquete/deb o versiones.sh: versiones de prueba"
fi
if ! git -C "$REPO" diff --quiet "$ORIGEN" HEAD -- nativo rust; then
  echo "⚠ los binarios son de ${ORIGEN:0:8}; lo que cambió después en nativo/ o rust/ va en el próximo paquete.sh"
fi
SUFIJO=""; ! $PRUEBA || SUFIJO="~prueba"

mkdir -p "$SALIDA"; SALIDA="$(cd "$SALIDA" && pwd)"
! ls "$SALIDA"/*.deb >/dev/null 2>&1 || falla "$SALIDA ya tiene .deb: usa una carpeta nueva"
TRABAJO="$(mktemp -d "$SALIDA/.armar.XXXXXX")"
trap 'rm -rf -- "$TRABAJO"' EXIT
MANTENEDOR="${DEB_MANTENEDOR:-$(git -C "$REPO" config user.name) <$(git -C "$REPO" config user.email)>}"

# ── Versiones ─────────────────────────────────────────────────────────────────
# La fecha y la hora del commit (en UTC) en un solo número, y después el hash: con «AAAAMMDD.hash» dos commits del
# mismo día se comparaban por el hash como texto («218285e7» < «c2e82dd0»), y apt no tomaba el más nuevo (Infra,
# 11-11-2026). «AAAAMMDDHHMMSS» siempre crece con el commit y queda mayor que todas las versiones de antes
# (20261111191500 > 20261111, comprobado con dpkg --compare-versions).
sufijo() { # repo commit → AAAAMMDDHHMMSS.<hash de 8>
  echo "$(TZ=UTC git -C "$1" log -1 --format=%cd --date=format-local:%Y%m%d%H%M%S "$2").$(git -C "$1" rev-parse --short=8 "$2")"
}
ultimo() { # rutas… → el último commit que cambió la pieza: esas rutas hasta el del paquete, o
  #                    paquete/deb hasta el HEAD (gana el más nuevo)
  local a b
  a="$(git -C "$REPO" log -1 --format=%H "$ORIGEN" -- "$@")"
  b="$(git -C "$REPO" log -1 --format=%H HEAD -- paquete/deb)"
  if [ -z "$b" ]; then echo "$a"          # paquete/deb sin commitear todavía (--prueba)
  elif [ -z "$a" ] || git -C "$REPO" merge-base --is-ancestor "$a" "$b"; then echo "$b"
  else echo "$a"; fi
}
version_propia() { # rutas… → 0.<commits hasta ahí>+AAAAMMDDHHMMSS.hash
  local c; c="$(ultimo "$@")"
  echo "0.$(git -C "$REPO" rev-list --count "$c")+$(sufijo "$REPO" "$c")$SUFIJO"
}
repo_con() { # commit candidatos… → el primer repo local que tenga ese commit
  local c="$1" r; shift
  for r in "$@"; do
    if [ -n "$r" ] && git -C "$r" cat-file -e "$c^{commit}" 2>/dev/null; then echo "$r"; return 0; fi
  done
  return 1
}
del_repo() { git -C "$REPO" show "$ORIGEN:$1"; }

# ── Los árboles ───────────────────────────────────────────────────────────────
nuevo() { mkdir -p "$TRABAJO/$1/DEBIAN"; echo "$TRABAJO/$1"; }
# Lo de desarrollo no va (cabeceras, .pc, .vapi, .la, .a, man 3 y el enlace lib*.so sin versión), ni
# las cachés que rehace el postinst: chocarían entre paquetes.
es_desarrollo() { # ruta-relativa ruta-real
  case "$1" in
    */include/*|*/pkgconfig/*|*/share/vala/*|*/share/gir-1.0/*|*.la|*.a|*/man/man3/*) return 0 ;;
    */gschemas.compiled|*/mimeinfo.cache|*/icon-theme.cache) return 0 ;;
    */lib*.so) [ -L "$2" ] && return 0 ;;
  esac
  return 1
}
copiar_arbol() { # origen destino [fynder|muelle]: fynder-muelle se reparte por el nombre
  local origen="$1" dest="$2" filtro="${3:-}" r
  while IFS= read -r -d '' r; do
    r="${r#./}"
    if es_desarrollo "$r" "$origen/$r"; then continue; fi
    case "$filtro" in
      fynder) [[ "$r" == *fynder* ]] || continue ;;
      muelle) [[ "$r" != *fynder* ]] || continue ;;
    esac
    mkdir -p "$dest/$(dirname "$r")"
    cp -d --preserve=mode,timestamps "$origen/$r" "$dest/$r"
  done < <(cd "$origen" && find . ! -type d -print0)
}
lista() { (cd "$1" && find . ! -type d ! -path './DEBIAN/*' | sed 's|^\./||' | sort); }

paso "Fynder y Muelle (de $SISTEMA/fynder-muelle)"
F="$(nuevo mint-macos-fynder)"; copiar_arbol "$SISTEMA/fynder-muelle" "$F" fynder
M="$(nuevo mint-macos-muelle)"; copiar_arbol "$SISTEMA/fynder-muelle" "$M" muelle
# compilar-sistema.sh deja cada uno por separado en .trabajo: el reparto por nombre tiene que dar lo mismo.
for p in fynder:"$F" muelle:"$M"; do
  T="$SISTEMA/.trabajo/dest-${p%%:*}"
  [ -d "$T" ] || continue
  diff <(lista "$T" | while read -r r; do es_desarrollo "$r" "$T/$r" || echo "$r"; done) <(lista "${p#*:}") >/dev/null \
    || falla "el reparto de fynder-muelle no da lo mismo que $T"
done
FH="$(compilado fynder)"; MH="$(compilado muelle)"
FR="$(repo_con "$FH" "${FYNDER_FUENTE:-}" "$(dirname "$REPO")/$FYNDER_LOCAL" "$HOME/.cache/mint-macos/src/fynder")" \
  || falla "ningún repo local tiene el commit de Fynder $FH (FYNDER_FUENTE=…)"
MR="$(repo_con "$MH" "${MUELLE_FUENTE:-}" "$(dirname "$REPO")/$PLANK_LOCAL" "$HOME/.cache/mint-macos/src/plank-reloaded")" \
  || falla "ningún repo local tiene el commit de Muelle $MH (MUELLE_FUENTE=…)"
V_FYNDER="$(compilado fynder-version)+$(sufijo "$FR" "$FH")$SUFIJO"
V_MUELLE="$(sed -n 's/^Version: *//p' "$SISTEMA"/fynder-muelle/usr/local/lib/*/pkgconfig/plank.pc | head -1)+$(sufijo "$MR" "$MH")$SUFIJO"
echo "  mint-macos-fynder $V_FYNDER, mint-macos-muelle $V_MUELLE"

paso "La pantalla de inicio (slick-greeter-mac)"
GH="$(compilado greeter)"
GR="$(repo_con "$GH" "${GREETER_FUENTE:-}" "$(dirname "$REPO")/$GREETER_LOCAL" "$HOME/.cache/mint-macos/src/mint-macos-greeter")" \
  || falla "ningún repo local tiene el commit del greeter $GH (GREETER_FUENTE=…)"
G="$(nuevo mint-macos-greeter)"
install -D -m 755 "$SISTEMA/greeter/slick-greeter-mac" "$G/usr/local/sbin/slick-greeter-mac"
mkdir -p "$TRABAJO/greeter-fuente"
git -C "$GR" archive "$GH" data | tar -x -C "$TRABAJO/greeter-fuente"
# Lo mismo que copia login/instalar.sh: el .desktop y los dibujos de slick-greeter (no hay nada de Apple).
install -D -m 644 "$TRABAJO/greeter-fuente/data/slick-greeter-mac.desktop" "$G/usr/local/share/xgreeters/slick-greeter-mac.desktop"
install -d "$G/usr/local/share/slick-greeter-mac"
install -m 644 "$TRABAJO"/greeter-fuente/data/*.svg "$TRABAJO"/greeter-fuente/data/*.png "$G/usr/local/share/slick-greeter-mac/"
V_GREETER="$(git -C "$GR" show "$GH:meson.build" | sed -n "s/^project(.*[ ,(]version *: *'\([^']*\)'.*/\1/p" | head -1)+$(sufijo "$GR" "$GH")$SUFIJO"
echo "  mint-macos-greeter $V_GREETER"

paso "Spotlyte, el Spotlight (de su repo, SPOTLYTE_HASH)"
# En Python: va el código del commit fijado, como en instalar-aqui.sh pero en /usr/local/share/spotlyte (José, 12-11-2026:
# la lupa de la barra tiene que abrirlo en la ISO).
[ -n "${SPOTLYTE_HASH:-}" ] || falla "versiones.sh no fija SPOTLYTE_HASH: el .deb tiene que salir de un commit"
PR="$(repo_con "$SPOTLYTE_HASH" "${SPOTLYTE_FUENTE:-}" "$(dirname "$REPO")/$SPOTLYTE_LOCAL" "$HOME/.cache/mint-macos/src/spotlyte")" \
  || falla "ningún repo local tiene el commit de Spotlyte $SPOTLYTE_HASH (SPOTLYTE_FUENTE=…)"
P="$(nuevo mint-macos-spotlyte)"
mkdir -p "$P/usr/local/share/spotlyte/app" "$P/usr/local/bin" "$P/etc/xdg/autostart"
# Lo que corre (bin, ulauncher, data) y la licencia; las pruebas, los documentos y el debian/ de Ulauncher no.
git -C "$PR" archive "$SPOTLYTE_HASH" bin ulauncher data LICENSE | tar -x -C "$P/usr/local/share/spotlyte/app"
# La lupa (buscar@macos) llama a ulauncher-toggle; el de Ulauncher sirve tal cual (D-Bus).
install -m 755 "$P/usr/local/share/spotlyte/app/bin/ulauncher-toggle" "$P/usr/local/bin/ulauncher-toggle"
# La primera vez (sin ~/.config/ulauncher/settings.json), la configuración de sapOS: ⌘Espacio, como Spotlight, y el tema
# spotlyte; la de Ulauncher trae ⌃Espacio y el tema claro. Al crear la carpeta tampoco sale el aviso de la primera vez
# (main.py, solo en Wayland): José no quiere avisos al entrar.
cat > "$P/usr/local/bin/spotlyte" <<'LANZ'
#!/bin/sh
# Spotlyte (mint-macos-spotlyte): el Spotlight de sapOS, fork de Ulauncher 5, en /usr/local/share/spotlyte.
C="${XDG_CONFIG_HOME:-$HOME/.config}/ulauncher"
if [ ! -e "$C/settings.json" ]; then
  mkdir -p "$C" && printf '{\n    "hotkey-show-app": "<Super>space",\n    "theme-name": "spotlyte"\n}\n' > "$C/settings.json"
fi
exec env GDK_BACKEND=x11 python3 /usr/local/share/spotlyte/app/bin/ulauncher "$@"
LANZ
chmod 755 "$P/usr/local/bin/spotlyte"
# Al entrar, escondido: Cinnamon y Xfce, no la sesión del instalador (sapOS-Instalador).
cat > "$P/etc/xdg/autostart/spotlyte.desktop" <<'AUTO'
[Desktop Entry]
Type=Application
Name=Spotlyte
Comment=Spotlight para sapOS (fork de Ulauncher)
Exec=/usr/local/bin/spotlyte --hide-window
Icon=system-search
Terminal=false
NoDisplay=true
OnlyShowIn=X-Cinnamon;XFCE;
X-GNOME-Autostart-enabled=true
AUTO
# La versión: la de Ulauncher (su etiqueta) y el último commit de mint-macos que cambió versiones.sh (el hash fijado) o
# este guion (el lanzador): cualquiera de los dos cambia el contenido.
V_SPOTLYTE="$(git -C "$PR" describe --tags --abbrev=0 "$SPOTLYTE_HASH")+$(sufijo "$REPO" "$(ultimo versiones.sh)")$SUFIJO"
echo "  mint-macos-spotlyte $V_SPOTLYTE (Spotlyte ${SPOTLYTE_HASH:0:8})"

paso "keyd y libfsapfs"
K="$(nuevo mint-macos-keyd)"; copiar_arbol "$SISTEMA/keyd" "$K"; mkdir -p "$K/etc/keyd"
mkdir -p "$K/usr/local/share/mint-macos/keyd"
del_repo keyd/default.conf > "$K/usr/local/share/mint-macos/keyd/default.conf"
KV="$(compilado keyd)"
V_KEYD="${KV#v}+$(sufijo "$REPO" "$(ultimo keyd/default.conf)")$SUFIJO"
A="$(nuevo mint-macos-fsapfs)"; copiar_arbol "$SISTEMA/fsapfs" "$A"
# El ayudante de mount(8), en /usr/sbin (que es /sbin): el fstype=fsapfs del fstab lo busca ahí.
mkdir -p "$A/usr/sbin"; del_repo apfs/mount.fsapfs > "$A/usr/sbin/mount.fsapfs"; chmod 755 "$A/usr/sbin/mount.fsapfs"
V_FSAPFS="$(compilado fsapfs)+$(sufijo "$REPO" "$(ultimo apfs/mount.fsapfs)")$SUFIJO"
echo "  mint-macos-keyd $V_KEYD, mint-macos-fsapfs $V_FSAPFS"

paso "AirDrop (sapos-omdrop) y b43 (sapos-b43-dkms), de $SISTEMA"
O=""; B=""; C=""
if [ -d "$SISTEMA/omdrop/raiz" ] && [ -d "$SISTEMA/b43-dkms/usr/src" ]; then
  O="$(nuevo sapos-omdrop)"; cp -a "$SISTEMA/omdrop/raiz/." "$O/"
  # El único de /etc: si alguien lo cambia (0 = sin exclusive, para no cortar nunca el Wi-Fi), apt no se lo pisa.
  echo /etc/omdrop/exclusive-fallback > "$O/DEBIAN/conffiles"
  B="$(nuevo sapos-b43-dkms)"; cp -a "$SISTEMA/b43-dkms/." "$B/"
  C="$(nuevo sapos-omdrop-apple-ca)"; cp -a "$SISTEMA/omdrop/raiz-apple-ca/." "$C/"
  V_OMDROP="$(compilado omdrop)+$(sufijo "$REPO" "$(ultimo omdrop)")$SUFIJO"
  V_B43="$(compilado b43-dkms)+$(sufijo "$REPO" "$(ultimo omdrop/b43)")$SUFIJO"
  echo "  sapos-omdrop $V_OMDROP, sapos-b43-dkms $V_B43"
else
  echo "  ⚠ $SISTEMA no tiene omdrop (compilar-sistema.sh $SISTEMA omdrop): sin sapos-omdrop ni sapos-b43-dkms"
fi

paso "Los programas en Vala y los de Rust (de $PAQ, ${ORIGEN:0:8})"
N="$(nuevo mint-macos-nativo)"
mkdir -p "$TRABAJO/nativo" "$N/usr/local/bin"
tar -xzf "$PAQ/nativo-binarios.tar.gz" -C "$TRABAJO/nativo"
cp -d --preserve=mode,timestamps "$TRABAJO"/nativo/.local/bin/* "$N/usr/local/bin/"
V_NATIVO="$(version_propia nativo)"
S="$(nuevo mint-macos-servicios)"
mkdir -p "$TRABAJO/rust"
tar -xzf "$PAQ/rust-binarios.tar.gz" -C "$TRABAJO/rust"
# Los ayudantes de root van donde los buscan sus instalar-root.sh y las .policy: /usr/libexec/mint-macos,
# con dueño root. Los demás, en el R_LIB del modo sistema (lib/destino.sh).
AYUDANTES=" modifier-keys sharing startup-disk equipo apfs-espacio "
for b in "$TRABAJO"/rust/rust/target/release/mint-macos-*; do
  n="${b##*/mint-macos-}"
  if [[ "$AYUDANTES" == *" $n "* ]]; then install -D -m 755 "$b" "$S/usr/libexec/mint-macos/$n"
  else install -D -m 755 "$b" "$S/usr/local/lib/mint-macos/mint-macos-$n"; fi
done
# Los servicios de D-Bus de la sesión: el mismo .service que escribe su instalar.sh (la línea
# «printf '[D-BUS Service]\nName=…\nExec=…' "$R_LIB/mint-macos-…"»), con el R_LIB del sistema.
mkdir -p "$S/usr/local/share/dbus-1/services"
while read -r nombre binario; do
  [ -x "$S/usr/local/lib/mint-macos/$binario" ] || continue
  printf '[D-BUS Service]\nName=%s\nExec=%s\n' "$nombre" "/usr/local/lib/mint-macos/$binario" \
    > "$S/usr/local/share/dbus-1/services/$nombre.service"
done < <(git -C "$REPO" grep -h 'D-BUS Service' "$ORIGEN" -- '*/instalar.sh' \
         | sed -n 's/.*Name=\(org\.mintmacos\.[A-Za-z0-9]*\)\\n.*R_LIB\/\(mint-macos-[a-z-]*\)".*/\1 \2/p')
ls "$S"/usr/local/share/dbus-1/services/*.service >/dev/null 2>&1 || falla "no salió ningún servicio de D-Bus de los instalar.sh"
for f in $(git -C "$REPO" ls-tree -r --name-only "$ORIGEN" settings | grep '/org\.mintmacos\..*\.policy$'); do
  ayudante="$(del_repo "$f" | sed -n 's/.*policykit\.exec\.path">\([^<]*\)<.*/\1/p' | head -1)"
  if [ -x "$S$ayudante" ]; then mkdir -p "$S/usr/share/polkit-1/actions"; del_repo "$f" > "$S/usr/share/polkit-1/actions/${f##*/}"
  else echo "  ⚠ ${f##*/} no va: su ayudante ($ayudante) no vino en rust-binarios.tar.gz"; fi
done
if [ -x "$S/usr/libexec/mint-macos/equipo" ]; then
  mkdir -p "$S/usr/local/lib/systemd/system"
  del_repo settings/equipo/mint-macos-equipo.service > "$S/usr/local/lib/systemd/system/mint-macos-equipo.service"
fi
paso "El escritorio en modo sistema (mint-macos-escritorio, de ${ORIGEN:0:8})"
E="$(nuevo mint-macos-escritorio)"
RE="$TRABAJO/repo-escritorio"; mkdir -p "$RE/rust/target/release"
git -C "$REPO" archive "$ORIGEN" | tar -x -C "$RE"
cp -a "$TRABAJO"/rust/rust/target/release/mint-macos-* "$RE/rust/target/release/"
# rclone (icloud/instalar.sh lo pone en /usr/local/lib/mint-macos/rclone): el oficial de versiones.sh, verificado; el de
# apt en noble no tiene iclouddrive. RCLONE_BINARIO=… para no bajarlo.
if [ -z "${RCLONE_BINARIO:-}" ]; then
  mkdir -p "$TRABAJO/rclone"
  curl -fsSL -o "$TRABAJO/rclone/r.zip" "https://downloads.rclone.org/$RCLONE_VERSION/rclone-$RCLONE_VERSION-linux-amd64.zip"
  echo "${RCLONE_SHA256[amd64]}  $TRABAJO/rclone/r.zip" | sha256sum -c --quiet || falla "el sha256 de rclone no cuadra"
  unzip -q -j "$TRABAJO/rclone/r.zip" "rclone-$RCLONE_VERSION-linux-amd64/rclone" -d "$TRABAJO/rclone"
  RCLONE_BINARIO="$TRABAJO/rclone/rclone"
fi
ESCRITORIO=()
while IFS= read -r f; do
  # libfsapfs es mint-macos-fsapfs; el ayudante de Python quedó reemplazado por el residente mac-ventanas (nativo/), que
  # en sapOS va activo para todos. El orden es el de sort: instalar.sh (los atajos custom0…custom7) va antes que
  # launchpad/instalar.sh (custom8), y las dos escriben la lista custom-list (paquete/deb/ESCRITORIO-SISTEMA.md).
  case "$f" in apfs/*|ayudante/*) continue ;; esac
  ESCRITORIO+=("$f")
  MINT_MACOS_DESTINO=sistema MINT_MACOS_RAIZ="$E" RCLONE_BINARIO="$RCLONE_BINARIO" HOME="$TRABAJO/sin-home" \
    bash "$RE/$f" >"$TRABAJO/escritorio.log" 2>&1 || { tail -5 "$TRABAJO/escritorio.log" >&2; falla "$f en modo sistema"; }
done < <(cd "$RE" && grep -rlF 'lib/destino.sh' --include='instalar*.sh' . | sed 's|^\./||' | grep -v -E '^(install-sapos|paquete)/' | sort)
echo "  ${#ESCRITORIO[@]} piezas: ${ESCRITORIO[*]}"
[ ! -d "$TRABAJO/sin-home" ] || [ -z "$(find "$TRABAJO/sin-home" -type f 2>/dev/null)" ] || falla "una pieza escribió en el home en modo sistema"
# Ningún archivo en dos paquetes: lo que ya trae otro (el binario de Rust, su .service de D-Bus) se queda en el suyo.
for d in "$F" "$M" "$G" "$P" "$K" "$A" "$N" "$S"; do lista "$d"; done | sort -u > "$TRABAJO/de-otros"
while IFS= read -r r; do rm -f -- "${E:?}/$r"; done < "$TRABAJO/de-otros"
find "$E" -mindepth 1 -type d -empty ! -path "$E/DEBIAN" -delete
# La raíz falsa no puede quedar escrita adentro (un Exec= que apunte al armado).
! grep -rlF "$E" "$E" --exclude-dir=DEBIAN | head -3 | grep . || falla "la raíz falsa quedó escrita en mint-macos-escritorio"
V_ESCRITORIO="$(version_propia lib $(printf '%s ' "${ESCRITORIO[@]%/*}"))"
echo "  $(lista "$E" | wc -l) archivos"

paso "El instalador (sapos-instalador, de ${ORIGEN:0:8})"
I="$(nuevo sapos-instalador)"
del_arbol() { # carpeta-del-repo destino [modo]: cada archivo de esa carpeta en el commit del paquete
  local f
  while IFS= read -r f; do
    install -D -m "${3:-644}" /dev/null "$2/${f#"$1"/}"
    del_repo "$f" > "$2/${f#"$1"/}"
  done < <(git -C "$REPO" ls-tree -r --name-only "$ORIGEN" -- "$1")
}
if git -C "$REPO" cat-file -e "$ORIGEN:install-sapos/calamares/settings.conf" 2>/dev/null; then
  del_arbol install-sapos/calamares/modules "$I/etc/calamares/modules"
  del_repo install-sapos/calamares/settings.conf > "$I/etc/calamares/settings.conf"
  del_arbol install-sapos/calamares/branding/sapos "$I/usr/share/calamares/branding/sapos"
  del_arbol install-sapos/calamares/guiones "$I/usr/lib/sapos-instalador" 755
  chmod 644 "$I/usr/lib/sapos-instalador/comun.sh"
  del_repo install-sapos/macbook/acentos-option.sh > "$I/usr/lib/sapos-instalador/acentos-option.sh"
  for f in sesion-instalador.sh sapos-vivo.sh; do del_repo "install-sapos/vivo/$f" > "$I/usr/lib/sapos-instalador/$f"; done
  chmod 755 "$I"/usr/lib/sapos-instalador/*.sh; chmod 644 "$I/usr/lib/sapos-instalador/comun.sh"
  install -d "$I/usr/bin" "$I/usr/share/xsessions" "$I/usr/lib/systemd/system" "$I/etc/systemd/system/multi-user.target.wants"
  del_repo install-sapos/vivo/sapos-instalar > "$I/usr/bin/sapos-instalar"; chmod 755 "$I/usr/bin/sapos-instalar"
  del_repo install-sapos/vivo/sapos-instalador.desktop > "$I/usr/share/xsessions/sapos-instalador.desktop"
  del_repo install-sapos/vivo/sapos-vivo.service > "$I/usr/lib/systemd/system/sapos-vivo.service"
  ln -s /usr/lib/systemd/system/sapos-vivo.service "$I/etc/systemd/system/multi-user.target.wants/sapos-vivo.service"
  # La licencia de la página License (notesqml@licencia.qml): sapOS y la GPL-3 de mint-macos.
  install -d "$I/usr/share/sapos-instalador"
  { printf 'sapOS\n\nsapOS is Linux Mint with mint-macos. Linux Mint and the software it includes keep their own\n'
    printf 'licenses (see /usr/share/doc/*/copyright on the installed system). mint-macos is free software,\n'
    printf 'released under the GNU General Public License, version 3:\n\n'
    del_repo LICENSE; } > "$I/usr/share/sapos-instalador/licencia.txt"
  V_INSTALADOR="$(version_propia install-sapos/calamares install-sapos/vivo install-sapos/macbook)"
else
  echo "  el commit del paquete no tiene install-sapos/calamares: sin sapos-instalador"
  rm -rf -- "${I:?}"; I=""; V_INSTALADOR=""
fi

V_SERVICIOS="$(version_propia rust settings/modifier-keys settings/sharing settings/startup-disk settings/equipo \
  apariencia appleid calendario monitor tienda)"
V_SAPOS="$(version_propia .)"
for v in "$V_FYNDER" "$V_MUELLE" "$V_GREETER" "$V_SPOTLYTE" "$V_KEYD" "$V_FSAPFS" "$V_NATIVO" "$V_SERVICIOS" "$V_ESCRITORIO" "$V_SAPOS" ${V_INSTALADOR:+"$V_INSTALADOR"}; do
  [[ "$v" =~ ^[0-9][A-Za-z0-9.~]*\+[0-9]{14}\.[0-9a-f]{8}(~prueba)?$ ]] || falla "versión mal formada: «$v»"
done
echo "  mint-macos-nativo $V_NATIVO, mint-macos-servicios $V_SERVICIOS, sapos $V_SAPOS"

# ── Depends ───────────────────────────────────────────────────────────────────
declare -A PROPIO=()   # soname → el paquete nuestro que lo trae
for p in mint-macos-fynder:"$F" mint-macos-muelle:"$M" mint-macos-fsapfs:"$A"; do
  while IFS= read -r -d '' f; do
    so="$(objdump -p "$f" 2>/dev/null | awk '$1 == "SONAME" {print $2}')"
    [ -z "$so" ] || PROPIO[$so]="${p%%:*}"
  done < <(find "${p#*:}" -type f -name '*.so*' -print0)
done
LDCACHE="$(ldconfig -p)"
deps_elf() { # carpeta paquete → un paquete por línea
  local so ruta r p
  while IFS= read -r so; do
    if [ -n "${PROPIO[$so]:-}" ]; then
      [ "${PROPIO[$so]}" = "$2" ] || echo "${PROPIO[$so]}"
      continue
    fi
    p=""
    # Todas las que da ldconfig, por si alguna es de /usr/local y no de un paquete.
    while read -r ruta; do
      for r in "$ruta" "$(readlink -f "$ruta")" "/usr$ruta" "${ruta#/usr}"; do
        p="$(dpkg-query -S "$r" 2>/dev/null | grep -v '^diversion' | head -1 | cut -d: -f1 | cut -d, -f1)" || true
        [ -z "$p" ] || break 2
      done
    done < <(awk -v s="$so" '$1 == s && /x86-64/ {print $NF}' <<<"$LDCACHE")
    [ -n "$p" ] || { echo "✗ $2: $so no es de ningún paquete de apt" >&2; return 1; }
    echo "$p"
  done < <(find "$1" -path "$1/DEBIAN" -prune -o -type f -print0 | xargs -0 -r objdump -p 2>/dev/null \
           | awk '$1 == "NEEDED" {print $2}' | sort -u)
}
depends() { # carpeta paquete paquetes-fijos… → «a, b, c»
  local d="$1" n="$2" auto; shift 2
  auto="$(deps_elf "$d" "$n")"
  printf '%s\n' "$@" $auto | sed '/^$/d' | sort -u | paste -sd, - | sed 's/,/, /g'
}

# ── Los .deb ──────────────────────────────────────────────────────────────────
control() { # carpeta nombre versión arquitectura depends otros-campos resumen línea-larga…
  local d="$1" n="$2" v="$3" a="$4" dep="$5" otros="$6" res="$7" l; shift 7
  {
    echo "Package: $n"
    echo "Version: $v"
    echo "Architecture: $a"
    echo "Maintainer: $MANTENEDOR"
    echo "Installed-Size: $(du -sk --exclude=DEBIAN "$d" | cut -f1)"
    [ -z "$dep" ] || echo "Depends: $dep"
    [ -z "$otros" ] || echo "$otros"
    echo "Section: misc"
    echo "Priority: optional"
    echo "Description: $res"
    for l in "$@"; do echo " $l"; done
  } > "$d/DEBIAN/control"
}
guiones() { # carpeta base: scripts/<base>.postinst, .prerm, .postrm (los que haya), y .triggers
  local s
  for s in postinst prerm postrm; do
    if [ -f "$AQUI/scripts/$2.$s" ]; then install -m 755 "$AQUI/scripts/$2.$s" "$1/DEBIAN/$s"; fi
  done
  if [ -f "$AQUI/scripts/$2.triggers" ]; then install -m 644 "$AQUI/scripts/$2.triggers" "$1/DEBIAN/triggers"; fi
}
armar() { # carpeta: dueño root (dpkg-deb), 755 las carpetas y los ejecutables, 644 lo demás
  find "$1" -type d -exec chmod 755 {} +
  find "$1" -type f -perm /u+x -exec chmod 755 {} +
  find "$1" -type f ! -perm /u+x -exec chmod 644 {} +
  dpkg-deb --root-owner-group -Zxz --build "$1" "$SALIDA/" >/dev/null
}

paso "Armando en $SALIDA"
# Cada Depends en su variable: una falla dentro de $(…) para el guion solo en una asignación.
DEP_F="$(depends "$F" mint-macos-fynder "${EJECUCION_FYNDER[@]}")"
DEP_M="$(depends "$M" mint-macos-muelle "${EJECUCION_MUELLE[@]}")"
DEP_G="$(depends "$G" mint-macos-greeter "${EJECUCION_GREETER[@]}")"
DEP_K="$(depends "$K" mint-macos-keyd python3 "${EJECUCION_KEYD[@]}")"
DEP_A="$(depends "$A" mint-macos-fsapfs "${EJECUCION_FSAPFS[@]}")"
DEP_N="$(depends "$N" mint-macos-nativo)"
DEP_S="$(depends "$S" mint-macos-servicios)"
guiones "$F" comun
control "$F" mint-macos-fynder "$V_FYNDER" amd64 "$DEP_F" "" \
  "Fynder, el Finder de sapOS (fork de Nemo)" \
  "Fynder y el módulo de GTK del selector de Open/Save, en /usr/local para no chocar" \
  "con el nemo de Mint. Commit $FH."
guiones "$M" comun
control "$M" mint-macos-muelle "$V_MUELLE" amd64 "$DEP_M" "" \
  "Muelle, el Dock de sapOS (fork de plank-reloaded)" \
  "Muelle con su libplank y sus docklets, en /usr/local para no chocar con la" \
  "libplank de Mint. Commit $MH."
guiones "$G" greeter
control "$G" mint-macos-greeter "$V_GREETER" amd64 "$DEP_G" "" \
  "slick-greeter-mac, la pantalla de inicio de sapOS" \
  "El fork de slick-greeter. Instalarlo no cambia la pantalla de inicio: eso lo" \
  "hace login/instalar.sh --activar, con el fondo y la letra de la Mac de cada quien." \
  "Commit $GH."
guiones "$K" keyd
control "$K" mint-macos-keyd "$V_KEYD" amd64 "$DEP_K" "Conflicts: keyd" \
  "keyd $KV, las teclas de la Mac en sapOS" \
  "keyd en /usr/local, con su unidad habilitada y el grupo keyd. Pone el" \
  "default.conf de mint-macos solo si /etc/keyd no tiene uno."
guiones "$A" comun
control "$A" mint-macos-fsapfs "$V_FSAPFS" amd64 "$DEP_A" "" \
  "libfsapfs $(compilado fsapfs): leer el disco APFS de la Mac" \
  "fsapfsinfo y fsapfsmount (FUSE, solo lectura) y el ayudante mount.fsapfs para" \
  "el fstab."
control "$N" mint-macos-nativo "$V_NATIVO" amd64 "$DEP_N" "" \
  "Los programas de sapOS en Vala (mac-*)" \
  "Activity Monitor, App Store, About This Mac, Force Quit y los demás programas" \
  "de mint-macos en Vala, en /usr/local/bin. Commit ${ORIGEN:0:8}."
guiones "$S" servicios
control "$S" mint-macos-servicios "$V_SERVICIOS" amd64 "$DEP_S" "" \
  "Los servicios y ayudantes de sapOS en Rust" \
  "Los servicios de D-Bus de la sesión (en /usr/local/lib/mint-macos) y los" \
  "ayudantes de root de System Preferences con sus acciones de polkit (en" \
  "/usr/libexec/mint-macos). Commit ${ORIGEN:0:8}."
control "$P" mint-macos-spotlyte "$V_SPOTLYTE" all "$(printf '%s\n' "${EJECUCION_SPOTLYTE[@]}" | sort -u | paste -sd, - | sed 's/,/, /g')" "" \
  "Spotlyte, el Spotlight de sapOS (fork de Ulauncher 5)" \
  "Spotlyte en /usr/local/share/spotlyte, con ⌘Espacio y su tema la primera vez, y el" \
  "autoarranque de Cinnamon y Xfce. Commit ${SPOTLYTE_HASH:0:8}."
for d in "$F" "$M" "$G" "$P" "$K" "$A" "$N" "$S"; do armar "$d"; done

if [ -n "$O" ]; then
  # Lo que el helper y el receptor llaman (iw, ip, nmcli, pkexec, python3 con gi y libarchive); las bibliotecas de owl
  # (libpcap, libev, libnl) salen de sus NEEDED.
  DEP_O="$(depends "$O" sapos-omdrop python3 python3-gi python3-libarchive-c iw iproute2 pkexec network-manager)"
  guiones "$O" omdrop
  control "$O" sapos-omdrop "$V_OMDROP" amd64 "$DEP_O" "" \
    "AirDrop en sapOS: recibir de un iPhone o una Mac" \
    "OmDrop (OWL, omdrop-awdl y el receptor de omdrop-plugin) con los cambios de sapOS: modo shared" \
    "(AirDrop sin cortar el Wi-Fi) donde la tarjeta lo permite, el nombre del panel Sharing y el" \
    "receptor con el usuario frente a la pantalla. Se prende solo a pedido. Commit ${ORIGEN:0:8}."
  armar "$O"
  control "$C" sapos-omdrop-apple-ca "$V_OMDROP" all "sapos-omdrop (= $V_OMDROP)" "" \
    "Los certificados de Apple para AirDrop «Contacts Only» (solo la imagen personal)" \
    "Las CA públicas de Apple con que el receptor verifica a quien manda. Lo de Apple no va en" \
    "la imagen pública: sin este paquete el receptor funciona como Everyone."
  armar "$C"
  guiones "$B" b43-dkms
  control "$B" sapos-b43-dkms "$V_B43" all "dkms" "" \
    "b43 con los arreglos de sapOS (BCM4322 y BCM4331), por DKMS" \
    "Lee bien las tramas 802.11n (antes botaba las de MCS 0-7) y deja que un monitor vea otras" \
    "redes con la estación conectada: lo que pide AirDrop. Para los kernels 7.0.x."
  armar "$B"
fi

guiones "$E" escritorio
# Lo que usan en la sesión: Inter (el tema sin la SF), dconf (la base de sistema), el módulo del menú global, el agente
# de polkit en Python (PolkitAgent), xdotool (los emojis), el cursor de Mint que nombra el tema y xss-lock (el bloqueo
# por inactividad con mac-bloqueo, login/instalar.sh), imagemagick (convert: el fondo de cada persona para el login,
# login/fondo.sh, y el de la raíz al entrar, limpiar-raiz.sh) y python3-xlib (limpiar-raiz.sh: la raíz en un pixmap con
# _XROOTPMAP_ID, para que xfwm4 no la pinte en negro; no se cuenta con que lo traiga keyd). Los gestos del trackpad
# (gestos/gestos.sh): touchegg, wmctrl (Show Desktop), xinput (tap to click) y x11-utils (xprop).
DEP_E="$(depends "$E" mint-macos-escritorio mint-macos-fynder mint-macos-muelle mint-macos-keyd mint-macos-greeter mint-macos-nativo mint-macos-servicios \
  python3 python3-gi python3-xlib gir1.2-polkit-1.0 fuse3 dconf-cli fonts-inter appmenu-gtk3-module xdotool mint-cursor-themes xss-lock imagemagick \
  touchegg wmctrl xinput x11-utils)"
control "$E" mint-macos-escritorio "$V_ESCRITORIO" amd64 "$DEP_E" "" \
  "El escritorio de sapOS en el sistema (sin nada en el home)" \
  "El tema Constanza, la barra con los applets de la Mac, los atajos, las extensiones, el" \
  "Dock, el menú global, Fynder como escritorio, los residentes y /Applications, como valores" \
  "por defecto de todos los usuarios (override y base de dconf de sistema), sin copias en el home." \
  "Commit ${ORIGEN:0:8}."
armar "$E"

if [ -n "$I" ]; then
  # Lo que usan las páginas QML (Controls 2, Layouts, Window, Dialogs, y Controls 1, que el FileDialog de Dialogs
  # necesita y no pide: sin él la página License no carga) y la barra (xdotool para Edit).
  control "$I" sapos-instalador "$V_INSTALADOR" all \
    "calamares, xfwm4, xdotool, qml-module-qtquick-controls2, qml-module-qtquick-layouts, qml-module-qtquick-window2, qml-module-qtquick-dialogs, qml-module-qtquick-controls, mint-macos-nativo (>= $V_NATIVO), python3, casper" "" \
    "El instalador de sapOS (solo en la memoria)" \
    "Calamares con los pasos del Installer de la Mac, la sesión del instalador como macOS" \
    "Recovery y los guiones de la instalación (drivers solo donde hacen falta). En el disco" \
    "instalado lo quita quitar-vivo.sh. Commit ${ORIGEN:0:8}."
  armar "$I"
fi

Z="$(nuevo sapos)"
DEP_SAPOS="mint-macos-fynder (>= $V_FYNDER), mint-macos-muelle (>= $V_MUELLE), mint-macos-greeter (>= $V_GREETER)"
DEP_SAPOS+=", mint-macos-spotlyte (>= $V_SPOTLYTE)"
DEP_SAPOS+=", mint-macos-keyd (>= $V_KEYD), mint-macos-fsapfs (>= $V_FSAPFS), mint-macos-nativo (>= $V_NATIVO)"
DEP_SAPOS+=", mint-macos-servicios (>= $V_SERVICIOS), mint-macos-escritorio (>= $V_ESCRITORIO), git, curl"
[ -z "$O" ] || DEP_SAPOS+=", sapos-omdrop (>= $V_OMDROP)"
control "$Z" sapos "$V_SAPOS" all "$DEP_SAPOS" "" \
  "sapOS: todo lo de mint-macos que va en el sistema" \
  "El metapaquete: con «sudo apt update && sudo apt upgrade» se actualizan Fynder," \
  "Muelle, la pantalla de inicio, keyd, libfsapfs y los programas de mint-macos." \
  "Lo de cada usuario (el tema, dconf, las etiquetas) va con instalar-aqui.sh."
armar "$Z"

# Ninguno por debajo de lo publicado: apt no lo tomaría. La lista sale del índice del repo de la casa (solo lectura);
# si no contesta, se para, salvo con --prueba o APT_SIN_COMPARAR=1. Una versión igual es el mismo commit: publicar-apt.sh
# la salta.
paso "Contra lo publicado (${APT_URL:=http://apt.koralis.internal})"
INDICE="$TRABAJO/Packages"
if curl -fsS --max-time 15 -o "$INDICE.amd64" "$APT_URL/dists/noble/main/binary-amd64/Packages" \
   && { curl -fsS --max-time 15 -o "$INDICE.all" "$APT_URL/dists/noble/main/binary-all/Packages" 2>/dev/null || : > "$INDICE.all"; }; then
  # binary-all puede no existir (reprepro pone los «all» también en binary-amd64): su 404 no se dice.
  cat "$INDICE.amd64" "$INDICE.all" > "$INDICE"
  MENORES=()
  for d in "$SALIDA"/*.deb; do
    n="$(dpkg-deb -f "$d" Package)"; v="$(dpkg-deb -f "$d" Version)"
    ya="$(awk -v n="$n" '/^Package: / {p = $2} /^Version: / && p == n {print $2}' "$INDICE" | sort -V | tail -1)"
    if [ -n "$ya" ] && dpkg --compare-versions "$v" lt "$ya"; then MENORES+=("$n $v < $ya"); fi
    printf '  %-24s %-44s publicado: %s\n' "$n" "$v" "${ya:-—}"
  done
  [ ${#MENORES[@]} -eq 0 ] || { printf '  %s\n' "${MENORES[@]}" >&2; falla "versiones por debajo de lo publicado: apt no las tomaría"; }
elif $PRUEBA || [ "${APT_SIN_COMPARAR:-0}" = 1 ]; then
  echo "  ⚠ el repo no contesta: no se comparó"
else
  falla "el repo ($APT_URL) no contesta y no se puede comparar con lo publicado (APT_SIN_COMPARAR=1 para seguir)"
fi

paso "Listo"
(cd "$SALIDA" && for d in *.deb; do printf '  %-60s %s\n' "$d" "$(du -h "$d" | cut -f1)"; done)
