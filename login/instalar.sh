#!/usr/bin/env bash
# La pantalla de inicio de sesión de macOS Catalina: instala slick-greeter-mac
# (el fork de slick-greeter de mint-macos) al lado del slick-greeter de Mint.
# Necesita sudo: todo lo de aquí es del sistema.
#
#   sudo login/instalar.sh [--fuente DIR]   instala, SIN cambiar el login
#   sudo login/instalar.sh --activar        además, lo pone como pantalla de inicio
#   sudo login/instalar.sh --deshacer       quita todo y vuelve al de Mint
#
#   --fuente  una carpeta con el fork, para probar cambios sin publicar. Sin
#             ella se clona josemalena/mint-macos-greeter en el hash fijo de
#             GREETER_HASH (lo que se instala es lo que se probó), en
#             ~/.cache/mint-macos/src/mint-macos-greeter del usuario.
#
# Antes, sin sudo: ./desde-mac.sh --login (el fondo y la foto de la Mac en
# ~/.local/share/constanza/login) y las SF en ~/.local/share/fonts.
# Después, sin sudo: login/bloqueo.sh, para bloquear con esta misma pantalla.
#
# La vuelta atrás es UN archivo, /etc/lightdm/lightdm.conf.d/90-mint-macos-login.conf,
# y un comando que se instala primero: si la pantalla de inicio no sale,
# Ctrl+Alt+F2, entrar y
#     sudo login-mac-revertir
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
MINT_MACOS="$(dirname "$AQUI")"
# GREETER_REPO y GREETER_HASH: el manifiesto.
source "$MINT_MACOS/versiones.sh"
FUENTE=""
ACCION=instalar
while [ $# -gt 0 ]; do
  case "$1" in
    --fuente) FUENTE="$2"; shift 2 ;;
    --activar) ACCION=activar; shift ;;
    --deshacer) ACCION=deshacer; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "opción desconocida: $1" >&2; exit 2 ;;
  esac
done

BINARIO=/usr/local/sbin/slick-greeter-mac
DESKTOP=/usr/local/share/xgreeters/slick-greeter-mac.desktop
DATOS=/usr/local/share/slick-greeter-mac
CONF=/etc/lightdm/slick-greeter-mac.conf
ACTIVA=/etc/lightdm/lightdm.conf.d/90-mint-macos-login.conf
REVERTIR=/usr/local/sbin/login-mac-revertir
FONDOS=/var/lib/mint-macos/login-fondos
FUENTES=/usr/local/share/fonts/mint-macos
CURSORES_SIS=/usr/share/icons/Constanza-cursors
source "$MINT_MACOS/lib/destino.sh"
# En modo sistema (sapOS; armar-debs.sh, sobre una raíz falsa y sin root): el greeter ya viene en mint-macos-greeter. Aquí
# su configuración sin nada de la Mac (el fondo gris, Constanza, Inter y el cursor WhiteSur), la carpeta de los fondos
# de cada usuario (systemd-tmpfiles) con su exportador (login/fondo.sh, un servicio de usuario) y la activación, que es UN archivo (lo quita greeter.prerm, y login-mac-revertir
# desde una consola si la pantalla de inicio no sale). mint-macos-escritorio depende de mint-macos-greeter: la activación
# nunca queda apuntando a un greeter que no está.
if es_sistema; then
  install -d "$RAIZ/etc/lightdm/lightdm.conf.d" "$RAIZ/usr/local/sbin" "$RAIZ/usr/local/lib/tmpfiles.d"
  cat > "$RAIZ$CONF" <<CONF
