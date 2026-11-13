#!/bin/sh
# install-sapos/vivo/sesion-instalador.sh — la sesión del instalador (sapos.sesion=instalador, la de por defecto de la
# memoria), como macOS Recovery (install-sapos/DISENO-INSTALADOR.md, 1.2): el fondo, la barra de menús del instalador
# y «sapOS Utilities». Sin escritorio, sin Dock y sin Fynder.
#   xfwm4               las ventanas, sin compositor (la 9400M de la MacBook5,1 va con nomodeset)
#   mac-ventanas        residente: org.mintmacos.Menu1 (los menús de Disk Utility y la Terminal en la barra) y los
#                       diálogos de sesión
#   mac-polkit          el agente de polkit (Disk Utility pide permiso por udisks2), si la imagen lo trae
#   mac-barra-instalador, y al final mac-utilidades-sapos: si se cierra, se cierra la sesión y lightdm vuelve a entrar.
export XDG_CURRENT_DESKTOP=sapOS-Instalador
export XDG_SESSION_DESKTOP=sapos-instalador
# El tema de sapOS si la imagen lo trae; si no, el de Mint.
# Los temas se llaman Constanza-Oscuro, Constanza-Claro y sus acentos (tema/gtk/construir.sh): no hay uno «Constanza» solo.
[ -d /usr/share/themes/Constanza-Oscuro ] && export GTK_THEME=Constanza-Oscuro
# Las apps de GTK no pintan su barra de menús adentro: la pinta mac-barra-instalador (Menu1).
mkdir -p "$HOME/.config/gtk-3.0"
[ -f "$HOME/.config/gtk-3.0/settings.ini" ] || printf '[Settings]\ngtk-shell-shows-menubar=1\n' > "$HOME/.config/gtk-3.0/settings.ini"
export GTK_MODULES="appmenu-gtk-module${GTK_MODULES:+:$GTK_MODULES}"

# Los ajustes de Xfce de sapOS (escritorio/instalar-xfce.sh, en mint-macos-escritorio): xfwm4 con Constanza y los
# semáforos, y xsettings con el tema, los íconos, Inter y el cursor. Están en /etc/xdg/sapos-xfce (delante de
# /etc/xdg/xdg-xfce, la de mint-artwork). En la sesión «xfce» las pone delante 61sapos-xfce de Xsession.d; lightdm solo
# pone delante en XDG_CONFIG_DIRS en la sesión «xfce»; esta es «sapos-instalador», y sin esto xfwm4 salía con su
# tema de fábrica, sin colores y con el cursor de X (la memoria de 6004bcd, 11-11-2026). xfconfd arranca por D-Bus:
# el entorno de activación tiene que saberlo antes de que nadie lo despierte. xfsettsd sirve las xsettings.
export XDG_CONFIG_DIRS="/etc/xdg/sapos-xfce:/etc/xdg/xdg-xfce:${XDG_CONFIG_DIRS:-/etc/xdg}"
export XCURSOR_THEME=WhiteSur-cursors
dbus-update-activation-environment --systemd XDG_CONFIG_DIRS XCURSOR_THEME GTK_THEME 2>/dev/null || true
command -v xfsettsd >/dev/null && xfsettsd --replace &
xfwm4 --compositor=off --replace &
# En una Mac con teclado en inglés, el teclado de la Mac: modelo «macintosh» y variante «mac» (English (Macintosh)).
# Keyboard de Calamares arranca de lo que dice «setxkbmap -query» («Trying to use X11 layout»); antes proponía
# «Generic 105-key PC» / English (US) en la MacBook5,1 (11-11-2026). Qué equipo es lo dice equipo.json, no la DMI.
# Hipótesis hasta la VM: que Calamares tome también el modelo, y no solo la distribución y la variante.
if command -v setxkbmap >/dev/null && [ -r /run/mint-macos/equipo.json ] \
   && python3 -I -c 'import json,sys; sys.exit(0 if json.load(open("/run/mint-macos/equipo.json")).get("tipo") == "mac" else 1)' 2>/dev/null \
   && [ "$(setxkbmap -query | awk '/^layout:/ {print $2}')" = us ]; then
  setxkbmap -model macintosh -layout us -variant mac
fi
mac-ventanas --residente &
command -v mac-polkit >/dev/null && mac-polkit &
mac-barra-instalador &
exec mac-utilidades-sapos
