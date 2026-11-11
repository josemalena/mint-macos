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

xfwm4 --compositor=off --replace &
mac-ventanas --residente &
command -v mac-polkit >/dev/null && mac-polkit &
mac-barra-instalador &
exec mac-utilidades-sapos
