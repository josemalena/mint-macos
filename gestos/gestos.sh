#!/usr/bin/env bash
# gestos/gestos.sh — los gestos del trackpad de la Mac (Monterey) en la sesión Xfce de sapOS, con touchegg.
#
#   gestos.sh                     al entrar (autoarranque): apaga el tap to click que deja el greeter, termina el
#                                 touchegg que haya quedado de otra sesión, escribe ~/.config/touchegg/touchegg.conf,
#                                 y se vuelve el cliente de touchegg, que termina cuando se va su xfce4-session
#   gestos.sh --leer              los ajustes, en JSON (para System Preferences ▸ Trackpad)
#   gestos.sh --poner CLAVE VALOR cambia un ajuste y rehace touchegg.conf (touchegg lo vuelve a leer solo)
#   gestos.sh --escribir          solo rehace touchegg.conf
#
# Los ajustes van en ~/.config/mint-macos/gestos.conf (CLAVE=VALOR); lo que falta toma el valor de fábrica de Monterey.
# Las claves son las opciones de System Preferences ▸ Trackpad ▸ More Gestures:
#   paginas     Swipe between pages             2 (dos dedos: lo hace cada app) | 3 | 2o3 | no          [3]
#   pantallas   Swipe between full-screen apps  3 | 4 | no                                             [3]
#   mission     Mission Control (hacia arriba)  3 | 4 | no                                             [3]
#   expose      App Exposé (hacia abajo)        3 | 4 | no                                             [no]
#   launchpad   Launchpad (pellizco con el pulgar y tres dedos)  si | no                               [si]
#   escritorio  Show Desktop (abrir el pulgar y tres dedos)      si | no                               [si]
# paginas=3 (José, 15-11-2026): atrás y adelante con tres dedos solo en las apps que lo entienden (Firefox, Fynder),
# y ahí el cambio de escritorio pasa a cuatro. Con 2, el gesto de dos dedos es scroll para libinput: touchegg no lo ve
# y queda en manos de cada app. Notification Center (dos dedos desde el borde) no se puede con touchegg en X11.
# Mission Control y App Exposé llaman a mac-mission-control; mientras no esté instalado, esos gestos no se escriben.
# Scroll direction y el clic secundario no van aquí: son de libinput (escritorio/instalar-raton.sh). Tap to click
# sí, al entrar: ver sin_tap.
#
# El touchegg.desktop del paquete touchegg no arranca en sapOS (gestos/instalar.sh lo tapa con Hidden=true): si
# arrancan dos clientes, uno muere con «Another instance of Touchégg is already running».
set -euo pipefail
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
AJUSTES="$CONF/mint-macos/gestos.conf"
SALIDA="$CONF/touchegg/touchegg.conf"
MARCA="<!-- sapOS: lo escribe gestos.sh desde ~/.config/mint-macos/gestos.conf; los cambios a mano se pierden -->"
CLAVES="paginas pantallas mission expose launchpad escritorio"
# Las apps donde tres dedos son atrás y adelante (WM_CLASS, la clase; touchegg las separa con coma).
APPS_PAGINAS="firefox, Firefox, fynder, Fynder"
YO="$(readlink -f "$0")"

# Show Desktop con _NET_SHOWING_DESKTOP (wmctrl -k): el SHOW_DESKTOP de touchegg alterna, y otro pellizco hacia afuera
# devolvía las ventanas; en la Mac se devuelven juntando los dedos.
escritorio_visible() { local v; v="$(xprop -root _NET_SHOWING_DESKTOP 2>/dev/null)"; [ "${v##* }" = 1 ]; }
juntar() {
  if escritorio_visible; then wmctrl -k off
  elif [ "$(valor launchpad)" = si ]; then mac-launchpad
  fi
}

fabrica() { case "$1" in paginas) echo 3 ;; pantallas|mission) echo 3 ;; expose) echo no ;; launchpad|escritorio) echo si ;; esac; }
valido() {
  case "$1=$2" in
    paginas=2|paginas=3|paginas=2o3|paginas=no) ;;
    pantallas=3|pantallas=4|pantallas=no|mission=3|mission=4|mission=no|expose=3|expose=4|expose=no) ;;
    launchpad=si|launchpad=no|escritorio=si|escritorio=no) ;;
    *) return 1 ;;
  esac
}
valor() { # el ajuste guardado si es válido; si no, el de fábrica
  local v=""
  [ -f "$AJUSTES" ] && v="$(sed -n "s/^$1=//p" "$AJUSTES" | tail -n 1)"
  if [ -n "$v" ] && valido "$1" "$v"; then echo "$v"; else fabrica "$1"; fi
}