# slick-greeter-mac (mint-macos, login/instalar.sh en modo sistema: sapOS). La del slick-greeter de Mint es
# /etc/lightdm/slick-greeter.conf y no se toca.
[Greeter]
# El fondo de escritorio de la persona, como en la Mac (José, 12-11-2026): lo deja cada sesión en fondos-usuario
# (login/fondo.sh) y el greeter lo revisa antes de usarlo. Sin él, gris liso #3D3D3D, como el escritorio: el greeter
# toma un color en background.
background=#3D3D3D
fondos-usuario=$FONDOS
background-color=#3D3D3D
draw-user-backgrounds=false
draw-grid=false
theme-name=Constanza-Oscuro
icon-theme-name=Constanza
cursor-theme-name=WhiteSur-cursors
font-name=Inter 10
xft-antialias=true
xft-hintstyle=hintnone
show-hostname=false
# La batería (show-power) y el Wi-Fi a la derecha, con el teclado y la hora, como el login de la Mac.
show-power=true
show-a11y=false
show-keyboard=true
show-clock=true
show-quit=false
clock-format=%a %-d %b  %-I:%M %p
CONF
  # 1777, como /tmp: cada cuenta crea el suyo (las de la ISO nacen después) y nadie borra el de otra. Que el archivo
  # sea de su dueño, normal y de tamaño sensato lo revisa el greeter (login-mac.vala, copia_segura).
  printf '# Los fondos de cada usuario para el login y el bloqueo (login/instalar.sh, modo sistema)\nd %s 1777 root root -\n' "$FONDOS" \
    > "$RAIZ/usr/local/lib/tmpfiles.d/mint-macos-login.conf"
  printf '#!/bin/sh\n# Vuelve a la pantalla de inicio de Mint (mint-macos). Desde una consola: sudo login-mac-revertir\nrm -f %s && echo "Listo: el próximo inicio es con el de Mint."\n' "$ACTIVA" \
    > "$RAIZ$REVERTIR"
  chmod 755 "$RAIZ$REVERTIR"
  if [ "${LOGIN_ACTIVAR:-1}" = 1 ]; then
    printf '# mint-macos: la pantalla de inicio de Catalina. Para volver al de Mint:\n#   sudo login-mac-revertir   (o borrar este archivo)\n[Seat:*]\ngreeter-session=slick-greeter-mac\n' \
      > "$RAIZ$ACTIVA"
    echo "Pantalla de inicio de Catalina: configurada y activa (LOGIN_ACTIVAR=0 la deja sin activar)"
  else
    echo "Pantalla de inicio de Catalina: configurada, sin activar"
  fi
  # El bloqueo dentro de la sesión con mac-bloqueo (mint-macos-nativo), lo de «bloqueo.sh --en-sesion» para todos:
  # ⌃⌘Q, Lock Screen, la esquina y la suspensión por custom-screensaver-command (con él, el demonio de
  # cinnamon-screensaver se va solo); la inactividad, por xss-lock con el idle-delay de Cinnamon; y el vigilante que
  # relanza la pantalla si cae mientras está bloqueado. Sin esto sapOS bloqueaba con la pantalla de Mint.
  ajuste org.cinnamon.desktop.screensaver custom-screensaver-command "'$R_BIN/mac-bloqueo'"
  install -D -m 755 "$AQUI/bloqueo-sesion.sh" "$D_LIB/login/bloqueo-sesion.sh"
  install -d "$D_AUTOARRANQUE" "$D_SYSTEMD_USUARIO"
  cat > "$D_AUTOARRANQUE/mint-macos-bloqueo.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Bloqueo de Catalina (mint-macos)
Comment=Bloquea dentro de la sesión (mac-bloqueo) por inactividad
Exec=$R_LIB/login/bloqueo-sesion.sh
OnlyShowIn=X-Cinnamon;
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
  # El vigilante lo arranca bloqueo-sesion.sh (el autoarranque de Cinnamon, que tiene DISPLAY): la sesión de Cinnamon
  # nunca llega a graphical-session.target (MacBook5,1, 12-11-2026: ni una vez en el journal), así que con
  # WantedBy=graphical-session.target no corría nunca.
  cat > "$D_SYSTEMD_USUARIO/mac-bloqueo-vigilante.service" <<EOF
[Unit]
Description=mint-macos: relanza la pantalla de bloqueo si cae mientras la sesión está bloqueada
ConditionUser=!@system

[Service]
ExecStart=$R_BIN/mac-bloqueo --vigilar
Restart=always
RestartSec=1
EOF
  echo "Bloqueo: mac-bloqueo dentro de la sesión (⌃⌘Q, inactividad con xss-lock, vigilante)"
  # El fondo de cada persona para el login: login/fondo.sh --vigilar deja la copia en $FONDOS al entrar y cada vez
  # que cambia el fondo, y --exportar otra vez al salir. ConditionUser: no corre en la sesión del greeter (lightdm).
  install -D -m 755 "$AQUI/fondo.sh" "$D_LIB/login/fondo.sh"
  cat > "$D_SYSTEMD_USUARIO/mint-macos-fondo-login.service" <<EOF
