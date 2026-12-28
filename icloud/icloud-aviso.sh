#!/bin/bash
# Los avisos de la sesión de iCloud (los instala icloud.sh montar como
# ~/.local/libexec/mint-macos/icloud-aviso). La acción de los dos abre la hoja de renovar de System
# Preferences (mac-settings appleid --renovar): la contraseña del Apple ID y el código, como Catalina.
#
#   icloud-aviso vencida REMOTO   rclone-icloud-sesion.service, el OnFailure= del montaje: si
#                                 icloud-sesion dejó la marca, el aviso de Catalina (CoreCDP), una
#                                 sola vez por vencimiento
#   icloud-aviso vence REMOTO     rclone-icloud-vence.timer, cada día: primero le pregunta a Apple si
#                                 la sesión sigue viva (icloud-sesion solo pregunta al montar, y la
#                                 sesión puede vencer con el montaje corriendo: 21-12-2026, a los 35
#                                 días, System Preferences decía «On» sin aviso); si venció, deja la
#                                 marca y sale el aviso de «vencida». Si no, desde el día 26 de los
#                                 30 que Apple deja pasar desde el alta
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

aviso_vencida() {
  [ -f "$marca-avisada" ] && return 0
  : > "$marca-avisada"
  avisar "Update Apple ID Settings" "Some account services will not be available until you sign in again." "continue=Continue"
}

# La misma pregunta y los mismos códigos que icloud-sesion.sh. Sin red o con el tope de 25 s no
# concluye nada: la marca queda como estaba.
revisar_sesion() {
  local rclone="$HOME/.local/bin/rclone" salida motivo
  [ -x "$rclone" ] || return 0
  if salida="$(timeout 25 "$rclone" lsf --max-depth 1 --dirs-only --retries 1 --low-level-retries 1 "$remoto:" 2>&1 >/dev/null)"; then
    rm -f "$marca" "$marca-avisada"
  elif motivo="$(grep -Eo -- '(^|[^0-9./:])(401|421|424)([^0-9./:]|$)|INCORRECT_PCS_KEY|Missing PCS' <<<"$salida" | head -1 | tr -d ' ')" && [ -n "$motivo" ]; then
    mkdir -p "$estado"
    printf '%s %s\n' "$(date '+%F %T')" "$motivo" > "$marca"
  fi
}

case "$modo" in
  vencida)
    # Sin la marca el montaje cayó por otra cosa (sin red, el tope de arranques): no es de la sesión.
    [ -f "$marca" ] || exit 0
    aviso_vencida
    ;;
  vence)
    # Si ya venció no se le pregunta más: sin sesión guardada, rclone haría un Sign In completo, y los
    # intentos repetidos pueden bloquear el Apple ID. La marca la quitan la renovación y el montaje.
    [ -f "$marca" ] || revisar_sesion
    if [ -f "$marca" ]; then       # ya venció: el aviso es el otro, una sola vez
      aviso_vencida
      exit 0
    fi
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
