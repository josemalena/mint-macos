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
#   ibus sin su extensión de emojis (ibus-extension-gtk3 gastaba un núcleo entero ~15 s): se tapa im-launch y
#   mint-macos-ibus.desktop hace la fase 2 de im-config (/usr/share/im-config/data/21_ibus.rc) con
#   --emoji-extension=disable. Las variables (GTK_IM_MODULE, XMODIFIERS…) las sigue poniendo el Xsession; si
#   alguien escoge otro método en im-config, no arranca. El ⌃⌘Espacio de sapOS es capturas/emojis.py (GTK).
#   El retraso de Launchpad, mac-settings y Spotlyte lo pone Mint-Macos en sus propios .desktop.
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
apagar im-launch "Input Method" "sh -c 'IM_CONFIG_CHECK_ENV=1 im-launch true'"
cat > "$AUTO/mint-macos-ibus.desktop" <<'EOF'
[Desktop Entry]
# mint-macos: sesion-xfce. ibus como lo arranca im-config (21_ibus.rc, fase 2), sin la extensión de emojis.
Type=Application
Name=IBus
Exec=sh -c '[ "$GTK_IM_MODULE" = ibus ] && IBUS_ENABLE_SYNC_MODE=0 exec ibus-daemon --daemonize --xim --emoji-extension=disable'
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
echo "Sesión Xfce: sin nvidia-prime, Evolution, Warpinator, Sticky, xiccd ni geoclue; ibus sin emojis (${AUTO#"$RAIZ"})"
