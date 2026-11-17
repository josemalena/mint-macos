#!/usr/bin/env bash
# escritorio/instalar-xfce.sh — la sesión de Xfce de sapOS con lo de la Mac: Constanza, la barra de menús de mint-macos
# arriba (mac-barra-instalador --escritorio, en lugar del panel de Xfce), el Dock y el menú global. Cinnamon sigue
# siendo la sesión principal; Xfce es la liviana (la MacBook5,1). Solo en modo sistema: lo corre armar-debs.sh para
# mint-macos-escritorio (paquete/deb/ESCRITORIO-SISTEMA.md).
#
# Dónde: los valores por defecto de xfconf en /etc/xdg/xdg-xfce/xfce4/xfconf/xfce-perchannel-xml. LightDM pone
# /etc/xdg/xdg-<sesión> delante de /etc/xdg en XDG_CONFIG_DIRS (en Cinnamon se ve /etc/xdg/xdg-cinnamon), y xfconf toma
# el primero que encuentra: así no se pisan los de xfce4-settings ni de xfce4-session en /etc/xdg/xfce4. Hipótesis hasta
# probarlo en una sesión de Xfce de verdad (esta Mac mini no tiene Xfce).
#   xsettings.xml       el tema, los íconos, Inter y el cursor WhiteSur (lo mismo que tema/instalar.sh en Cinnamon)
#   xfwm4.xml           los bordes de Constanza y los semáforos a la izquierda
#   xfce4-session.xml   la sesión de arranque sin xfce4-panel: la barra de arriba es la de mint-macos
# Lo que ya va para las dos sesiones: el Dock (instalar.sh, OnlyShowIn=X-Cinnamon;XFCE;), las variables del menú global
# (menu-global/, /etc/X11/Xsession.d) y Fynder para las carpetas (/etc/xdg/mimeapps.list).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
if ! es_sistema; then
  echo "La sesión de Xfce de sapOS se arma en la imagen (MINT_MACOS_DESTINO=sistema): aquí no se toca nada."; exit 0
fi

# Nuestra carpeta, delante de todo en las sesiones Xfce (el Xsession.d de abajo): /etc/xdg/xdg-xfce NO sirve, es un
# enlace a /usr/share/mint-artwork/xfce y escribir ahí pisaba en silencio los archivos de mint-artwork (dpkg no lo ve,
# las rutas son distintas; 12-11-2026). Como xfconf toma un solo archivo por canal, el primero de XDG_CONFIG_DIRS, el
# nuestro gana sin tocar el de Mint.
SX="$D_XDG/sapos-xfce"
X="$SX/xfce4/xfconf/xfce-perchannel-xml"
install -d "$X" "$D_AUTOARRANQUE"
cat > "$X/xsettings.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!-- mint-macos (escritorio/instalar-xfce.sh): Constanza en Xfce -->
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Constanza-Oscuro"/>
    <property name="IconThemeName" type="string" value="Constanza"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Inter 10"/>
    <property name="MonospaceFontName" type="string" value="Monospace 10"/>
    <property name="CursorThemeName" type="string" value="WhiteSur-cursors"/>
    <property name="DecorationLayout" type="string" value="close,minimize,maximize:"/>
  </property>
  <property name="Xft" type="empty">
    <property name="Antialias" type="int" value="1"/>
    <property name="RGBA" type="string" value="none"/>
  </property>
</channel>
EOF
cat > "$X/xfwm4.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!-- mint-macos (escritorio/instalar-xfce.sh): los bordes de Constanza, los semáforos a la izquierda -->
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Constanza-Oscuro"/>
    <property name="button_layout" type="string" value="CHM|"/>
    <property name="title_font" type="string" value="Inter 9.75"/>
    <property name="title_alignment" type="string" value="center"/>
    <!-- ⌘Tab: los íconos de las apps, no miniaturas, sin marco sobre la ventana y con las minimizadas (José, 15-11).
         xfwm4 no agrupa por app (cycle_apps_only no lo hace): eso pide un cambiador propio. -->
    <property name="cycle_preview" type="bool" value="false"/>
    <property name="cycle_draw_frame" type="bool" value="false"/>
    <property name="cycle_minimized" type="bool" value="true"/>
  </property>
