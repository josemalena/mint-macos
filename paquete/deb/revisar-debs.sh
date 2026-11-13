#!/usr/bin/env bash
# Revisa los .deb de armar-debs.sh antes de subirlos, sin root y sin instalar nada en esta
# computadora (publicar-apt.sh lo corre antes de publicar):
#
#   paquete/deb/revisar-debs.sh CARPETA
#
#   - el nombre es <paquete>_<versión>_<amd64|all>.deb y dice lo mismo que su control;
#   - cada archivo va donde le toca: /usr/local, /usr/libexec/mint-macos, las .policy de
#     org.mintmacos, /usr/sbin/mount.fsapfs y /etc/keyd; mint-macos-escritorio, además lo de modo
#     sistema de lib/destino.sh (/etc/xdg, /etc/skel, las unidades de usuario, el override de dconf,
#     /usr/share/cinnamon); sapos-instalador, lo de Calamares y la
#     sesión de la memoria (/etc/calamares, la marca sapos, /usr/lib/sapos-instalador…); con dueño
#     root y sin /home en la ruta;
#   - nada de Apple: ni letras (.ttf, .otf), ni .icns, .car, .heic o .jpg, ni nombres de la Mac;
#   - ningún archivo en dos paquetes (dpkg no instalaría el segundo);
#   - los guiones de dpkg pasan sh -n;
#   - desempacados juntos en una raíz falsa (dpkg-deb -x), los enlaces caen dentro y los ELF no
#     tienen librerías «not found»;
#   - apt-get -s: los Depends se cumplen con los repos de esta computadora.
# Avisa (sin fallar) si un binario lleva una ruta de /home/<usuario>/ en sus textos (los de Rust
# llevan la de ~/.cargo en los mensajes de pánico: es texto, no algo que se abra).
set -euo pipefail