# Un gesto de touchegg. gesto TIPO DEDOS DIRECCIÓN ACCIÓN [cuerpo de la acción]
gesto() {
  printf '    <gesture type="%s" fingers="%s" direction="%s">\n      <action type="%s">\n' "$1" "$2" "$3" "$4"
  [ -z "${5:-}" ] || printf '%s\n' "$5"
  printf '      </action>\n    </gesture>\n'
}
comando() { printf '        <repeat>false</repeat>\n        <command>%s</command>\n        <on>begin</on>' "$1"; }
teclas() { printf '        <repeat>false</repeat>\n        <modifiers>Alt_L</modifiers>\n        <keys>%s</keys>\n        <on>begin</on>' "$1"; }
# Deslizar a la izquierda trae el escritorio de la derecha (el siguiente), como en la Mac. Sin la animación de touchegg
# (un recuadro de color, nada que ver con la de la Mac, y pesa en la MacBook5,1).
escritorios() { # dedos
  gesto SWIPE "$1" LEFT CHANGE_DESKTOP "        <direction>next</direction>
        <animate>false</animate>"
  gesto SWIPE "$1" RIGHT CHANGE_DESKTOP "        <direction>previous</direction>
        <animate>false</animate>"
}

escribir() {
  local pag pan mis exp lp esc mc=""
  pag="$(valor paginas)"; pan="$(valor pantallas)"; mis="$(valor mission)"; exp="$(valor expose)"
  lp="$(valor launchpad)"; esc="$(valor escritorio)"
  command -v mac-mission-control >/dev/null 2>&1 && mc=mac-mission-control
  mkdir -p "$(dirname "$SALIDA")"
  # Un touchegg.conf que no escribió este guion se guarda una vez, por si era de la persona.
  if [ -f "$SALIDA" ] && ! grep -qF "$MARCA" "$SALIDA" && [ ! -e "$SALIDA.antes-sapos" ]; then
    cp -p "$SALIDA" "$SALIDA.antes-sapos"
  fi
  local t; t="$(mktemp "$SALIDA.XXXXXX")"
  {
    echo "<touchégg>"
    echo "  $MARCA"
    echo "  <settings>"
    echo '    <property name="animation_delay">150</property>'
    echo '    <property name="action_execute_threshold">20</property>'
    echo '    <property name="color">auto</property>'
    echo '    <property name="borderColor">auto</property>'
    echo "  </settings>"
    echo '  <application name="All">'
    [ "$pan" = no ] || escritorios "$pan"
    if [ -n "$mc" ]; then
      [ "$mis" = no ] || gesto SWIPE "$mis" UP RUN_COMMAND "$(comando "$mc")"
      [ "$exp" = no ] || gesto SWIPE "$exp" DOWN RUN_COMMAND "$(comando "$mc --app")"
    fi
    # Juntar: si el escritorio está a la vista, vuelven las ventanas; si no, Launchpad. Abrir: el escritorio. Como en
    # la Mac, donde el mismo pellizco deshace lo que hizo el otro.
    gesto PINCH 4 IN RUN_COMMAND "$(comando "$YO --juntar")"
    [ "$esc" = no ] || gesto PINCH 4 OUT RUN_COMMAND "$(comando "$YO --abrir")"
    echo "  </application>"
    # Atrás y adelante: deslizar a la derecha es atrás (la página llega desde la izquierda), como en la Mac.
    case "$pag" in
      3|2o3)
        echo "  <application name=\"$APPS_PAGINAS\">"
        gesto SWIPE 3 RIGHT SEND_KEYS "$(teclas Left)"
        gesto SWIPE 3 LEFT SEND_KEYS "$(teclas Right)"
        # Ahí los escritorios pasan a cuatro dedos (o se quedan en cuatro).
        [ "$pan" = no ] || escritorios 4
        echo "  </application>"
        ;;
    esac
    echo "</touchégg>"
  } > "$t"
  mv -f "$t" "$SALIDA"
}

leer() {
  local c sep="" out="{"
  for c in $CLAVES; do out="$out$sep\"$c\": \"$(valor "$c")\""; sep=", "; done
  local mc=false; command -v mac-mission-control >/dev/null 2>&1 && mc=true
  printf '%s, "mission_control_instalado": %s}\n' "$out" "$mc"
}

poner() {
  case " $CLAVES " in *" $1 "*) ;; *) echo "gestos.sh: no conozco «$1» (claves: $CLAVES)" >&2; exit 2 ;; esac
  valido "$1" "$2" || { echo "gestos.sh: «$2» no es un valor de $1" >&2; exit 2; }
  mkdir -p "$(dirname "$AJUSTES")"
  local t; t="$(mktemp "$AJUSTES.XXXXXX")"
  { [ ! -f "$AJUSTES" ] || grep -v "^$1=" "$AJUSTES" || true; echo "$1=$2"; } > "$t"
  mv -f "$t" "$AJUSTES"
  escribir
}