</channel>
EOF
# La sesión de arranque de Xfce (failsafe) sin xfce4-panel: el gestor de ventanas y el escritorio. La barra de arriba y el
# Dock arrancan por /etc/xdg/autostart. Sin «Thunar --daemon» (16-11-2026): por PATH era el Thunar de Xfce
# (/usr/bin/Thunar), no Fynder; y con un Fynder ya abierto no se registraba con xfce4-session, que esperaba el plazo
# (~8 s) antes de arrancar todo lo demás, la barra incluida (Xvfb en la MacBook5,1: xfdesktop a 9–10 s contra 0,8 s sin
# él). Fynder en segundo plano lo arranca un autoarranque (mint-macos-fynder-daemon, abajo), que no frena la sesión; y si
# no está, D-Bus lo activa al pedirlo (org.xfce.FileManager y org.xfce.Thunar, en los .service de fijar-fynder-thunar).
cat > "$X/xfce4-session.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!-- mint-macos (escritorio/instalar-xfce.sh): sin xfce4-panel; la barra es la de mint-macos -->
<channel name="xfce4-session" version="1.0">
  <property name="general" type="empty">
    <property name="FailsafeSessionName" type="string" value="Failsafe"/>
  </property>
  <property name="sessions" type="empty">
    <property name="Failsafe" type="empty">
      <property name="IsFailsafe" type="bool" value="true"/>
      <property name="Count" type="int" value="2"/>
      <property name="Client0_Command" type="array">
        <value type="string" value="xfwm4"/>
      </property>
      <property name="Client0_PerScreen" type="bool" value="false"/>
      <property name="Client1_Command" type="array">
        <value type="string" value="xfdesktop"/>
      </property>
      <property name="Client1_PerScreen" type="bool" value="false"/>
    </property>
  </property>
