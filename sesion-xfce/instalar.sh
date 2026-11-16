#!/usr/bin/env bash
# sesion-xfce/instalar.sh — menos cosas compitiendo por la CPU al entrar a la sesión Xfce de sapOS.
#
# En la MacBook5,1 (2 núcleos, nouveau) la pantalla se quedaba negra 10–14 s al entrar: unos 20 autoarranques
# salen a la vez, la presión de CPU llega a 69 % y xfwm4 espera CPU para pintar su primer cuadro. Xorg no
# gastaba (no es glamor). Medido con un muestreo de /proc cada 0,5 s en la entrada de las 20:29 del 15-11-2026.
#
# Solo la imagen (MINT_MACOS_DESTINO=sistema), en /etc/xdg/sapos-xfce/autostart, que va primero en XDG_CONFIG_DIRS
# de la sesión Xfce de sapOS: tapa el .desktop del mismo nombre en /etc/xdg/autostart sin tocar ese paquete ni
# la sesión de Cinnamon (igual que avisos/instalar.sh). En modo usuario no hay forma de tapar solo en Xfce: un
# Hidden en ~/.config/autostart vale en todas las sesiones.
#
#   Se apagan: nvidia-prime (con nouveau no aplica), la alarma de Evolution, Warpinator, Sticky, xiccd (perfiles
#   de color, sin ICC) y el agente de demo de geoclue (nada de sapOS pide ubicación en Xfce).
#   ibus sin su extensión de emojis (ibus-extension-gtk3 gastaba un núcleo entero ~15 s) no va aquí: a ibus lo
#   arranca el Xsession (70im-config_launch envuelve la sesión con im-launch), no un autoarranque. Lo hace el
#   dpkg-divert de paquete/deb/scripts/escritorio.postinst.
#   El retraso de Launchpad, mac-settings y Spotlyte lo pone Mint-Macos en sus propios .desktop.
#   Con prioridad baja (nice -n 10), para que la barra, el Dock y xfdesktop se queden con la CPU al entrar (entrada de
#   las 23:23 del 15-11-2026: la barra tardaba ~6,5 s por falta de CPU, con PSI hasta 49 %): xfce4-notifyd (con un
#   drop-in de su unidad de usuario, que es como lo arranca su autoarranque), polkit-gnome y xfce4-power-manager. La
#   copia en sapos-xfce sale del .desktop de /etc/xdg/autostart con el Exec detrás de «nice -n 10». keyd-application-
#   mapper no: cambia los atajos según la app activa y no puede quedarse atrás (Planner, 15-11-2026).
#
# --quitar: en la imagen lo quita dpkg (mint-macos-escritorio).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"

if ! es_sistema; then
  echo "sesion-xfce: solo para la imagen (MINT_MACOS_DESTINO=sistema); en modo usuario no hace nada."
  exit 0
fi
[ "${1:-}" = --quitar ] && { echo "En la imagen lo quita dpkg (mint-macos-escritorio)."; exit 0; }

AUTO="$D_XDG/sapos-xfce/autostart"
install -d "$AUTO"
apagar() { # archivo nombre exec
  printf '[Desktop Entry]\n# mint-macos: sesion-xfce. En la sesión Xfce de sapOS no arranca (compite por la CPU al entrar).\nType=Application\nName=%s\nExec=%s\nHidden=true\nX-GNOME-Autostart-enabled=false\n' \
    "$2" "$3" > "$AUTO/$1.desktop"
}
apagar nvidia-prime "NVIDIA Prime" /usr/lib/nvidia-prime-applet/nvidia-prime
apagar org.gnome.Evolution-alarm-notify "Evolution Alarm Notify" /usr/libexec/evolution-data-server/evolution-alarm-notify
apagar warpinator-autostart "Warpinator" "warpinator --autostart"
apagar sticky "Sticky Notes" "sticky --autostart"
apagar xiccd "xiccd" xiccd
apagar geoclue-demo-agent "Geoclue Demo agent" /usr/libexec/geoclue-2.0/demos/agent
# con_nice ARCHIVO: la copia del autoarranque de /etc/xdg/autostart con el Exec detrás de «nice -n 10» (si no está, nada).
con_nice() {
  local o="$RAIZ/etc/xdg/autostart/$1.desktop"
  [ -f "$o" ] || { echo "  (sin $1.desktop: nada)"; return 0; }
  { echo "# mint-macos: sesion-xfce. El de /etc/xdg/autostart con prioridad baja al entrar (nice -n 10)."
    sed -E '/^Exec=/ s/^Exec=/Exec=nice -n 10 /' "$o"; } > "$AUTO/$1.desktop"
}
con_nice polkit-gnome-authentication-agent-1
con_nice xfce4-power-manager
con_nice xfce4-notifyd
install -d "$D_SYSTEMD_USUARIO/xfce4-notifyd.service.d"
printf '# mint-macos: sesion-xfce. Las notificaciones de Xfce con prioridad baja (nice -n 10), para no quitarle CPU a la barra\n# ni al Dock al entrar.\n[Service]\nNice=10\n' \
  > "$D_SYSTEMD_USUARIO/xfce4-notifyd.service.d/50-sapos-nice.conf"
echo "Sesión Xfce: sin nvidia-prime, Evolution, Warpinator, Sticky, xiccd ni geoclue; notifyd, polkit y power-manager con nice 10 (${AUTO#"$RAIZ"})"
