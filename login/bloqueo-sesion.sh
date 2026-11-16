#!/bin/sh
# El bloqueo por inactividad de sapOS (login/instalar.sh en modo sistema; /etc/xdg/autostart/mint-macos-bloqueo.desktop):
# xss-lock con mac-bloqueo y el mismo tiempo que Cinnamon (idle-delay, en segundos). --ignore-sleep: la suspensión ya
# la bloquea Cinnamon por custom-screensaver-command. Lo mismo que hace login/bloqueo.sh --en-sesion en el home.
ESPERA="$(gsettings get org.cinnamon.desktop.session idle-delay 2>/dev/null | awk '{print $NF}')"
case "$ESPERA" in ''|*[!0-9]*) ESPERA=0 ;; esac
xset s "$ESPERA" "$ESPERA"
# El vigilante (relanza mac-bloqueo si cae estando bloqueado) necesita la pantalla de esta sesión, y su número de logind para que
# lo que relance sepa cuándo se cerró (mac-bloqueo no sigue bloqueando una sesión que ya no existe): se le pasan y se arranca.
systemctl --user import-environment DISPLAY XAUTHORITY XDG_SESSION_ID 2>/dev/null
# restart y no start: el servicio vive lo que vive el systemd --user (que puede venir de una sesión anterior, si quedó
# alguna «closing»), y un proceso vivo no ve el import-environment; con el XDG_SESSION_ID de otra sesión, lo que
# relanzara se iría solo (bbb2ba4). Esto corre al entrar, nunca estando bloqueado.
systemctl --user restart mac-bloqueo-vigilante.service 2>/dev/null
# En Xfce (José, 15-11-2026: ⌃⌘Q salía con light-locker) nadie bloquea al dormir: xss-lock lo hace también entonces.
case "${XDG_CURRENT_DESKTOP:-}" in
  *XFCE*) exec xss-lock -- /usr/local/bin/mac-bloqueo ;;
esac
exec xss-lock --ignore-sleep -- /usr/local/bin/mac-bloqueo