</channel>
EOF
# El fondo gris liso #3D3D3D, como en Cinnamon (José, 12-11-2026): color sólido y sin imagen. xfdesktop 4.18 guarda el
# fondo por monitor y por nombre de salida; van los de la MacBook5,1 (LVDS-1), la VM (Virtual-1), eDP-1 y monitor0.
# Hipótesis hasta verlo en una sesión de Xfce de verdad.
{
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo '<!-- mint-macos (escritorio/instalar-xfce.sh): fondo gris liso -->'
  echo '<channel name="xfce4-desktop" version="1.0">'
  echo '  <property name="backdrop" type="empty">'
  echo '    <property name="screen0" type="empty">'
  for m in monitor0 monitorLVDS-1 monitorVirtual-1 monitoreDP-1; do
    echo "      <property name=\"$m\" type=\"empty\">"
    echo '        <property name="workspace0" type="empty">'
    echo '          <property name="color-style" type="int" value="0"/>'
    echo '          <property name="image-style" type="int" value="0"/>'
    echo '          <property name="rgba1" type="array">'
    echo '            <value type="double" value="0.239216"/><value type="double" value="0.239216"/>'
    echo '            <value type="double" value="0.239216"/><value type="double" value="1"/>'
    echo '          </property>'
    echo '        </property>'
    echo '      </property>'
  done
  echo '    </property>'
  echo '  </property>'
  # Los íconos del escritorio como en el Finder (José, 15-11: «en mac los iconos van a la derecha»): arriba a la derecha
  # en columna (gravity 2), el disco y los externos sí, la casa y la papelera no (la papelera va en el Dock).
  echo '  <property name="desktop-icons" type="empty">'
  echo '    <property name="gravity" type="int" value="2"/>'
  echo '    <property name="show-tooltips" type="bool" value="false"/>'   # macOS no tiene el globo «Size: …»
  echo '    <property name="file-icons" type="empty">'
  echo '      <property name="show-filesystem" type="bool" value="true"/>'
  echo '      <property name="show-removable" type="bool" value="true"/>'
  echo '      <property name="show-home" type="bool" value="false"/>'
  echo '      <property name="show-trash" type="bool" value="false"/>'
  echo '    </property>'
  echo '  </property>'
  echo '</channel>'
} > "$X/xfce4-desktop.xml"
# Los atajos de teclado: los de Mint (mint-artwork) sin el menú Whisker. Mint pone ⌘ solo (Super_L) a
# xfce4-popup-whiskermenu, que es del panel de Xfce, y en sapOS no hay panel: salía «failed to launch shortcut
# "Super_L"» (José, 12-11-2026). En la Mac, ⌘ solo no hace nada. Como xfconf toma un solo archivo por canal, el nuestro
# es una copia del de Mint de esta misma máquina sin esas líneas.
ATAJOS_MINT=/usr/share/mint-artwork/xfce/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml
if [ -f "$ATAJOS_MINT" ]; then
  # Las teclas de volumen: en Mint las atiende el plugin de sonido del panel, y aquí no hay panel (José, 15-11:
  # «las teclas de volumen no cambian el volumen»). Como la Mac: 16 pasos (6,25 %), sin pasar de 100, y al subir o
  # bajar se quita el silencio. ⇧⌘Q cierra la sesión (con el diálogo de la Mac) y ⌃⌘Q la bloquea: keyd los deja pasar
  # como Super y en Xfce nadie los tomaba; ⌥⌘⎋ (Force Quit), igual (José, 15-11: «Shift command Q no funciona»).
  grep -v -i 'whiskermenu' "$ATAJOS_MINT" | sed '/x-terminal-emulator"\/>/a\
      <property name="XF86AudioRaiseVolume" type="string" value="sh -c '"'"'wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 6.25%+'"'"'"/>\
      <property name="XF86AudioLowerVolume" type="string" value="sh -c '"'"'wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ 6.25%-'"'"'"/>\
      <property name="XF86AudioMute" type="string" value="wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"/>\
      <property name="\&lt;Shift\&gt;\&lt;Super\&gt;q" type="string" value="mac-sesion --mode logoff"/>\
      <property name="\&lt;Primary\&gt;\&lt;Super\&gt;q" type="string" value="loginctl lock-session"/>\
      <property name="\&lt;Alt\&gt;\&lt;Super\&gt;Escape" type="string" value="mac-forcequit"/>' |
  # ⌘Tab llega como Super+Tab (keyd lo deja pasar) y lo toma la barra: el cambiador de apps de la Mac
  # (nativo/barra-instalador/cambiador.vala; José, 15-11: «sigue saliendo todas las ventanas»). xfwm4 no lo puede
  # tener (dos programas no agarran la misma tecla): fuera su <Super>Tab. ⌘` pasa entre las ventanas de la app
  # (switch_window_key).
  sed -e '/name="&lt;Super&gt;Tab"/d' \
      -e '/name="&lt;Alt&gt;&lt;Shift&gt;Tab"/a\
      <property name="\&lt;Super\&gt;grave" type="string" value="switch_window_key"/>' > "$X/xfce4-keyboard-shortcuts.xml"
  grep -q XF86AudioRaiseVolume "$X/xfce4-keyboard-shortcuts.xml" || echo "  ⚠ no se pudieron poner las teclas de volumen"
  ! grep -q 'Super&gt;Tab' "$X/xfce4-keyboard-shortcuts.xml" || echo "  ⚠ xfwm4 sigue con ⌘Tab"
else
  echo "  ⚠ no está $ATAJOS_MINT (mint-artwork): ⌘ solo sigue abriendo el menú Whisker"
fi

