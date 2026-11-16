#!/bin/bash
# El lado de las apps del menú global: que cada app publique su menú para que
# la barra (applets/globalmenu@macos) lo pinte arriba, como en macOS.
#
#   ./instalar.sh            el registrador, como servicio de usuario. Seguro:
#                            ninguna app esconde su barra por esto solo, salvo
#                            las que ya publican por DBusMenu (Edge, Chrome,
#                            Electron), que la barra ya lee.
#   ./instalar.sh --sesion   además, las variables de la sesión y la opción de
#                            Firefox y Thunderbird. Solo cuando la barra pinte
#                            los dos caminos (DBusMenu y GMenuModel): las apps
#                            esconden su barra al publicar, y sin barra arriba
#                            José se queda sin menús. Pide cerrar sesión.
#   ./instalar.sh --python   (con o sin --sesion) el registrador de Python aunque
#                            esté compilado el de Rust: la vuelta atrás.
#
# Cada corrida respalda primero en ~/.local/share/respaldos/menu-global-<fecha>/
# y deja ahí volver.sh, que deja todo como estaba.
#
# Lo que cubre y lo que no está en LEEME.md.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
SESION=false
PYTHON=false
for a in "$@"; do
  case "$a" in
    --sesion) SESION=true ;;
    --python) PYTHON=true ;;
  esac
done
source "$AQUI/../lib/destino.sh"

# En modo sistema (sapOS; lo corre armar-debs.sh para mint-macos-escritorio): lo mismo que --sesion, para todos y sin
# tocar ningún home. El registrador como unidad de usuario habilitada para todos; las variables de la sesión en
# /etc/X11/Xsession.d (las lee la sesión X de Cinnamon y de Xfce) y en environment.d (systemd --user); Firefox y
# Thunderbird por sus preferencias de sistema; las exclusiones y el menú de Fynder, en el override.
if es_sistema; then
  RUST="$AQUI/../rust/target/release/mint-macos-registrador"
  install -D -m 755 "$AQUI/registrador.py" "$D_LIB/menu-global/registrador.py"
  if ! $PYTHON && [ -x "$RUST" ]; then
    install -D -m 755 "$RUST" "$D_LIB/mint-macos-registrador"; EJECUTAR="$R_LIB/mint-macos-registrador"
  else
    EJECUTAR="/usr/bin/python3 $R_LIB/menu-global/registrador.py"
  fi
  install -d "$D_SYSTEMD_USUARIO" "$D_DBUS"
  cat > "$D_SYSTEMD_USUARIO/appmenu-registrador.service" <<EOF
[Unit]
Description=Registrador del menú global (com.canonical.AppMenu.Registrar)
# Para cuentas de personas: en sapOS la unidad es global (--global) y sin esto corría también en la del greeter (lightdm).
ConditionUser=!@system

[Service]
Type=dbus
BusName=com.canonical.AppMenu.Registrar
ExecStart=$EJECUTAR
Restart=on-failure
EOF
  # /usr/local/share/dbus-1 va antes que /usr/share/dbus-1 (XDG_DATA_DIRS): le gana al appmenu-registrar de Mint.
  cat > "$D_DBUS/com.canonical.AppMenu.Registrar.service" <<EOF
[D-BUS Service]
Name=com.canonical.AppMenu.Registrar
Exec=$EJECUTAR
SystemdService=appmenu-registrador.service
EOF
  # Lo arranca la sesión gráfica (Cinnamon o Xfce), no default.target: con default.target arrancaba con cualquier user@,
  # también entrando por ssh y sin pantalla (MacBook5,1, 16-11-2026). Ninguna de las dos sesiones llega a
  # graphical-session.target, así que se arranca con un autoarranque. La activación por D-Bus de arriba se queda como red,
  # pero sola no alcanza: Qt mira una sola vez, al abrir, si el nombre tiene dueño. Sin X-GNOME-Autostart-Phase: en Cinnamon
  # la fase Initialization puede frenar la entrada hasta 30 s esperando al proceso (Mint-Macos).
  install -d "$D_AUTOARRANQUE"
  cat > "$D_AUTOARRANQUE/mint-macos-registrador.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=mint-macos: registrador del menú global