[Unit]
Description=Fondo de escritorio para la pantalla de inicio (mint-macos)
ConditionUser=!@system

[Service]
Environment=MINT_MACOS_LOGIN_FONDOS=$FONDOS
ExecStart=$R_LIB/login/fondo.sh --vigilar
ExecStop=$R_LIB/login/fondo.sh --exportar
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
  unidad_usuario enable mint-macos-fondo-login.service
  echo "Fondo del login: el de cada persona ($FONDOS), gris de respaldo"
  # El Wi-Fi del login (slick-greeter-mac, wifi-mac.vala; José, 12-11-2026): polkit deja al usuario lightdm, en la sesión
  # del greeter, buscar redes, activarlas y guardar la conexión del sistema que se elige ahí.
  install -d "$RAIZ/usr/share/polkit-1/rules.d"
  cat > "$RAIZ/usr/share/polkit-1/rules.d/60-sapos-wifi-login.rules" <<'EOF'
// sapOS (login/instalar.sh): el Wi-Fi del login (slick-greeter-mac, wifi-mac.vala), como el loginwindow de la Mac.
// Solo el usuario lightdm, en la sesión del greeter (local y activa), y solo lo de las redes: buscar, activar y guardar
// la conexión del sistema que se elige ahí. NetworkManager pide clave de administrador para guardar conexiones del
// sistema (settings.modify.system, auth_admin_keep), y en el login no hay administrador a quien pedírsela.
polkit.addRule(function(action, subject) {
    if (subject.user == "lightdm" && subject.local && subject.active &&
        (action.id == "org.freedesktop.NetworkManager.wifi.scan" ||
         action.id == "org.freedesktop.NetworkManager.network-control" ||
         action.id == "org.freedesktop.NetworkManager.settings.modify.system")) {
        return polkit.Result.YES;
    }
});
EOF
  exit 0
fi

[ "$(id -u)" -eq 0 ] || { echo "Hay que correrlo con sudo." >&2; exit 1; }
USUARIO="${SUDO_USER:-}"
[ -n "$USUARIO" ] && [ "$USUARIO" != root ] || { echo "Córrelo con sudo desde tu usuario (no como root directo)." >&2; exit 1; }
HOGAR="$(getent passwd "$USUARIO" | cut -d: -f6)"


paso() { printf '\n== %s\n' "$1"; }

if [ "$ACCION" = deshacer ]; then
  paso "Quitar slick-greeter-mac"
  rm -f "$ACTIVA" "$BINARIO" "$DESKTOP" "$CONF" "$REVERTIR"
  rm -rf "$DATOS" "$FUENTES" "$FONDOS"
  rmdir /var/lib/mint-macos 2>/dev/null || true
  if [ -d "$CURSORES_SIS" ]; then
    update-alternatives --remove x-cursor-theme "$CURSORES_SIS/cursor.theme" >/dev/null 2>&1 || true
    rm -rf "$CURSORES_SIS"
  fi
  fc-cache -f >/dev/null 2>&1 || true
  echo "  listo: el login es el slick-greeter de Mint."
  echo "  La foto de la cuenta (AccountsService) se queda; se cambia en Configuración > Cuentas."
  exit 0
fi

paso "Respaldo de /etc/lightdm"
RESPALDO="/var/backups/mint-macos/lightdm-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESPALDO"
cp -a /etc/lightdm/. "$RESPALDO/"
echo "  $RESPALDO"

paso "La vuelta atrás, antes que nada"
install -Dm755 "$AQUI/login-mac-revertir" "$REVERTIR"
echo "  $REVERTIR  (si el login no sale: Ctrl+Alt+F2 y sudo login-mac-revertir)"

paso "Paquetes: xss-lock (el bloqueo por inactividad, login/bloqueo.sh)"
if dpkg -s xss-lock >/dev/null 2>&1; then
  echo "  ya está"