# La energía como la Mac (xfce4-power-manager, en-chroot.sh): al cerrar la tapa, a dormir (con corriente y con batería);
# la pantalla se apaga a los 10 min con corriente y a los 2 con batería (Energy Saver de la Mac); el brillo con sus
# teclas, en 16 pasos con curva (como la Mac; en la MacBook lo que se nota está abajo); y sin ícono en la bandeja (la batería ya está en la barra). Lo que se bloquea al dormir lo pone la parte 3
# (mac-bloqueo).
cat > "$X/xfce4-power-manager.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!-- mint-macos (escritorio/instalar-xfce.sh): la energía como la Mac -->
<channel name="xfce4-power-manager" version="1.0">
  <property name="xfce4-power-manager" type="empty">
    <property name="show-tray-icon" type="bool" value="false"/>
    <property name="lid-action-on-ac" type="uint" value="1"/>
    <property name="lid-action-on-battery" type="uint" value="1"/>
    <property name="dpms-enabled" type="bool" value="true"/>
    <property name="dpms-on-ac-sleep" type="uint" value="10"/>
    <property name="dpms-on-ac-off" type="uint" value="10"/>
    <property name="dpms-on-battery-sleep" type="uint" value="2"/>
    <property name="dpms-on-battery-off" type="uint" value="2"/>
    <property name="blank-on-ac" type="int" value="10"/>
    <property name="blank-on-battery" type="int" value="2"/>
    <property name="handle-brightness-keys" type="bool" value="true"/>
    <property name="brightness-switch" type="int" value="0"/>
    <property name="brightness-step-count" type="int" value="16"/>
    <property name="brightness-exponential" type="bool" value="true"/>
    <property name="lock-screen-suspend-hibernate" type="bool" value="false"/>
  </property>
</channel>
EOF
cat > "$D_AUTOARRANQUE/mint-macos-barra-xfce.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=La barra de menús (mint-macos)
Comment=La barra de la Mac en Xfce: el menú Apple, la app activa y su menú
Exec=/usr/local/bin/mac-barra-instalador --escritorio
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
# Los íconos de la bandeja que la barra de Monterey ya trae como suyos (nativo/barra-instalador: Wi-Fi, Bluetooth) y los
# demás, escondidos en Xfce (José, 12-11-2026: «nm-applet no debe quedar suelto, el Wi-Fi es nuestro»). Un .desktop con
# Hidden=true en /etc/xdg/xdg-xfce/autostart tapa el de /etc/xdg/autostart con el mismo nombre, sin tocarlo, y solo en
# Xfce (en Cinnamon, XDG_CONFIG_DIRS empieza por xdg-cinnamon).
install -d "$SX/autostart"
for f in nm-applet blueman print-applet light-locker; do
  printf '[Desktop Entry]\nType=Application\nName=%s\nHidden=true\n' "$f" > "$SX/autostart/$f.desktop"