Exec=systemctl --user start appmenu-registrador.service
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
  # Las exclusiones (LEEME.md): las del esquema de Mint más las nuestras.
  ESQ=/usr/share/glib-2.0/schemas/org.appmenu.gtk-module.gschema.xml
  ajuste org.appmenu.gtk-module blacklist "$(python3 -I - "$ESQ" libreoffice soffice gimp gimp-2.10 <<'PY2'
import ast, re, sys
lista = []
try:
    xml = open(sys.argv[1], encoding='utf-8').read()
    m = re.search(r'<key name="blacklist"[^>]*>.*?<default>(.*?)</default>', xml, re.S)
    if m: lista = ast.literal_eval(m.group(1).strip())
except FileNotFoundError:
    pass
for n in sys.argv[2:]:
    if n not in lista: lista.append(n)
print(str(lista))
PY2
)"
  ajuste io.github.josemalena.fynder.preferences global-menu true
  install -d "$RAIZ/etc/X11/Xsession.d" "$D_ENTORNO"
  cat > "$RAIZ/etc/X11/Xsession.d/95mint-macos-menu-global" <<'EOF'
# Menú global de mint-macos (menu-global/instalar.sh, modo sistema): que las apps publiquen su menú para la barra.
case ":${GTK_MODULES:-}:" in *:appmenu-gtk-module:*) ;; *) GTK_MODULES="${GTK_MODULES:+$GTK_MODULES:}appmenu-gtk-module" ;; esac
export GTK_MODULES
export UBUNTU_MENUPROXY=1
export QT_QPA_PLATFORMTHEME=gnome
EOF
  cat > "$D_ENTORNO/90-mint-macos-menu-global.conf" <<'EOF'
