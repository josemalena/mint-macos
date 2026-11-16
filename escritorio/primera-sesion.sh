#!/bin/bash
# escritorio/primera-sesion.sh — lo poco que tiene que vivir en el home de cada usuario de sapOS, porque el programa
# que lo usa solo lo lee de ahí. Se hace la primera vez que el usuario entra, y otra vez cuando una versión nueva del
# paquete lo cambia, si el usuario no lo tocó. Todo lo demás (el tema, la barra, los applets, los atajos, los ajustes
# del Dock, el menú global) sale de /usr y de la base de dconf de sistema, y se actualiza con «apt upgrade».
# Lo instala mint-macos-escritorio en /usr/local/lib/mint-macos/escritorio (paquete/deb/ESCRITORIO-SISTEMA.md).
#
#   primera-sesion.sh --keyd     ~/.config/keyd/app.conf (keyd-application-mapper no lee otro) y arranca el mapper
#   primera-sesion.sh --dock     los lanzadores del Dock en el orden de la Mac, antes de que Muelle ponga los suyos
#                                (Muelle llena la carpeta con sus genéricos si la encuentra vacía), y arranca Muelle
#                                después de la barra, subiendo desde abajo
#   primera-sesion.sh --despues-del-dock PROGRAMA [ARG…]  arranca PROGRAMA cuando el escritorio ya salió (o a los 15 s): lo
#                                residente que no hace falta al entrar (Launchpad, System Preferences, Spotlyte) no le
#                                quita CPU a la barra ni al Dock
#   primera-sesion.sh --sesion   en cada entrada, la ruta del fondo de pantalla en ~/.cache/mint-macos/fondo-actual
#                                (la pinta limpiar-raiz.sh en la raíz de X al entrar la próxima vez, para que lo primero
#                                que se vea sea el fondo y no un negro); y en Cinnamon, el formato del reloj de la barra:
#                                Cinnamon guarda la configuración de cada applet en el home y la crea al cargarlo
#   primera-sesion.sh --tema-xfce  mientras dura la sesión Xfce, el tema de Appearance (System Preferences ▸ General)
#                                en xfconf: el servicio Apariencia1 cambia el gtk-theme de Cinnamon, y Xfce lee el suyo
#                                (xsettings y xfwm4). Sin esto, elegir Light no cambiaba nada (José, 15-11-2026)
set -u
# Las dos carpetas del paquete; las pruebas las cambian por las de una raíz falsa.
SISTEMA="${MINT_MACOS_ESCRITORIO:-/usr/local/lib/mint-macos/escritorio}"
COMPARTIDO="${MINT_MACOS_COMPARTIDO:-/usr/local/share/mint-macos}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
ESTADO="${XDG_STATE_HOME:-$HOME/.local/state}/mint-macos/escritorio"
mkdir -p "$ESTADO"

suma() { sha256sum < "$1" | cut -d' ' -f1; }