done
# El bloqueo de la Mac en Xfce (parte 3, José, 15-11-2026): mac-bloqueo por inactividad y al dormir (xss-lock), en lugar de
# light-locker (escondido arriba). ⌃⌘Q lo pide a logind (loginctl lock-session), que se lo pasa a xss-lock.
cat > "$SX/autostart/mint-macos-bloqueo-xfce.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Bloqueo de la Mac (mint-macos)
Exec=/usr/local/lib/mint-macos/login/bloqueo-sesion.sh
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
# Appearance (Light, Dark, Auto) también en Xfce: primera-sesion.sh --tema-xfce copia el tema de Cinnamon a xfconf.
cat > "$SX/autostart/mint-macos-tema-xfce.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=El tema de Appearance en Xfce (mint-macos)
Exec=/usr/local/lib/mint-macos/escritorio/primera-sesion.sh --tema-xfce
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
# Fynder en segundo plano desde el principio, como autoarranque y no en la failsafe (ver xfce4-session.xml arriba): la
# barra pinta el menú de Fynder con el escritorio al frente leyendo el menubar que publica sin ventanas en org.xfce.Thunar
# (Mint-Macos, 16-11-2026). Sin --despues-del-dock: la barra lo necesita enseguida; un autoarranque no frena a xfce4-session.
# Por thunar.service y no lanzando el binario: el de sistema (mint-macos-fynder, /usr/local/lib/systemd/user) es el de
# Fynder, y los .service de D-Bus de Fynder y de Mint llevan SystemdService=thunar.service. Así arranca un solo Fynder
# aunque xfdesktop pida org.xfce.FileManager al mismo tiempo (en c35 se lanzaron dos de más, que fallaban con «Unable to
# acquire bus name»). --no-block: no espera a que Fynder termine de arrancar.
cat > "$SX/autostart/mint-macos-fynder-daemon.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Fynder en segundo plano (mint-macos)
Exec=systemctl --user --no-block start thunar.service
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
# Lo residente que no hace falta al entrar, después del Dock (Arranque, 15-11-2026: al entrar, ~20 autostart llenan los 2
# núcleos; primero 8 s fijos, que caían encima del arranque del Dock). primera-sesion.sh --despues-del-dock espera la
# marca que deja --dock al mostrarlo (tope de 15 s); xfce4-session 4.18 no tiene X-GNOME-Autostart-Delay. Se copia el
# .desktop de /etc/xdg/autostart y se le cambia el Exec, para que siga lo que ese .desktop diga; el mismo nombre en $SX lo
# tapa solo en Xfce (Cinnamon sigue igual). La barra y el Dock no esperan.
for f in mint-macos-launchpad mint-macos-settings spotlyte; do
  o="/etc/xdg/autostart/$f.desktop"
  [ -f "$o" ] || { echo "  (sin $o: no se retrasa)"; continue; }
  sed -e "s|^Exec=|Exec=/usr/local/lib/mint-macos/escritorio/primera-sesion.sh --despues-del-dock |" "$o" > "$SX/autostart/$f.desktop"
done
# Las carpetas de la casa como en la Mac (José, 15-11-2026): Movies en lugar de Videos, y sin Templates (que la Mac no
# tiene). xdg-user-dirs-update busca user-dirs.defaults en XDG_CONFIG_DIRS, así que este gana al de Mint en Xfce. Sin
# la línea TEMPLATES, las cuentas nuevas no tienen esa carpeta (queda en $HOME, que para xdg es «ninguna»).
cat > "$SX/user-dirs.defaults" <<'EOF'
# sapOS (escritorio/instalar-xfce.sh): las carpetas de la casa de la Mac.
DESKTOP=Desktop
DOWNLOAD=Downloads
PUBLICSHARE=Public
DOCUMENTS=Documents
MUSIC=Music
PICTURES=Pictures
VIDEOS=Movies
EOF

# /etc/xdg/sapos-xfce primero en XDG_CONFIG_DIRS, solo en Xfce. La sesión X lee /etc/X11/Xsession.d antes de arrancar
# xfce4-session. 61: DESPUÉS de 60x11-common_xdg_path, que pone /etc/xdg/xdg-<sesión> adelante (con 55 quedaba
# xdg-xfce:sapos-xfce y ganaba lo de Mint; MacBook5,1, 12-11-2026), y antes de 95dbus_update-activation-env, que se lo
# pasa a D-Bus y a systemd --user.
install -d "$RAIZ/etc/X11/Xsession.d"
cat > "$RAIZ/etc/X11/Xsession.d/61sapos-xfce" <<'EOF'
# sapOS (escritorio/instalar-xfce.sh): en las sesiones Xfce, /etc/xdg/sapos-xfce va primero en XDG_CONFIG_DIRS (los
# ajustes de Xfce de sapOS y los autoarranques que esconde, sin tocar los de mint-artwork).
case "${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}" in
  *XFCE*|*xfce*)
    case ":${XDG_CONFIG_DIRS:-}:" in
      *:/etc/xdg/sapos-xfce:*) ;;
      *) XDG_CONFIG_DIRS="/etc/xdg/sapos-xfce:${XDG_CONFIG_DIRS:-/etc/xdg}"; export XDG_CONFIG_DIRS ;;
    esac ;;