# Menú global (mint-macos/menu-global/instalar.sh, modo sistema).
GTK_MODULES=${GTK_MODULES:+$GTK_MODULES:}appmenu-gtk-module
UBUNTU_MENUPROXY=1
QT_QPA_PLATFORMTHEME=gnome
EOF
  for d in firefox thunderbird; do
    install -d "$RAIZ/usr/lib/$d/defaults/pref"
    printf '// Menú global de mint-macos (menu-global/instalar.sh)\npref("widget.gtk.global-menu.enabled", true);\n' \
      > "$RAIZ/usr/lib/$d/defaults/pref/mint-macos-menu-global.js"
  done
  echo "Menú global para todos: registrador $(basename "${EJECUTAR##* }"), variables de la sesión, Firefox, Thunderbird y Fynder."
  exit 0
fi

LIB="$HOME/.local/lib/menu-global"
UNIDADES="$HOME/.config/systemd/user"
DBUS_SERVICIOS="$HOME/.local/share/dbus-1/services"
RESPALDO="$HOME/.local/share/respaldos/menu-global-$(date +%Y%m%d-%H%M%S)"

FF_PERFILES="$HOME/.config/mozilla/firefox"
TB_PERFILES="$HOME/.thunderbird"

# El perfil que de verdad abre cada uno: el Default de installs.ini.
perfil_en_uso() { # carpeta
  local ini="$1/installs.ini"
  [ -f "$ini" ] || return 0
  local p; p="$(grep -m1 '^Default=' "$ini" | cut -d= -f2-)"
  [ -n "$p" ] && [ -d "$1/$p" ] && echo "$1/$p" || true
}
FF_PERFIL="$(perfil_en_uso "$FF_PERFILES")"
TB_PERFIL="$(perfil_en_uso "$TB_PERFILES")"

# --- Respaldo -------------------------------------------------------------
mkdir -p "$RESPALDO"
respaldar() { # ruta nombre-en-el-respaldo
  if [ -e "$1" ]; then cp -a "$1" "$RESPALDO/$2"; else touch "$RESPALDO/$2.no-existia"; fi
}
respaldar "$HOME/.xsessionrc" xsessionrc
respaldar "$HOME/.config/environment.d/menu-global.conf" menu-global.conf
respaldar "$UNIDADES/appmenu-registrador.service" appmenu-registrador.service
respaldar "$DBUS_SERVICIOS/com.canonical.AppMenu.Registrar.service" dbus-registrar.service
[ -n "$FF_PERFIL" ] && respaldar "$FF_PERFIL/user.js" firefox-user.js
[ -n "$TB_PERFIL" ] && respaldar "$TB_PERFIL/user.js" thunderbird-user.js
gsettings get org.appmenu.gtk-module blacklist > "$RESPALDO/blacklist.txt" 2>/dev/null || true
FYNDER_GM=/io/github/josemalena/fynder/preferences/global-menu
dconf read "$FYNDER_GM" > "$RESPALDO/fynder-global-menu.txt" 2>/dev/null || true

cat > "$RESPALDO/volver.sh" <<EOF
#!/bin/bash
# Deja el menú global como estaba antes de $(date '+%d-%m-%Y %H:%M').
set -u
R="$RESPALDO"
reponer() { # nombre-en-el-respaldo ruta
  if [ -e "\$R/\$1.no-existia" ]; then rm -f "\$2"; elif [ -e "\$R/\$1" ]; then cp -a "\$R/\$1" "\$2"; fi
}
systemctl --user disable --now appmenu-registrador.service 2>/dev/null
reponer xsessionrc "$HOME/.xsessionrc"
reponer menu-global.conf "$HOME/.config/environment.d/menu-global.conf"
reponer appmenu-registrador.service "$UNIDADES/appmenu-registrador.service"
reponer dbus-registrar.service "$DBUS_SERVICIOS/com.canonical.AppMenu.Registrar.service"
$( [ -n "$FF_PERFIL" ] && echo "reponer firefox-user.js \"$FF_PERFIL/user.js\"" )
$( [ -n "$TB_PERFIL" ] && echo "reponer thunderbird-user.js \"$TB_PERFIL/user.js\"" )
[ -s "\$R/blacklist.txt" ] && gsettings set org.appmenu.gtk-module blacklist "\$(cat "\$R/blacklist.txt")"
if [ -s "\$R/fynder-global-menu.txt" ]; then dconf write $FYNDER_GM "\$(cat "\$R/fynder-global-menu.txt")"; else dconf reset $FYNDER_GM; fi
systemctl --user daemon-reload
[ -f "$UNIDADES/appmenu-registrador.service" ] && systemctl --user enable --now appmenu-registrador.service
echo "Listo. Las variables de la sesión vuelven al cerrar sesión y entrar de nuevo;"
echo "Firefox y Thunderbird, al reiniciarlos."
EOF
chmod +x "$RESPALDO/volver.sh"

# --- El registrador -------------------------------------------------------
# El de Mint (appmenu-registrar) se cierra solo a los segundos y pierde los
# registros; este vive toda la sesión. La activación por D-Bus apunta aquí
# (los servicios de ~/.local/share/dbus-1 mandan sobre los de /usr/share).
mkdir -p "$LIB" "$UNIDADES" "$DBUS_SERVICIOS"
install -m 755 "$AQUI/registrador.py" "$LIB/registrador.py"
# El de Rust (rust/registrador, mismo comportamiento, 17-10-2026; 3 MB contra 21 del
# Python) si está compilado: cd rust && cargo build --release. Se copia junto al
# Python, que se queda instalado para volver con --python.
RUST="$AQUI/../rust/target/release/mint-macos-registrador"
if ! $PYTHON && [ -x "$RUST" ]; then
  install -m 755 "$RUST" "$LIB/mint-macos-registrador"
  EJECUTAR="$LIB/mint-macos-registrador"; echo "  registrador: Rust"
else
  EJECUTAR="/usr/bin/python3 $LIB/registrador.py"; echo "  registrador: Python"
fi
cat > "$UNIDADES/appmenu-registrador.service" <<EOF
[Unit]
Description=Registrador del menú global (com.canonical.AppMenu.Registrar)
# Para cuentas de personas: en sapOS la unidad es global (--global) y sin esto corría también en la del greeter (lightdm).
ConditionUser=!@system

[Service]
Type=dbus
BusName=com.canonical.AppMenu.Registrar
ExecStart=$EJECUTAR
Restart=on-failure

[Install]
WantedBy=default.target
EOF
cat > "$DBUS_SERVICIOS/com.canonical.AppMenu.Registrar.service" <<EOF
[D-BUS Service]
Name=com.canonical.AppMenu.Registrar
Exec=$EJECUTAR
SystemdService=appmenu-registrador.service
EOF
systemctl --user daemon-reload
systemctl --user enable appmenu-registrador.service >/dev/null 2>&1
# Si corre otro (el de Mint, activado por la barra), el nuestro le quita el
# nombre al arrancar; las apps vuelven a registrarse al ver el cambio.
systemctl --user restart appmenu-registrador.service
echo "Menú global: registrador corriendo ($(systemctl --user is-active appmenu-registrador.service))."

# --- Apps GTK que no deben publicar ---------------------------------------
# Ver LEEME.md, «Exclusiones». Se agregan a la lista del módulo sin quitar las
# que trae.
EXCLUIR=(libreoffice soffice gimp gimp-2.10)
actual="$(gsettings get org.appmenu.gtk-module blacklist 2>/dev/null || echo "@as []")"
nueva="$(python3 - "$actual" "${EXCLUIR[@]}" <<'PY'
import ast, sys
txt = sys.argv[1].replace("@as ", "")
lista = ast.literal_eval(txt) if txt.strip() else []
for n in sys.argv[2:]:
    if n not in lista:
        lista.append(n)
print(str(lista))
PY
)"
gsettings set org.appmenu.gtk-module blacklist "$nueva"

