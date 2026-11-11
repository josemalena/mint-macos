# lib/destino.sh — dónde instala cada pieza de mint-macos. Lo cargan los instalar.sh:
#
#   source "$AQUI/../lib/destino.sh"
#
# MINT_MACOS_DESTINO=usuario (por omisión, lo de siempre: ~/.local, ~/.config, gsettings, systemctl --user)
# MINT_MACOS_DESTINO=sistema (la imagen: /usr/local, /etc/xdg, /etc/skel, los esquemas por defecto)
# MINT_MACOS_RAIZ=/ruta      solo con «sistema»: la raíz donde se escribe (el chroot visto desde
#                            fuera). Dentro del chroot va vacía.
#
# Cada ruta viene en dos: D_* es DÓNDE se copia (con la raíz delante) y R_* es la ruta de verdad,
# la que se escribe dentro de un .desktop, un .service o un guion (sin la raíz). En «usuario» son
# iguales. Nunca escribir una D_* dentro de un archivo: en la imagen apuntaría al chroot.
#
#   ajuste ESQUEMA CLAVE VALOR      usuario: gsettings set · sistema: una línea del .gschema.override
#                                   (zz_mint-macos: va después del mint-artwork de Mint, que si no le gana;
#                                   los esquemas de /usr/local, Fynder y Muelle, en el override de /usr/local)
#   ajuste_ruta RUTA CLAVE VALOR    para las rutas de dconf de un esquema reubicable (el Dock, los atajos
#                                   propios) o un árbol entero: usuario: dconf write · sistema: el keyfile
#                                   de la base de sistema /etc/dconf/db/mint-macos.d (dconf update al instalar)
#   ajuste_ruta_lista RUTA CLAVE ELEMENTO
#                                   agrega ELEMENTO a la lista RUTA/CLAVE sin repetirlo (custom-list)
#   marcar_activo NOMBRE            el marcador de un residente o de la versión en Vala (ventanas,
#                                   preferencias-vala…): usuario: ~/.config/mint-macos/NOMBRE.activo ·
#                                   sistema: /usr/local/share/mint-macos/activo/NOMBRE, para todos
#   unidad_usuario enable|start|restart|stop UNIDAD…
#                                   usuario: systemctl --user · sistema: solo enable, global (--global)
#   es_sistema                      verdadero en «sistema»
#   COMO_ROOT                       «sudo» en usuario, vacío en sistema (la imagen ya corre como root)

MINT_MACOS_DESTINO="${MINT_MACOS_DESTINO:-usuario}"
case "$MINT_MACOS_DESTINO" in
  usuario)
    _datos="${XDG_DATA_HOME:-$HOME/.local/share}"; _conf="${XDG_CONFIG_HOME:-$HOME/.config}"
    R_BIN="$HOME/.local/bin"; R_LIB="$HOME/.local/lib/mint-macos"; R_DATOS="$_datos"; R_CONF="$_conf"
    R_AUTOARRANQUE="$_conf/autostart"; R_SYSTEMD_USUARIO="$_conf/systemd/user"; R_DBUS="$_datos/dbus-1/services"
    R_APPS="$_datos/applications"; R_ICONOS="$_datos/icons"; R_TEMAS="$_datos/themes"
    R_CINNAMON="$_datos/cinnamon"
    R_XDG="$_conf"; R_SYSTEMD_SISTEMA=""; R_ENTORNO="$_conf/environment.d"
    RAIZ=""; COMO_ROOT="sudo"
    ;;
  sistema)
    R_BIN="/usr/local/bin"; R_LIB="/usr/local/lib/mint-macos"; R_DATOS="/usr/local/share"
    # La configuración de cada usuario nuevo nace de /etc/skel (la de los que ya existen no se toca).
    R_CONF="/etc/skel/.config"
    R_AUTOARRANQUE="/etc/xdg/autostart"; R_SYSTEMD_USUARIO="/usr/local/lib/systemd/user"
    R_DBUS="/usr/local/share/dbus-1/services"; R_APPS="/usr/local/share/applications"
    R_ICONOS="/usr/share/icons"; R_TEMAS="/usr/share/themes"
    # Cinnamon busca applets, extensiones y desklets solo en /usr/share/cinnamon y en el home.
    R_CINNAMON="/usr/share/cinnamon"
    # /etc/xdg: mimeapps.list, xdg-cinnamon/autostart (tapa un autoarranque de otro paquete solo en Cinnamon:
    # XDG_CONFIG_DIRS=/etc/xdg/xdg-cinnamon:/etc/xdg). Las unidades de sistema y el entorno de systemd --user,
    # en /usr/local/lib (están en las rutas de búsqueda de systemd).
    R_XDG="/etc/xdg"; R_SYSTEMD_SISTEMA="/usr/local/lib/systemd/system"; R_ENTORNO="/usr/local/lib/environment.d"
    RAIZ="${MINT_MACOS_RAIZ:-}"; COMO_ROOT=""
    [ "$(id -u)" = 0 ] || [ -n "$RAIZ" ] || { echo "✗ MINT_MACOS_DESTINO=sistema sin raíz: corre como root (dentro del chroot)" >&2; exit 1; }
    ;;
  *) echo "✗ MINT_MACOS_DESTINO=$MINT_MACOS_DESTINO: usuario o sistema" >&2; exit 1 ;;