esac
EOF
# Una vez por cuenta, en Xfce: fuera las sobreescrituras viejas de fijar-fynder-thunar en los clientes de la failsafe
# (Client1_Command y Client3_Command = /opt/fynder-thunar/bin/Thunar --daemon en el xfconf del usuario). xfconf las aplica
# por número encima de la failsafe del sistema, y con la de sapOS sin Thunar el Client1 es xfdesktop: la entrada c29 de
# prueba-b salió sin escritorio (16-11-2026). La failsafe del sistema queda como la única fuente. Solo quita esas dos
# claves y solo si son exactamente el daemon de Fynder; antes copia el xfconf de la cuenta. 96: después de
# 95dbus_update-activation-env, para que el xfconfd que arranca xfconf-query ya tenga el XDG_CONFIG_DIRS de 61 (con
# sapos-xfce); si arrancara antes, la sesión leería la failsafe de Xfce. Xsession corre con set -e: nada aquí puede fallar.
cat > "$RAIZ/etc/X11/Xsession.d/96sapos-xfce-failsafe" <<'EOF'
# sapOS (escritorio/instalar-xfce.sh): una vez por cuenta, en Xfce, quita del xfconf del usuario los clientes de la failsafe
# que fijar-fynder-thunar cambiaba por el daemon de Fynder (la failsafe del sistema es la única fuente).
case "${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}" in
  *XFCE*|*xfce*)
    _sm="${XDG_STATE_HOME:-$HOME/.local/state}/mint-macos"
    if [ ! -e "$_sm/failsafe-limpia" ] && command -v xfconf-query >/dev/null 2>&1; then
      _sx="${XDG_CONFIG_HOME:-$HOME/.config}/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml"
      mkdir -p "$_sm" 2>/dev/null || true
      if [ -f "$_sx" ] && grep -q 'fynder-thunar/bin/Thunar' "$_sx" 2>/dev/null; then
        cp -p "$_sx" "$_sm/xfce4-session.xml.antes-failsafe-limpia" 2>/dev/null || true
        for _sc in Client1_Command Client3_Command; do
          _sv="$(xfconf-query -c xfce4-session -p "/sessions/Failsafe/$_sc" 2>/dev/null | sed -n '3,$p' | tr '\n' ' ')" || _sv=""
          if [ "$_sv" = "/opt/fynder-thunar/bin/Thunar --daemon " ]; then
            xfconf-query -c xfce4-session -p "/sessions/Failsafe/$_sc" -r 2>/dev/null || true
          fi
        done
      fi
      : > "$_sm/failsafe-limpia" 2>/dev/null || true
    fi
    unset _sm _sx _sc _sv ;;
esac
EOF
# Los semáforos a la izquierda en las cuentas que ya tenían Xfce (16-11-2026, la MacBook5,1 de José: xfce4-terminal y
# xviewer los tenían a la derecha). xfconf guarda en la cuenta los valores de Mint (O|SHMC en xfwm4 y
# menu:minimize,maximize,close en xsettings), y esos le ganan a los de sapos-xfce. Una vez por cuenta, en Xfce, y solo si
# son exactamente los de Mint: si la persona puso otros, no se tocan (Planner). La marca va en el estado de mint-macos.
# Xsession corre con set -e: nada aquí puede fallar.
cat > "$RAIZ/etc/X11/Xsession.d/96sapos-xfce-semaforos" <<'EOF'
# sapOS (escritorio/instalar-xfce.sh): una vez por cuenta, en Xfce, los semáforos a la izquierda si la cuenta tiene los de Mint.
case "${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}" in
  *XFCE*|*xfce*)
    _sm="${XDG_STATE_HOME:-$HOME/.local/state}/mint-macos"
    if [ ! -e "$_sm/semaforos-izquierda" ] && command -v xfconf-query >/dev/null 2>&1; then
      mkdir -p "$_sm" 2>/dev/null || true
      if [ "$(xfconf-query -c xfwm4 -p /general/button_layout 2>/dev/null || true)" = "O|SHMC" ]; then
        xfconf-query -c xfwm4 -p /general/button_layout -s "CHM|" 2>/dev/null || true
      fi
      if [ "$(xfconf-query -c xsettings -p /Gtk/DecorationLayout 2>/dev/null || true)" = "menu:minimize,maximize,close" ]; then
        xfconf-query -c xsettings -p /Gtk/DecorationLayout -s "close,minimize,maximize:" 2>/dev/null || true
      fi
      : > "$_sm/semaforos-izquierda" 2>/dev/null || true
    fi
    unset _sm ;;