else
  apt-get install -y xss-lock >/dev/null && echo "  instalado"
fi

# Con mint-macos-greeter del repo de apt de la casa (paquete/apt-cliente.sh), el binario y sus
# archivos ya los puso dpkg y se actualizan con apt: no se compila ni se copia encima (el del paquete
# puede ser más viejo), salvo con un --fuente que traiga su build de meson, para probar el fork.
DE_APT=false
if [ "$(dpkg-query -W -f='${Status}' mint-macos-greeter 2>/dev/null)" = "install ok installed" ] \
   && { [ -z "$FUENTE" ] || [ ! -f "$FUENTE/build/build.ninja" ]; }; then DE_APT=true; fi
if $DE_APT; then
  paso "slick-greeter-mac"
  echo "  del repo de apt: mint-macos-greeter $(dpkg-query -W -f='${Version}' mint-macos-greeter)"
else
  paso "slick-greeter-mac (se compila como $USUARIO si no viene ya compilado)"
  if [ -z "$FUENTE" ]; then
    FUENTE="$HOGAR/.cache/mint-macos/src/mint-macos-greeter"
    [ -d "$FUENTE/.git" ] || sudo -u "$USUARIO" git clone -q --filter=blob:none "$GREETER_REPO" "$FUENTE"
    sudo -u "$USUARIO" git -C "$FUENTE" fetch -q origin "$GREETER_HASH" 2>/dev/null || sudo -u "$USUARIO" git -C "$FUENTE" fetch -q origin
    sudo -u "$USUARIO" git -C "$FUENTE" checkout -q --detach "$GREETER_HASH"
    [ "$(sudo -u "$USUARIO" git -C "$FUENTE" rev-parse HEAD)" = "$GREETER_HASH" ] || { echo "  ✗ no quedó en $GREETER_HASH" >&2; exit 1; }
  fi
  [ -f "$FUENTE/src/login-mac.vala" ] || { echo "  ✗ $FUENTE no es el fork (falta src/login-mac.vala); usa --fuente" >&2; exit 1; }
  # El del paquete trae el binario ya compilado (paquete/compilar-sistema.sh) y ningún build de
  # meson: entonces no se compila aquí (José, 10-11-2026). Con un build de meson, se compila.
  if [ -x "$FUENTE/build/src/slick-greeter-mac" ] && [ ! -f "$FUENTE/build/build.ninja" ]; then
    echo "  ya compilado, del paquete"
  else
    if [ ! -d "$FUENTE/build" ]; then
      sudo -u "$USUARIO" meson setup "$FUENTE/build" "$FUENTE" --prefix=/usr/local >/dev/null
    fi
    sudo -u "$USUARIO" ninja -C "$FUENTE/build" >/dev/null
  fi
  # El del paquete viene sin .git (git archive): entonces, el hash del manifiesto.
  if [ -d "$FUENTE/.git" ]; then echo "  $(sudo -u "$USUARIO" git -C "$FUENTE" log --oneline -1)"
  else echo "  $FUENTE (sin .git; el paquete trae ${GREETER_HASH:0:7})"; fi

  paso "Instalar el greeter (aparte del de Mint)"
  install -Dm755 "$FUENTE/build/src/slick-greeter-mac" "$BINARIO"
  install -Dm644 "$FUENTE/data/slick-greeter-mac.desktop" "$DESKTOP"
  install -d "$DATOS"
  for f in "$FUENTE"/data/*.svg "$FUENTE"/data/*.png; do install -m644 "$f" "$DATOS/"; done
  echo "  $BINARIO"
  echo "  $DESKTOP"
fi

paso "La SF, donde el usuario lightdm la lea"
SF="$HOGAR/.local/share/fonts/san-francisco"
if [ -f "$SF/SFNS.ttf" ]; then
  install -d "$FUENTES"
  install -m644 "$SF/SFNS.ttf" "$FUENTES/"
  [ -f "$SF/SFNSItalic.ttf" ] && install -m644 "$SF/SFNSItalic.ttf" "$FUENTES/"
  fc-cache -f "$FUENTES" >/dev/null
  echo "  $FUENTES"
else
  echo "  ✗ no está $SF/SFNS.ttf: el login saldría en otra letra. Corre antes ./desde-mac.sh"
fi

paso "El fondo y la foto de la Mac"
LOCAL="$HOGAR/.local/share/constanza/login"
# El fondo es el del sistema: la pantalla de inicio sale con el escritorio de
# José y, al elegir usuario, pasa a su variante oscura. Si el escritorio es el de
# Catalina (el par claro/oscuro que saca desde-mac.sh --login) se usan los dos;
# si es otra imagen, esa misma sirve para los dos estados (no tiene variante
# oscura: no se inventa una).
FONDO_CLARO=""; FONDO_OSCURO=""
SISTEMA="$(sudo -u "$USUARIO" env DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u "$USUARIO")/bus" \
           gsettings get org.cinnamon.desktop.background picture-uri 2>/dev/null | sed "s/^'file:\/\///; s/'\$//" || true)"
if [ -n "$SISTEMA" ] && [ -f "$SISTEMA" ] && ! echo "$SISTEMA" | grep -qi catalina; then  # una línea
  convert "$SISTEMA" -resize 1920x1200^ -gravity center -extent 1920x1200 -quality 92 "$DATOS/fondo-sistema.jpg"
  FONDO_CLARO="$DATOS/fondo-sistema.jpg"; FONDO_OSCURO="$FONDO_CLARO"
  echo "  fondo del sistema ($SISTEMA): $FONDO_CLARO, sin variante oscura"
elif [ -f "$LOCAL/fondo-claro.jpg" ] && [ -f "$LOCAL/fondo-oscuro.jpg" ]; then
  install -m644 "$LOCAL/fondo-claro.jpg" "$LOCAL/fondo-oscuro.jpg" "$DATOS/"
  FONDO_CLARO="$DATOS/fondo-claro.jpg"; FONDO_OSCURO="$DATOS/fondo-oscuro.jpg"
  echo "  fondos de Catalina: claro para la lista, oscuro al elegir"
else
  echo "  ✗ sin fondos ($LOCAL/fondo-claro.jpg y fondo-oscuro.jpg): saldrá negro. Corre antes ./desde-mac.sh --login"
fi
if [ -d "$LOCAL/iconos" ]; then
  install -d "$DATOS/mac"
  install -m644 "$LOCAL"/iconos/*.png "$DATOS/mac/"
  echo "  botones de la Mac: $DATOS/mac"
else
  echo "  sin los botones de la Mac: van dibujados"
fi
if [ -f "$LOCAL/avatar.png" ]; then
  # Por AccountsService, que la copia a /var/lib/AccountsService/icons y la
  # anota en la cuenta: es la misma foto que enseña Cinnamon.
  RUTA="$(busctl --system call org.freedesktop.Accounts /org/freedesktop/Accounts \
          org.freedesktop.Accounts FindUserByName s "$USUARIO" | awk '{print $2}' | tr -d '"')"
  busctl --system call org.freedesktop.Accounts "$RUTA" org.freedesktop.Accounts.User \
         SetIconFile s "$LOCAL/avatar.png"
  echo "  foto de $USUARIO puesta en AccountsService"
else
  echo "  sin foto ($LOCAL/avatar.png): sale la silueta"
fi

# El estilo de la cuenta: oscuro si su tema de Cinnamon es oscuro o su
# color-scheme es prefer-dark. Al elegirla en el login, el fondo pasa al oscuro
# solo si está aquí (como la Mac: depende de la apariencia del usuario).
GS="sudo -u $USUARIO env DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u "$USUARIO")/bus gsettings get"
ESTILO="$($GS org.cinnamon.desktop.interface gtk-theme 2>/dev/null) $($GS org.gnome.desktop.interface color-scheme 2>/dev/null)"
OSCUROS=""
if echo "$ESTILO" | grep -qiE 'dark|oscuro'; then OSCUROS="$USUARIO;"; fi  # una línea
echo "  estilo de $USUARIO:${OSCUROS:+ oscuro}${OSCUROS:- claro} ($ESTILO)"

# Los cursores de Catalina para todo el sistema: la pantalla de inicio (corre
# como lightdm y no ve el $HOME) y las apps que no leen el tema de Cinnamon
# usan el cursor por defecto, que en Mint es Bibata (iMac, 15-10-2026). Salen
# del tema Constanza que armó tema/instalar.sh desde el disco de la Mac; no
# van a ningún repo.
paso "Cursores de Catalina para todo el sistema"
if [ -d "$HOGAR/.local/share/icons/Constanza/cursors" ]; then
  rm -rf "$CURSORES_SIS"
  mkdir -p "$CURSORES_SIS"
  cp -a "$HOGAR/.local/share/icons/Constanza/cursors" "$CURSORES_SIS/"
  chown -R root:root "$CURSORES_SIS"
  chmod -R a+rX,go-w "$CURSORES_SIS"
  printf '[Icon Theme]\nName=Constanza-cursors\nComment=Los cursores de Catalina (mint-macos)\n' > "$CURSORES_SIS/index.theme"
  printf '[Icon Theme]\nName=Constanza-cursors\nInherits=Constanza-cursors\n' > "$CURSORES_SIS/cursor.theme"
  update-alternatives --install /usr/share/icons/default/index.theme x-cursor-theme "$CURSORES_SIS/cursor.theme" 100 >/dev/null
  update-alternatives --set x-cursor-theme "$CURSORES_SIS/cursor.theme" >/dev/null
  CURSOR_GREETER=Constanza-cursors
  echo "  $CURSORES_SIS ($(ls "$CURSORES_SIS/cursors" | wc -l) cursores), por defecto del sistema"
else
  CURSOR_GREETER=McMojave-cursors
  echo "  sin Constanza en $HOGAR/.local/share/icons (corre antes tema/instalar.sh): se queda McMojave"
fi

# El fondo de escritorio de cada persona, para el login y el bloqueo. El greeter corre como lightdm y no lee el
# $HOME: cada sesión deja ahí una copia (login/fondo.sh). La carpeta es de root y no se puede escribir; por cada cuenta
# de personas (UID desde 500: el de José es 501) se crea un archivo vacío que solo su dueño puede escribir, así nadie más pone el fondo de otro.
paso "Fondos de usuario: $FONDOS"
install -d -m 0755 /var/lib/mint-macos "$FONDOS"
for u in $(getent passwd | awk -F: '$3 >= 500 && $3 < 60000 && $7 !~ /(nologin|false)$/ {print $1}'); do
  [ -e "$FONDOS/$u.jpg" ] || install -m 0644 -o "$u" -g "$(id -gn "$u")" /dev/null "$FONDOS/$u.jpg"
  echo "  $FONDOS/$u.jpg"
done

paso "Configuración: $CONF"
cat > "$CONF" <<CONF
# slick-greeter-mac (mint-macos, login/instalar.sh). La del slick-greeter de
# Mint es /etc/lightdm/slick-greeter.conf y no se toca.
[Greeter]
background=$FONDO_CLARO
background-claro=$FONDO_CLARO
background-oscuro=$FONDO_OSCURO
usuarios-oscuros=$OSCUROS
fondos-usuario=$FONDOS
background-color=#000000
draw-user-backgrounds=false
draw-grid=false
theme-name=WhiteSur-Dark
icon-theme-name=WhiteSur-dark
cursor-theme-name=$CURSOR_GREETER
font-name=.SF NS 10
xft-antialias=true
xft-hintstyle=hintnone
show-hostname=false
show-power=false
show-a11y=false
show-keyboard=true
show-clock=true
show-quit=false
clock-format=%a %-d %b  %-I:%M %p
CONF
echo "  escrita"

if [ "$ACCION" = activar ]; then
  paso "Activar: $ACTIVA"
  cat > "$ACTIVA" <<CONF
# mint-macos: la pantalla de inicio de Catalina. Para volver al de Mint:
#   sudo login-mac-revertir   (o borrar este archivo)
[Seat:*]
greeter-session=slick-greeter-mac
CONF
  echo "  activado: sale en el próximo inicio de sesión y al cambiar de usuario."
  echo "  Para bloquear también con ella: $AQUI/bloqueo.sh (sin sudo)"
else
  paso "Instalado, sin activar"
  echo "  El login sigue siendo el de Mint. Para ponerlo: sudo $0 --activar"
fi