esac
for _v in BIN LIB DATOS CONF AUTOARRANQUE SYSTEMD_USUARIO DBUS APPS ICONOS TEMAS CINNAMON XDG SYSTEMD_SISTEMA ENTORNO; do
  eval "D_$_v=\"\$RAIZ\$R_$_v\""
done
unset _v _datos _conf
# Los valores por defecto de los esquemas en la imagen (se compilan al final con glib-compile-schemas).
# glib-compile-schemas aplica los override en orden de nombre y el último gana: «90_» quedaba antes que el
# mint-artwork.gschema.override de Mint, que pone su tema, sus íconos y sus botones (11-11-2026). Por eso «zz_».
# Un override solo vale en la carpeta donde está el esquema: los de Fynder y Muelle están en /usr/local.
D_OVERRIDE="$RAIZ/usr/share/glib-2.0/schemas/zz_mint-macos.gschema.override"
D_OVERRIDE_LOCAL="$RAIZ/usr/local/share/glib-2.0/schemas/zz_mint-macos.gschema.override"
# La base de dconf de sistema: el perfil «user» la pone debajo de la del usuario (lo que el usuario cambia
# gana; lo que no, sale de aquí). Para las rutas que un override no alcanza (esquemas reubicables).
D_DCONF_PERFIL="$RAIZ/etc/dconf/profile/user"
D_DCONF_KEYFILE="$RAIZ/etc/dconf/db/mint-macos.d/50-mint-macos"
D_ACTIVO="$RAIZ/usr/local/share/mint-macos/activo"

es_sistema() { [ "$MINT_MACOS_DESTINO" = sistema ]; }

ajuste() { # esquema clave valor (el valor en GVariant, como lo toma gsettings set)
  if ! es_sistema; then gsettings set "$1" "$2" "$3"; return; fi
  local o="$D_OVERRIDE"
  case "$1" in io.github.josemalena.*|org.mintmacos.*) o="$D_OVERRIDE_LOCAL" ;; esac
  _keyfile "$o" "$1" "$2" "$3"
}

# _keyfile ARCHIVO SECCIÓN CLAVE VALOR: pone la clave en la sección (la crea; una clave repetida se reemplaza).
# Con MODO=lista, VALOR es un elemento que se agrega a la lista de la clave sin repetirlo.
_keyfile() {
  mkdir -p "$(dirname "$1")"; touch "$1"
  python3 -I - "$1" "$2" "$3" "$4" "${MODO:-}" <<'PY'
import ast, sys
ruta, esq, clave, valor, modo = sys.argv[1:6]
secciones, orden, actual = {}, [], None
for linea in open(ruta, encoding='utf-8').read().splitlines():
    if linea.startswith('[') and linea.endswith(']'):
        actual = linea[1:-1]
        if actual not in secciones: secciones[actual] = {}; orden.append(actual)
    elif '=' in linea and actual:
        k, v = linea.split('=', 1); secciones[actual][k.strip()] = v.strip()
if esq not in secciones: secciones[esq] = {}; orden.append(esq)
if modo == 'lista':
    viejo = secciones[esq].get(clave, '@as []').replace('@as ', '')
    lista = ast.literal_eval(viejo) if viejo.strip() else []
    if valor not in lista: lista.append(valor)
    valor = '[' + ', '.join("'%s'" % e.replace("'", "\\'") for e in lista) + ']'
secciones[esq][clave] = valor
with open(ruta, 'w', encoding='utf-8') as f:
    for s in orden:
        f.write('[%s]\n' % s)
        for k, v in secciones[s].items(): f.write('%s=%s\n' % (k, v))
        f.write('\n')
PY
}

