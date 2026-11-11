#!/bin/bash
# Los avisos de la sesión de iCloud (los instala icloud.sh montar como
# ~/.local/libexec/mint-macos/icloud-aviso). La acción de los dos abre la hoja de renovar de System
# Preferences (mac-settings appleid --renovar): la contraseña del Apple ID y el código, como Catalina.
#
#   icloud-aviso vencida REMOTO   rclone-icloud-sesion.service, el OnFailure= del montaje: si
#                                 icloud-sesion dejó la marca, el aviso de Catalina (CoreCDP), una
#                                 sola vez por vencimiento
#   icloud-aviso vence REMOTO     rclone-icloud-vence.timer, cada día: desde el día 26 de los 30
#                                 que Apple deja pasar desde el alta
#
# Los textos son los de Catalina (CoreCDP.framework, en.lproj) donde los hay; el de «vence» no
# existe en la Mac.
set -u
modo="${1:-}"
remoto="${2:-icloud}"
estado="$HOME/.local/state/mint-macos"
marca="$estado/$remoto-vencida"
alta="$estado/$remoto-alta"
icono="$HOME/.local/share/mint-macos/settings/iconos/sistema.png"
[ -f "$icono" ] || icono=preferences-system

abrir() {
  # En una unidad aparte: lo que se queda en la unidad del aviso lo cierra systemd cuando el aviso
  # termina (si System Preferences no estaba residente, sería su ventana).
  systemd-run --user --quiet --collect "$HOME/.local/bin/mac-settings" appleid --renovar 2>/dev/null \
    || setsid -f "$HOME/.local/bin/mac-settings" appleid --renovar >/dev/null 2>&1 < /dev/null
}

# avisar TÍTULO TEXTO ACCIÓN=RÓTULO: espera la respuesta (-w); si no la hay en 12 h, el aviso de
# mañana sale de nuevo.
avisar() {
  local r
  r="$(timeout 12h notify-send -a "System Preferences" -i "$icono" -A "$3" -w "$1" "$2" 2>/dev/null)" || true
  if [ "$r" = "${3%%=*}" ]; then abrir; fi
}

case "$modo" in
  vencida)
    # Sin la marca el montaje cayó por otra cosa (sin red, el tope de arranques): no es de la sesión.
    [ -f "$marca" ] || exit 0
    [ -f "$marca-avisada" ] && exit 0
    : > "$marca-avisada"
    avisar "Update Apple ID Settings" "Some account services will not be available until you sign in again." "continue=Continue"
    ;;
  vence)
    [ -f "$marca" ] && exit 0      # ya venció: el aviso es el otro
    a="$(cat "$alta" 2>/dev/null)" || exit 0
    dias=$(( ( $(date +%s) - $(date -d "$a" +%s) ) / 86400 ))
    [ "$dias" -ge 26 ] || exit 0
    quedan=$(( 30 - dias ))
    if [ "$quedan" -gt 1 ]; then cuando="in $quedan days"
    elif [ "$quedan" -eq 1 ]; then cuando="tomorrow"
    else cuando="any day now"; fi
    avisar "iCloud Drive" "Your iCloud sign-in ends $cuando. Renew it to keep your files in sync." "renew=Renew…"
    ;;
  *)
    echo "uso: icloud-aviso vencida|vence REMOTO" >&2
    exit 2
    ;;
esac