if ! $SESION; then
  echo "Sin --sesion: las variables y Firefox/Thunderbird quedan como estaban."
  echo "Respaldo y vuelta atrás: $RESPALDO/volver.sh"
  exit 0
fi

# --- Variables de la sesión -----------------------------------------------
# ~/.xsessionrc lo lee la sesión X de Mint (Xsession.d/40x11-common_xsessionrc)
# antes de arrancar Cinnamon: de ahí lo heredan las apps del menú y del dock.
# environment.d cubre lo que arranca systemd --user (activación por D-Bus).
#   GTK_MODULES           appmenu-gtk-module: GTK2 y GTK3 publican GMenuModel.
#   UBUNTU_MENUPROXY=1    el mismo módulo lo pide para esconder la barra.
#   QT_QPA_PLATFORMTHEME  gnome: Qt 5.15 publica por DBusMenu. Con gtk3 NO
#                         publica (probado con keditbookmarks el 10-10-2026).
MARCA_I="# >>> menú global (mint-macos/menu-global) >>>"
MARCA_F="# <<< menú global <<<"
touch "$HOME/.xsessionrc"
# Quita el bloque de una corrida anterior (comparación exacta: la marca lleva
# «/» y «#», que un sed tomaría por delimitadores).
awk -v i="$MARCA_I" -v f="$MARCA_F" '$0 == i {fuera=1} !fuera {print} $0 == f {fuera=0}' \
  "$HOME/.xsessionrc" > "$HOME/.xsessionrc.nuevo" && mv "$HOME/.xsessionrc.nuevo" "$HOME/.xsessionrc"
cat >> "$HOME/.xsessionrc" <<EOF
$MARCA_I
case ":\${GTK_MODULES:-}:" in *:appmenu-gtk-module:*) ;; *) export GTK_MODULES="\${GTK_MODULES:+\$GTK_MODULES:}appmenu-gtk-module" ;; esac
export UBUNTU_MENUPROXY=1
export QT_QPA_PLATFORMTHEME=gnome
$MARCA_F
EOF
mkdir -p "$HOME/.config/environment.d"
cat > "$HOME/.config/environment.d/menu-global.conf" <<'EOF'
# Menú global (mint-macos/menu-global/instalar.sh --sesion).
GTK_MODULES=${GTK_MODULES:+$GTK_MODULES:}appmenu-gtk-module
UBUNTU_MENUPROXY=1
QT_QPA_PLATFORMTHEME=gnome
EOF

# --- Firefox y Thunderbird ------------------------------------------------
# Los dos (builds de Mint, 157 y 153) traen el menú global nativo apagado.
poner_pref() { # perfil
  [ -n "$1" ] || return 0
  local f="$1/user.js" l='user_pref("widget.gtk.global-menu.enabled", true);'
  touch "$f"
  grep -qF "$l" "$f" || echo "$l" >> "$f"
}
poner_pref "$FF_PERFIL"
poner_pref "$TB_PERFIL"

# Fynder publica su menú solo con su ajuste global-menu, que viene apagado: aquí
# estaba encendido a mano y en la iMac no salía el menú de Fynder (15-10-2026).
dconf write "$FYNDER_GM" true
echo "Menú global encendido para la sesión: hace falta cerrar sesión y entrar."
echo "Firefox y Thunderbird lo toman al reiniciarlos."
echo "Respaldo y vuelta atrás: $RESPALDO/volver.sh"