CARPETA="${1:?uso: paquete/deb/revisar-debs.sh CARPETA}"
CARPETA="$(cd "$CARPETA" && pwd)"
ls "$CARPETA"/*.deb >/dev/null 2>&1 || { echo "✗ no hay .deb en $CARPETA" >&2; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf -- "$TMP"' EXIT
RAIZ="$TMP/raiz"; mkdir -p "$RAIZ"
FALLAS=0
mal() { printf '  ✗ %s\n' "$*"; FALLAS=$((FALLAS + 1)); }

for deb in "$CARPETA"/*.deb; do
  base="${deb##*/}"
  echo "▸ $base ($(du -h "$deb" | cut -f1))"
  if ! [[ "$base" =~ ^([a-z0-9][a-z0-9.+-]*)_([0-9][A-Za-z0-9.+~]*)_(amd64|all)\.deb$ ]]; then
    mal "el nombre no es <paquete>_<versión>_<amd64|all>.deb"; continue
  fi
  n="${BASH_REMATCH[1]}" v="${BASH_REMATCH[2]}" a="${BASH_REMATCH[3]}"
  [ "$(dpkg-deb -f "$deb" Package)" = "$n" ] || mal "Package no es $n"
  [ "$(dpkg-deb -f "$deb" Version)" = "$v" ] || mal "Version no es $v"
  [ "$(dpkg-deb -f "$deb" Architecture)" = "$a" ] || mal "Architecture no es $a"
  [ "$(dpkg-deb -f "$deb" Section)" = misc ] || mal "Section no es misc"
  [ "$(dpkg-deb -f "$deb" Priority)" = optional ] || mal "Priority no es optional"
  echo "  Depends: $(dpkg-deb -f "$deb" Depends)"
  dpkg-deb -c "$deb" > "$TMP/lista"
  # Dueño root:root en todo.
  awk '$2 != "root/root" {print "    " $NF}' "$TMP/lista" | head -5 | grep . && mal "hay archivos que no son de root"
  # Las rutas de lo que no es carpeta.
  awk '$1 !~ /^d/ {print $6}' "$TMP/lista" | sed 's|^\./|/|' > "$TMP/rutas"
  LUGARES='^/usr/local/|^/usr/libexec/mint-macos/|^/usr/share/polkit-1/actions/org\.mintmacos\.[a-z]+\.policy$|^/usr/sbin/mount\.fsapfs$|^/etc/keyd/'
  # El escritorio en modo sistema (ESCRITORIO-SISTEMA.md): además, la base de dconf de sistema y su perfil, las variables
  # del menú global, las preferencias de Firefox y Thunderbird, /Applications (sistema) y la pantalla de inicio.
  [ "$n" = mint-macos-escritorio ] && LUGARES='^/usr/local/|^/etc/xdg/|^/etc/skel/|^/etc/systemd/user/|^/usr/share/glib-2\.0/schemas/zz_mint-macos\.gschema\.override$|^/usr/share/cinnamon/|^/usr/share/icons/|^/usr/share/themes/|^/etc/dconf/profile/user$|^/etc/dconf/db/mint-macos\.d/|^/etc/X11/Xsession\.d/(95mint-macos-|61sapos-xfce$)|^/usr/share/X11/xorg\.conf\.d/41-mint-macos-|^/usr/lib/(firefox|thunderbird)/defaults/pref/mint-macos-[a-z-]+\.js$|^/etc/systemd/system/multi-user\.target\.wants/(mint-macos-|sapos-sin-wall\.service$|sapos-initramfs-a-medida\.service$|sapos-afinar-servicios\.service$|sapos-apagado-sin-texto\.service$)|^/etc/systemd/system/sapos-(sin-wall|initramfs-a-medida|afinar-servicios|apagado-sin-texto)\.service$|^/usr/share/doc/sapos-arranque/|^/etc/systemd/system/plymouth-quit\.service\.d/sapos-retain-splash\.conf$|^/etc/systemd/system/[a-z0-9@-]+\.(service|timer)\.d/90-sapos-[a-z-]+\.conf$|^/etc/default/grub\.d/95-sapos-video\.cfg$|^/etc/initramfs-tools/(conf\.d/zz-sapos-dep\.conf|hooks/zz-sapos-sin-firmware-gsp|scripts/init-top/0[01]-sapos-[a-z-]+|scripts/init-premount/plymouth)$|^/etc/sysctl\.d/90-sapos-consola\.conf$|^/etc/lightdm/lightdm\.conf\.d/91-sapos-sin-parpadeo\.conf$|^/etc/lightdm/slick-greeter-mac\.conf$|^/usr/share/polkit-1/rules\.d/60-sapos-wifi-login\.rules$|^/etc/lightdm/lightdm\.conf\.d/90-mint-macos-login\.conf$'
  [ "$n" = mint-macos-spotlyte ] && LUGARES='^/usr/local/|^/etc/xdg/autostart/spotlyte\.desktop$'
  [ "$n" = sapos-instalador ] && LUGARES='^/etc/calamares/|^/usr/share/calamares/branding/sapos/|^/usr/lib/sapos-instalador/|^/usr/share/sapos-instalador/|^/usr/bin/sapos-instalar$|^/usr/share/xsessions/sapos-instalador\.desktop$|^/usr/lib/systemd/system/sapos-vivo\.service$|^/etc/systemd/system/multi-user\.target\.wants/sapos-vivo\.service$'
  grep -vE "$LUGARES" \
    "$TMP/rutas" | head -5 | sed 's/^/    fuera de lugar: /' | grep . && mal "hay archivos fuera de /usr/local y lo de mint-macos"
  grep -n '/home/' "$TMP/rutas" | head -3 | grep . && mal "una ruta lleva /home/"
  # Lo de Apple son archivos de fuentes, íconos, imágenes y sonidos; los guiones de mint-macos con «catalina» en el nombre
  # (catalina.css de System Preferences, catalina.js de las notificaciones) son código propio.
  # FontAwesome (OFL) va en las Preferences de Spotlyte (Ulauncher): no es de Apple.
  grep -iE '\.(ttf|otf|icns|car|heic|jpe?g|aiff|caf)$|(sfns|sf-pro|catalina|mojave|big ?sur)[^/]*\.(png|svg|tiff?|wav)$' "$TMP/rutas" \
    | grep -vE '^/usr/local/share/spotlyte/app/data/preferences/static/fonts/(FontAwesome\.otf|fontawesome-webfont\.ttf)$' | head -5 \
    | sed 's/^/    ¿de Apple?: /' | grep . && mal "hay algo que parece de Apple"
  sed "s|$| $n|" "$TMP/rutas" >> "$TMP/todas"
  # Los guiones de dpkg.
  mkdir -p "$TMP/control-$n"; dpkg-deb -e "$deb" "$TMP/control-$n"
  for s in postinst prerm postrm; do
    [ ! -f "$TMP/control-$n/$s" ] || sh -n "$TMP/control-$n/$s" || mal "$s no pasa sh -n"
  done
  dpkg-deb -x "$deb" "$RAIZ"
