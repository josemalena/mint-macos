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

X="$D_XDG/xdg-xfce/xfce4/xfconf/xfce-perchannel-xml"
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
  </property>
</channel>
EOF
# La sesión de arranque de Xfce (failsafe) sin xfce4-panel: el gestor de ventanas, Thunar en segundo plano (lo usan los
# discos y la papelera de Xfce) y el escritorio. La barra de arriba y el Dock arrancan por /etc/xdg/autostart.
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
      <property name="Count" type="int" value="3"/>
      <property name="Client0_Command" type="array">
        <value type="string" value="xfwm4"/>
      </property>
      <property name="Client0_PerScreen" type="bool" value="false"/>
      <property name="Client1_Command" type="array">
        <value type="string" value="Thunar"/>
        <value type="string" value="--daemon"/>
      </property>
      <property name="Client1_PerScreen" type="bool" value="false"/>
      <property name="Client2_Command" type="array">
        <value type="string" value="xfdesktop"/>
      </property>
      <property name="Client2_PerScreen" type="bool" value="false"/>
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
  echo '</channel>'
} > "$X/xfce4-desktop.xml"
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
# El residente de las ventanas (nativo/, sin OnlyShowIn) arranca también en Xfce: los diálogos de sesión y los menús por Menu1.
echo "Xfce: Constanza, la barra de mint-macos sin xfce4-panel, el Dock y el menú global ($R_XDG/xdg-xfce)"