# El cliente de touchegg de otra sesión de esta misma persona (la de antes del Log Out, que logind deja «closing») tiene
# el candado del DISPLAY y el nuevo moriría al arrancar. Solo los de este usuario y de otra sesión; el demonio es de root.
# La sesión es el scope de systemd (session-c5.scope). /proc/PID/sessionid no sirve: lightdm no la pone y sale
# 4294967295 en todas (MacBook5,1, 15-11-2026).
sesion_de() { sed -n 's|.*/\(session-[^/]*\.scope\).*|\1|p' "/proc/$1/cgroup" 2>/dev/null; }
limpiar() {
  local p yo s
  yo="$(sesion_de self)"
  [ -n "$yo" ] || return 0
  for p in $(pgrep -u "$(id -u)" -x touchegg || true); do
    s="$(sesion_de "$p")"
    [ "$s" = "$yo" ] && continue
    kill "$p" 2>/dev/null && logger -t sapos-gestos "touchegg $p de ${s:-otra sesión}: terminado" 2>/dev/null || true
  done
  # Que suelte el candado antes de arrancar el nuevo (hasta 2 s).
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -u "$(id -u)" -x touchegg >/dev/null || break
    sleep 0.2
  done
}

# Tap to click apagado, como viene la Mac (José, 15-11-2026). libinput ya lo trae apagado, pero el greeter
# (slick-greeter-mac, como el slick-greeter de Mint) corre slick-greeter-enable-tap-to-click al salir, y X se queda
# con eso para la sesión. Si la persona escogió el suyo en xfconf (canal pointers, lo que escribe System Preferences ▸
# Trackpad), xfsettingsd ya lo aplicó y aquí no se toca.
sin_tap() {
  command -v xinput >/dev/null 2>&1 || return 0
  local id props nombre
  for id in $(xinput list --id-only 2>/dev/null); do
    props="$(xinput list-props "$id" 2>/dev/null)" || continue
    case "$props" in *"libinput Tapping Enabled ("*) ;; *) continue ;; esac
    nombre="$(xinput list --name-only "$id" 2>/dev/null)"
    if command -v xfconf-query >/dev/null 2>&1 \
       && xfconf-query -c pointers -p "/${nombre// /_}/Properties/libinput_Tapping_Enabled" >/dev/null 2>&1; then
      continue
    fi
    xinput set-prop "$id" "libinput Tapping Enabled" 0 2>/dev/null || true
  done
}

case "${1:-}" in
  --leer) leer ;;
  --poner) [ $# -eq 3 ] || { echo "uso: gestos.sh --poner CLAVE VALOR" >&2; exit 2; }; poner "$2" "$3" ;;
  --escribir) escribir ;;
  --juntar) juntar ;;
  --abrir) escritorio_visible || wmctrl -k on ;;
  "")
    sin_tap
    command -v touchegg >/dev/null 2>&1 || exit 0
    limpiar
    escribir
    # touchegg se va con la sesión: no sale solo al cerrarla, y la sesión de logind se quedaba en «closing» hasta la
    # próxima entrada, cuando limpiar lo terminaba (16-11-2026). limpiar se queda para un touchegg que haya sobrevivido
    # de todas formas (un xfce4-session matado).
    # Lo normal: nos arrancó xfce4-session. Entonces touchegg toma nuestro lugar, como hijo directo de xfce4-session, con
    # PR_SET_PDEATHSIG: el kernel le manda TERM cuando la sesión se va. Sin bash residente ni ciclo (antes: uno que
    # revisaba cada 5 s; tampoco relanzaba touchegg si se caía). setpriv es de util-linux.
    SESION_PID="$PPID"
    if [ "$(ps -o comm= -p "$SESION_PID" 2>/dev/null)" = xfce4-session ] && command -v setpriv >/dev/null 2>&1; then
      exec setpriv --pdeathsig TERM touchegg
    fi
    # Si no (arrancado a mano, o sin setpriv): se vigila el xfce4-session más nuevo y, cuando se va, se termina este
    # touchegg (solo este).
    [ "$(ps -o comm= -p "$SESION_PID" 2>/dev/null)" = xfce4-session ] \
      || SESION_PID="$(pgrep -n -u "$(id -u)" -x xfce4-session || true)"
    [ -n "$SESION_PID" ] || exec touchegg
    touchegg &
    T=$!
    trap 'kill "$T" 2>/dev/null' TERM INT HUP
    while kill -0 "$SESION_PID" 2>/dev/null && kill -0 "$T" 2>/dev/null; do sleep 5; done
    kill "$T" 2>/dev/null || true
    wait "$T" 2>/dev/null || true
    ;;
  *) echo "uso: gestos.sh [--leer | --poner CLAVE VALOR | --escribir]" >&2; exit 2 ;;
esac