esac
EOF
# La barra de arriba, desde Xsession y no con el lote de autoarranques (16-11-2026): en la MacBook5,1 xfce4-session lanza
# ~20 autoarranques a la vez y la barra peleaba la CPU con todos. Desde aquí nace antes que xfce4-session: en Xvfb en la
# MacBook, con la configuración real de sapOS, quedaba lista (su marca) a 2,4–3,5 s contra 5,2–5,6 s, y el Dock y xfdesktop
# igual. 97: después de 61 (XDG_CONFIG_DIRS con sapos-xfce), 95 (DBUS_SESSION_BUS_ADDRESS y el entorno de systemd --user) y
# 96. Hereda DISPLAY, XAUTHORITY, XDG_SESSION_ID, XDG_CURRENT_DESKTOP y XDG_RUNTIME_DIR; de xfce4-session solo se pierde
# SESSION_MANAGER (XSMP) y el ssh-agent, que la barra no usa (Log Out va por D-Bus: xfce4-session-logout). Al cerrarse X,
# sale sola. No es de instancia única: su autoarranque se tapa abajo, en sapos-xfce, para que no salgan dos. setsid y la
# salida a /dev/null: que no quede atada a la terminal de Xsession. Xsession corre con set -e: nada aquí puede fallar.
cat > "$RAIZ/etc/X11/Xsession.d/97sapos-xfce-barra" <<'EOF'
# sapOS (escritorio/instalar-xfce.sh): en Xfce, la barra de arriba arranca aquí, antes que xfce4-session.
# PRUEBA (16-11-2026): por ahora solo para la cuenta prueba-b, que esconde su propio autoarranque de la barra. Se quita
# esta guarda (y vuelve la tapa de sistema en sapos-xfce) cuando José lo apruebe a ojo.
case "$(id -un 2>/dev/null):${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}" in
  prueba-b:*XFCE*|prueba-b:*xfce*)
    if [ -x /usr/local/bin/mac-barra-instalador ]; then
      setsid /usr/local/bin/mac-barra-instalador --escritorio </dev/null >/dev/null 2>&1 &
    fi ;;
esac
EOF
# PRUEBA: sin la tapa de sistema del autoarranque de la barra mientras dure la guarda de prueba-b (arriba); prueba-b la
# esconde en su ~/.config/autostart. Cuando José lo apruebe, vuelve:
#   printf '[Desktop Entry]\nType=Application\nName=La barra de menús (mint-macos)\n# sapOS: en Xfce la arranca /etc/X11/Xsession.d/97sapos-xfce-barra.\nHidden=true\n' \
#     > "$SX/autostart/mint-macos-barra-xfce.desktop"
rm -f "$SX/autostart/mint-macos-barra-xfce.desktop"
# El residente de las ventanas (nativo/, sin OnlyShowIn) arranca también en Xfce: los diálogos de sesión y los menús por Menu1.
echo "Xfce: Constanza, la barra de mint-macos sin xfce4-panel, el Dock y el menú global ($R_XDG/sapos-xfce)"