done

echo "▸ Todos juntos"
awk '{print $1}' "$TMP/todas" | sort | uniq -d > "$TMP/repetidas"
if [ -s "$TMP/repetidas" ]; then
  grep -Ff "$TMP/repetidas" "$TMP/todas" | head -10 | sed 's/^/    /'; mal "hay archivos en dos paquetes"
else echo "  ningún archivo en dos paquetes"; fi
# Lo que dpkg no ve: una ruta nuestra que, por un enlace de este sistema, cae en la carpeta de otro paquete (así
# mint-macos-escritorio pisaba los xfconf de mint-artwork por /etc/xdg/xdg-xfce → /usr/share/mint-artwork/xfce).
while read -r ruta paq; do
  real="$(realpath -m "$(dirname "$ruta")")/$(basename "$ruta")"
  [ "$real" = "$ruta" ] && continue
  dueno="$(dpkg -S "$real" 2>/dev/null | cut -d: -f1 | head -n 1 || true)"
  printf '    %s (%s) cae en %s%s\n' "$ruta" "$paq" "$real" "${dueno:+, que es de $dueno}"
  ENLACES=1
done < "$TMP/todas"
[ -z "${ENLACES:-}" ] && echo "  ninguna ruta cae por un enlace en otra carpeta" || mal "hay rutas que pasan por un enlace del sistema"
# Los enlaces, dentro de la raíz falsa.
while IFS= read -r -d '' l; do
  destino="$(readlink "$l")"
  case "$destino" in /*) objetivo="$RAIZ$destino" ;; *) objetivo="$(dirname "$l")/$destino" ;; esac
  [ -e "$objetivo" ] || mal "el enlace ${l#"$RAIZ"} → $destino no cae en nada"
done < <(find "$RAIZ" -type l -print0)
# Las librerías de cada ELF, con las de los paquetes primero (lo que pasaría con ldconfig).
LIBS="$RAIZ/usr/local/lib:$RAIZ/usr/local/lib/x86_64-linux-gnu:$RAIZ/usr/local/lib/x86_64-linux-gnu/plank"
ELFS=0
while IFS= read -r -d '' f; do
  head -c4 "$f" | grep -q 'ELF' || continue  # una línea
  ELFS=$((ELFS + 1))
  faltan="$(LD_LIBRARY_PATH="$LIBS" ldd "$f" 2>/dev/null | grep 'not found' || true)"
  [ -z "$faltan" ] || mal "${f#"$RAIZ"}: $(echo "$faltan" | awk '{print $1}' | paste -sd' ')"
  casa="$(grep -aoE '/home/[a-z_][a-z0-9_-]*/[[:print:]]*' "$f" | head -1 | cut -c1-70 || true)"
  [ -z "$casa" ] || echo "  ⚠ ${f#"$RAIZ"} lleva una ruta de /home en sus textos: $casa"
done < <(find "$RAIZ" -type f -print0)
echo "  $ELFS ELF revisados con ldd"
if command -v apt-get >/dev/null; then
  if apt-get -s install "$CARPETA"/*.deb > "$TMP/apt" 2>&1; then
    echo "  apt-get -s: se instalarían $(grep -c '^Inst' "$TMP/apt") paquetes, los Depends se cumplen"
  else
    sed 's/^/    /' "$TMP/apt" | tail -15; mal "apt-get -s no los instalaría"
  fi
fi

if [ "$FALLAS" -gt 0 ]; then echo "✗ $FALLAS problemas"; exit 1; fi
echo "✓ todo bien"
