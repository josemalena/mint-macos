#!/usr/bin/env bash
# escritorio/instalar-terminal.sh — una sola «Terminal» en sapOS, como en la Mac: la misma en Ulauncher, en
# /Applications/Utilities, con ⌃⌥T y la que abre TerminalEmulator, en Cinnamon y en Xfce. Solo en modo sistema: lo corre
# armar-debs.sh para mint-macos-escritorio (paquete/deb/ESCRITORIO-SISTEMA.md). En las máquinas de José la terminal es
# kitty y no se toca.
#
# La de sapOS es xfce4-terminal (en-chroot.sh la instala con Xfce; gnome-terminal arrastra GNOME). Lo que se vio en la ISO
# sapos-publica-22.3-6004bcdfa700 (11-11-2026), leyendo su squashfs:
#   org.gnome.Terminal.desktop     OnlyShowIn=GNOME;Unity; → fuera de GNOME should_show() da falso y ni Ulauncher ni
#                                  aplicaciones.py la ven. Se queda así: es la oculta.
#   xfce4-terminal.desktop         Name=Xfce Terminal (Name[es]=Terminal de Xfce): no se llamaba «Terminal».
#   /etc/xdg/xfce4/helpers.rc      TerminalEmulator=debian-x-terminal-emulator: la alternativa de Debian, que puede ser
#                                  gnome-terminal.
#
# Lo que pone:
#   /usr/local/share/applications/xfce4-terminal.desktop
#                                  el mismo id, que tapa al de /usr/share (va antes en XDG_DATA_DIRS), con Name=Terminal
#                                  y sin los Name[xx]= que lo taparían.
#   /etc/xdg/sapos-xfce/xfce4/helpers.rc (no /etc/xdg/xdg-xfce: es un enlace a la carpeta de mint-artwork, que ya tiene el suyo)
#                                  TerminalEmulator=xfce4-terminal: exo-open --launch TerminalEmulator, que es el ⌃⌥T de
#                                  xfce4-keyboard-shortcuts.xml.
#   org.cinnamon.desktop.default-applications.terminal
#                                  el ⌃⌥T de Cinnamon (media-keys «terminal») y «Open in Terminal» de Nemo.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
if ! es_sistema; then
  echo "La Terminal de sapOS se pone en la imagen (MINT_MACOS_DESTINO=sistema): aquí no se toca nada."; exit 0
fi

install -d "$D_APPS" "$D_XDG/sapos-xfce/xfce4"
# Icon=utilities-terminal: Constanza le pone el de Terminal.app (tema/iconos/macos_apps.py).
cat > "$D_APPS/xfce4-terminal.desktop" <<'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Terminal
GenericName=Terminal Emulator
Comment=Use the command line
Keywords=terminal;command line;prompt;cli;cmd;xterm;bash;shell;consola;
Exec=xfce4-terminal
Icon=utilities-terminal
Terminal=false
Categories=GTK;System;TerminalEmulator;
StartupNotify=true
Actions=preferences;

[Desktop Action preferences]
Name=Terminal Preferences
Exec=xfce4-terminal --preferences
EOF
cat > "$D_XDG/sapos-xfce/xfce4/helpers.rc" <<'EOF'
# mint-macos (escritorio/instalar-terminal.sh): una sola Terminal, la de /Applications/Utilities
WebBrowser=debian-sensible-browser
MailReader=thunderbird
TerminalEmulator=xfce4-terminal
FileManager=thunar
EOF
ajuste org.cinnamon.desktop.default-applications.terminal exec "'xfce4-terminal'"
ajuste org.cinnamon.desktop.default-applications.terminal exec-arg "'-x'"
echo "Terminal: xfce4-terminal con el nombre «Terminal», en las dos sesiones ($R_APPS, $R_XDG/sapos-xfce)"