ajuste_ruta() { # /ruta/de/dconf/ clave valor
  local r="${1%/}"; r="${r#/}"
  if ! es_sistema; then dconf write "/$r/$2" "$3"; return; fi
  _perfil_dconf
  _keyfile "$D_DCONF_KEYFILE" "$r" "$2" "$3"
}

ajuste_ruta_lista() { # /ruta/de/dconf/ clave elemento
  local r="${1%/}"; r="${r#/}"
  if ! es_sistema; then
    local nueva
    nueva="$(python3 -I -c 'import ast,sys; t=sys.argv[1].replace("@as ","").strip(); l=ast.literal_eval(t) if t else []; e=sys.argv[2]; l+=[e] if e not in l else []; print(str(l))' "$(dconf read "/$r/$2")" "$3")"
    dconf write "/$r/$2" "$nueva"; return
  fi
  _perfil_dconf
  MODO=lista _keyfile "$D_DCONF_KEYFILE" "$r" "$2" "$3"
}

# El perfil «user» con la base de sistema de mint-macos. Mint no trae /etc/dconf/profile/user (sin él, dconf usa
# solo la base del usuario); si otro ya lo puso, se le agrega la línea en vez de pisarlo.
_perfil_dconf() {
  mkdir -p "$(dirname "$D_DCONF_PERFIL")"
  if [ ! -s "$D_DCONF_PERFIL" ]; then printf 'user-db:user\nsystem-db:mint-macos\n' > "$D_DCONF_PERFIL"
  elif ! grep -qx 'system-db:mint-macos' "$D_DCONF_PERFIL"; then echo 'system-db:mint-macos' >> "$D_DCONF_PERFIL"; fi
}

# cargar_dconf /BASE/ ARCHIVO: un volcado de «dconf dump /BASE/» (secciones relativas a BASE). usuario: dconf load ·
# sistema: cada clave a la base de sistema, con la misma regla que ajuste_ruta.
cargar_dconf() {
  local base="${1%/}"; base="${base#/}"
  if ! es_sistema; then dconf load "/$base/" < "$2"; return; fi
  _perfil_dconf
  mkdir -p "$(dirname "$D_DCONF_KEYFILE")"; touch "$D_DCONF_KEYFILE"
  python3 -I - "$D_DCONF_KEYFILE" "$base" "$2" <<'PY2'
import sys
destino, base, volcado = sys.argv[1:4]
def leer(ruta):
    secciones, orden, actual = {}, [], None
    for linea in open(ruta, encoding='utf-8').read().splitlines():
        if linea.startswith('[') and linea.endswith(']'):
            actual = linea[1:-1]
            if actual not in secciones: secciones[actual] = {}; orden.append(actual)
        elif '=' in linea and actual is not None:
            k, v = linea.split('=', 1); secciones[actual][k.strip()] = v.strip()
    return secciones, orden
dest, orden = leer(destino)
vol, orden_vol = leer(volcado)
for sec in orden_vol:
    nombre = base if sec == '/' else base + '/' + sec.strip('/')
    if nombre not in dest: dest[nombre] = {}; orden.append(nombre)
    dest[nombre].update(vol[sec])
with open(destino, 'w', encoding='utf-8') as f:
    for sec in orden:
        f.write('[%s]\n' % sec)
        for k, v in dest[sec].items(): f.write('%s=%s\n' % (k, v))
        f.write('\n')
PY2
}

marcar_activo() { # nombre (ventanas, preferencias-vala, launchpad-vala, captura-vala)
  if ! es_sistema; then mkdir -p "$HOME/.config/mint-macos"; : > "$HOME/.config/mint-macos/$1.activo"; return; fi
  mkdir -p "$D_ACTIVO"; : > "$D_ACTIVO/$1"
}

unidad_usuario() { # enable|start|restart|stop|disable unidad…
  local accion="$1"; shift
  if ! es_sistema; then systemctl --user "$accion" "$@"; return; fi
  # En la imagen no hay sesión: solo cuenta habilitarla para todos (default.target.wants global).
  case "$accion" in
    enable|disable) systemctl ${RAIZ:+--root="$RAIZ"} --global "$accion" "$@" ;;
    *) : ;;
  esac
}