# poner ORIGEN DESTINO: lo copia si no existe, o si es la misma copia que se puso la última vez (el usuario no la tocó).
# Guarda la suma de lo que puso; un archivo que el usuario cambió se queda como está.
poner() {
  local marca vieja
  marca="$ESTADO/$(echo "${2#"$HOME"/}" | tr '/' '_').sha256"
  vieja="$(cat "$marca" 2>/dev/null || true)"
  [ -f "$1" ] || return 0
  if [ ! -e "$2" ] || { [ -n "$vieja" ] && [ "$(suma "$2")" = "$vieja" ]; }; then
    install -D -m 644 "$1" "$2" && suma "$1" > "$marca"
  fi
}

# hecho PASO VERSIÓN: verdadero si ese paso ya se hizo en esa versión; si no, lo anota y devuelve falso.
hecho() {
  local f="$ESTADO/$1.version"
  [ "$(cat "$f" 2>/dev/null)" = "$2" ] && return 0
  echo "$2" > "$f"; return 1
}

case "${1:-}" in
  --keyd)
    poner "$COMPARTIDO/keyd/app.conf" "$CONF/keyd/app.conf"
    exec keyd-application-mapper -d ;;

  --dock)
    # Solo la primera vez (la carpeta no existe): después los lanzadores son del usuario, como en la Mac.
    if [ ! -d "$CONF/muelle/dock1/launchers" ]; then
      DOCK=muelle PLANK_SOLO_LANZADORES=1 PLANK_MONITOR="" bash "$SISTEMA/plank/configurar.sh" >/dev/null 2>&1 || true
    fi
    # El Dock entra después de la barra completa (José, 12-11-2026): la que entra escribe
    # $XDG_RUNTIME_DIR/mint-macos-entrada con el id de la sesión (en Cinnamon, la extensión entrada@macos; en Xfce,
    # mac-barra-instalador --escritorio). Tope de 150 s, como el de la barra: nunca se queda sin Dock.
    # Muelle arranca ENSEGUIDA, escondido (hide-mode auto), y solo se muestra con la marca: así carga mientras la barra
    # carga, y no después (Arranque, 15-11-2026: muelle tardaba 2–5 s en salir por arrancar recién con la marca). Sube
    # desde abajo al pasar a siempre visible. Solo si el usuario lo tiene siempre visible; si no, arranca con lo suyo.
    MARCA="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/mint-macos-entrada"
    DOCK_LISTO="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/mint-macos-dock"
    CLAVE=/org/mintmacos/muelle/docks/dock1/hide-mode
    # El modo del usuario se guarda mientras dura el «auto» de la entrada: si la sesión se corta antes de devolverlo, la
    # próxima entrada lo devuelve primero (si no, el «auto» quedaría como si fuera suyo).
    GUARDADO="${XDG_CACHE_HOME:-$HOME/.cache}/mint-macos/muelle-hide-mode"
    if [ -s "$GUARDADO" ]; then
      dconf write "$CLAVE" "$(cat "$GUARDADO")" 2>/dev/null || true
      rm -f "$GUARDADO"
    fi
    MODO="$(dconf read "$CLAVE" 2>/dev/null)"
    ESCONDIDO=""
    if [ -z "$MODO" ] || [ "$MODO" = "'none'" ]; then
      mkdir -p "$(dirname "$GUARDADO")" && echo "${MODO:-'none'}" > "$GUARDADO"
      dconf write "$CLAVE" "'auto'" 2>/dev/null && ESCONDIDO=1
    fi
    muelle &
    DOCK_PID=$!
    if [ "${XDG_CURRENT_DESKTOP:-}" = XFCE ] || { [ "${XDG_CURRENT_DESKTOP:-}" = X-Cinnamon ] \
       && grep -q "entrada@macos" <<<"$(gsettings get org.cinnamon enabled-extensions 2>/dev/null || true)"; }; then
      for _ in $(seq 1 600); do
        [ "$(cat "$MARCA" 2>/dev/null)" = "${XDG_SESSION_ID:-sin-sesion}" ] && break
        sleep 0.25
      done
    fi
    if [ -n "$ESCONDIDO" ]; then
      dconf write "$CLAVE" "$(cat "$GUARDADO")" 2>/dev/null || dconf reset "$CLAVE" 2>/dev/null || true
      rm -f "$GUARDADO"
    fi
    echo "${XDG_SESSION_ID:-sin-sesion}" > "$DOCK_LISTO"
    wait "$DOCK_PID"
    exit $? ;;

  --despues-del-dock)
    shift
    [ $# -gt 0 ] || { echo "uso: $0 --despues-del-dock PROGRAMA [ARG…]" >&2; exit 2; }
    # Se espera a lo que se VE: la ventana del escritorio (tipo DESKTOP, la de xfdesktop) en _NET_CLIENT_LIST, que sale
    # después del Dock; un segundo más para que termine de pintar. Tope de 15 s, para que nunca se quede sin arrancar.
    # La marca de --dock no sirve: Muelle la escribe al arrancar escondido, y con la barra temprana llegaba a +3,9 s y el
    # trío peleaba la CPU con el Dock y xfdesktop mientras pintaban (Arranque, c37 del 16-11-2026). Sin xprop, la marca.
    hay_escritorio() {
      local w
      for w in $(xprop -root _NET_CLIENT_LIST 2>/dev/null | grep -o '0x[0-9a-f]*'); do
        xprop -id "$w" _NET_WM_WINDOW_TYPE 2>/dev/null | grep -q _NET_WM_WINDOW_TYPE_DESKTOP && return 0
      done
      return 1
    }
    DOCK_LISTO="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/mint-macos-dock"
    for _ in $(seq 1 60); do
      if command -v xprop >/dev/null; then
        hay_escritorio && { sleep 1; break; }
      else
        [ "$(cat "$DOCK_LISTO" 2>/dev/null)" = "${XDG_SESSION_ID:-sin-sesion}" ] && { sleep 1; break; }
      fi
      sleep 0.25
    done
    exec "$@" ;;

  --tema-xfce)
    T_ACTUAL=""
    # El tema de la versión de macOS activa (version.json «tema»: Monterey → Samana, Catalina → Constanza): Appearance da
    # Constanza-Claro/Oscuro(-acento) y aquí se cambia la base por la de la versión, si ese tema está instalado (José,
    # 15-11-2026: Light → Samana-Claro, Dark → Samana-Oscuro con Monterey; al momento, también al cambiar de versión).
    base_de_version() {
      local v; v="$(mint-macos-version 2>/dev/null | sed -n 's/^activa: //p')"
      for d in "$HOME/.local/share/mint-macos/macos" "$COMPARTIDO/macos"; do
        [ -f "$d/$v/version.json" ] && { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("tema",""))' "$d/$v/version.json" 2>/dev/null; return; }
      done
    }
    poner_tema() {
      local t b
      t="$(gsettings get org.cinnamon.desktop.interface gtk-theme 2>/dev/null | tr -d "'")"
      b="$(base_de_version)"
      [ -n "$b" ] && [ "$b" != Constanza ] && [ -d "/usr/share/themes/${t/Constanza/$b}" ] && t="${t/Constanza/$b}"
      [ -n "$t" ] && [ "$t" != "$T_ACTUAL" ] && [ -d "/usr/share/themes/$t" ] || return 0
      T_ACTUAL="$t"
      xfconf-query -c xsettings -p /Net/ThemeName -n -t string -s "$t" 2>/dev/null || true
      [ -d "/usr/share/themes/$t/xfwm4" ] && { xfconf-query -c xfwm4 -p /general/theme -n -t string -s "$t" 2>/dev/null || true; }
    }
    poner_tema
    # Se va con la sesión: dconf watch no sale solo cuando se cierra, y la sesión se quedaba en «closing» (15-11). Se
    # vigila el xfce4-session que nos arrancó y, cuando se va, se termina este dconf watch (solo este, no el de otra sesión).
    SESION_PID="$PPID"
    [ "$(ps -o comm= -p "$SESION_PID" 2>/dev/null)" = xfce4-session ] || SESION_PID="$(pgrep -n -u "$(id -u)" -x xfce4-session)"
    coproc VIGIA { exec dconf watch /org/cinnamon/desktop/interface/gtk-theme; }
    if [ -n "$SESION_PID" ]; then
      ( while kill -0 "$SESION_PID" 2>/dev/null; do sleep 5; done; kill "$VIGIA_PID" 2>/dev/null ) &
      # La versión de macOS activa (mint-macos-version --poner la cambia al momento): cuando cambia, el tema otra vez.
      ( ACTIVA="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/mint-macos/macos.json"; antes="$(cat "$ACTIVA" 2>/dev/null)"
        while kill -0 "$SESION_PID" 2>/dev/null; do
          sleep 2; ahora="$(cat "$ACTIVA" 2>/dev/null)"
          [ "$ahora" != "$antes" ] && { antes="$ahora"; T_ACTUAL=""; poner_tema; }
        done ) &
    fi
    while read -r linea <&"${VIGIA[0]}"; do
      case "$linea" in /*) ;; *) poner_tema ;; esac   # dconf watch da la clave y en la línea de abajo el valor nuevo
    done ;;

  --sesion)
    # La primera vez, el fondo de Monterey («Monterey Graphic»), como una Mac nueva (José, 15-11-2026); el gris queda de
    # respaldo y para la entrada. Solo si la cuenta no escogió otro y si está la foto (la ISO personal, de los recursos de
    # la Mac; la pública no la trae y sigue en gris). El fondo de verdad es org.cinnamon.desktop.background (lo cambia
    # System Preferences); en Xfce, login/fondo.sh lo copia a xfdesktop, y aquí también, por si aún no corre.
    POR_DEFECTO="$COMPARTIDO/fondos/fotos/Monterey Graphic.jpg"
    if [ -f "$POR_DEFECTO" ] && ! hecho fondo-monterey 1; then
      ACTUAL="$(gsettings get org.cinnamon.desktop.background picture-uri 2>/dev/null | sed "s/^'//; s/'$//")"
      case "$ACTUAL" in
        ''|*/backgrounds/linuxmint*|*/xfce4/backdrops/*|*linuxmint*)
          URI="file://$(printf '%s' "$POR_DEFECTO" | sed 's/ /%20/g')"
          gsettings set org.cinnamon.desktop.background picture-uri "$URI" 2>/dev/null || true
          gsettings set org.cinnamon.desktop.background picture-options zoom 2>/dev/null || true
          if [ "${XDG_CURRENT_DESKTOP:-}" = XFCE ]; then
            for M in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | sed -n 's#^\(/backdrop/screen0/monitor[^/]*\)/.*#\1#p' | sort -u); do
              for W in 0 1 2 3; do
                xfconf-query -c xfce4-desktop -p "$M/workspace$W/last-image" -n -t string -s "$POR_DEFECTO" 2>/dev/null || true
                xfconf-query -c xfce4-desktop -p "$M/workspace$W/image-style" -n -t int -s 5 2>/dev/null || true
              done
            done
          fi ;;
      esac
    fi
    # El fondo de esta sesión, para la próxima entrada (José, 12-11-2026: lo primero que sale es el fondo).
    FONDO=""
    case "${XDG_CURRENT_DESKTOP:-}" in
      X-Cinnamon) FONDO="$(gsettings get org.cinnamon.desktop.background picture-uri 2>/dev/null | sed "s/^'//; s/'$//")" ;;
      # En Xfce, la imagen solo cuenta si el escritorio la enseña: image-style 0 es «ninguna» (el gris liso de sapOS),
      # aunque last-image siga con la de Mint (José, 15-11: salía el fondo de Mint al entrar y después el gris).
      XFCE)
        for M in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | sed -n 's#/workspace0/image-style$##p'); do
          [ "$(xfconf-query -c xfce4-desktop -p "$M/workspace0/image-style" 2>/dev/null)" = 0 ] && continue
          FONDO="$(xfconf-query -c xfce4-desktop -p "$M/workspace0/last-image" 2>/dev/null)" && break
        done ;;
    esac
    FONDO="${FONDO#file://}"
    FONDO="$(printf '%b' "${FONDO//%/\\x}")"   # file:///a%20b → /a b
    if [ -n "$FONDO" ] && [ -r "$FONDO" ]; then
      mkdir -p "$HOME/.cache/mint-macos" && printf '%s\n' "$FONDO" > "$HOME/.cache/mint-macos/fondo-actual"
    else
      rm -f "$HOME/.cache/mint-macos/fondo-actual"   # color liso: la próxima entrada sale en gris, no con la foto de antes
    fi
    # El reloj: «Sat Oct 10 12:32 PM», sin comas y con PM en mayúscula (cinnamon/barra.sh). El número de la instancia
    # (13) es el de enabled-applets por defecto (zz_mint-macos.gschema.override).
    [ "${XDG_CURRENT_DESKTOP:-}" = X-Cinnamon ] || exit 0
    hecho reloj 1 && exit 0
    CAL="$CONF/cinnamon/spices/calendar@cinnamon.org/13.json"
    for _ in $(seq 1 30); do [ -f "$CAL" ] && break; sleep 1; done
    if [ ! -f "$CAL" ]; then rm -f "$ESTADO/reloj.version"; exit 0; fi   # se intenta en la próxima sesión
    python3 -I - "$CAL" <<'PY' || exit 0
import json, sys
f = sys.argv[1]
d = json.load(open(f))
d['use-custom-format']['value'] = True
d['custom-format']['value'] = '%a %b %-d %-I:%M %p'
json.dump(d, open(f, 'w'), indent=4)
PY
    gdbus call --session --dest org.Cinnamon --object-path /org/Cinnamon \
      --method org.Cinnamon.ReloadXlet 'calendar@cinnamon.org' 'APPLET' >/dev/null 2>&1 || true ;;

  *) echo "uso: $0 --keyd | --dock | --despues-del-dock PROGRAMA… | --sesion | --tema-xfce" >&2; exit 2 ;;
esac
