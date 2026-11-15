#!/usr/bin/env bash
# El fondo de escritorio de esta persona para el login y el bloqueo (slick-greeter-mac).
#
#   ./fondo.sh              instala: el exportador, y un servicio de usuario que lo corre al entrar y al salir
#   ./fondo.sh --quitar     lo deja como estaba (el greeter vuelve al fondo de Catalina de esta cuenta)
#   ./fondo.sh --exportar   copia el fondo actual ahora (lo llaman el servicio al salir y el bloqueo)
#   ./fondo.sh --vigilar    copia el fondo ahora y otra vez cada vez que cambia (el servicio, mientras dura la sesión):
#                           el login enseña siempre el fondo de ahora, aunque el systemd de usuario no se vaya al
#                           cerrar la sesión (una sesión ssh abierta lo mantiene vivo y entonces no corre ExecStop)
#
# El greeter corre como «lightdm» y no lee el $HOME: cada sesión deja una copia en /var/lib/mint-macos/login-fondos
# (la carpeta y un archivo vacío por cuenta los crea `sudo login/instalar.sh`; solo el dueño puede escribir el suyo).
# En sapOS (modo sistema) la carpeta es 1777 y el archivo lo crea aquí la propia cuenta, legible por lightdm (644).
# El greeter enseña el de la última persona que entró en la lista y el de quien bloqueó al desbloquear.
# Sin esa carpeta no hace nada: es inofensivo instalarlo antes que el greeter.
set -euo pipefail

FONDOS="${MINT_MACOS_LOGIN_FONDOS:-/var/lib/mint-macos/login-fondos}"
BIN="$HOME/.local/bin/mint-macos-fondo-login"
UNIDAD="$HOME/.config/systemd/user/mint-macos-fondo-login.service"
ESTADO="${XDG_STATE_HOME:-$HOME/.local/state}/mint-macos"
USUARIO="$(id -un)"

exportar() {
  local destino="$FONDOS/$USUARIO.jpg"
  # sapOS: la carpeta es 1777 y el archivo de esta cuenta todavía no existe; se crea (644, para que lightdm lo lea).
  if [ ! -e "$destino" ] && [ ! -L "$destino" ] && [ -d "$FONDOS" ] && [ -w "$FONDOS" ]; then
    (umask 022; : > "$destino") 2>/dev/null || exit 0
  fi
  [ -w "$destino" ] && [ ! -L "$destino" ] || exit 0   # sin carpeta, sin archivo de esta cuenta o un enlace: nada que hacer
  # El fondo del escritorio (dconf se lee sin bus de sesión, así que sirve también al cerrar la sesión).
  local uri
  uri="$(dconf read /org/cinnamon/desktop/background/picture-uri 2>/dev/null | sed "s/^'//; s/'\$//")"
  local ruta
  case "$uri" in
    file://*)       # sin Python: se quita el esquema y se deshacen los %XX
      ruta="$(printf '%s' "${uri#file://}" | sed 's/\\/\\\\/g; s/%\([0-9A-Fa-f][0-9A-Fa-f]\)/\\x\1/g')"
      ruta="$(printf '%b' "$ruta")" ;;
    *) ruta="" ;;
  esac
  # Sin foto (color liso, el gris de sapOS): un JPEG gris, no el archivo vacío. Con el archivo vacío el greeter se
  # quedaba con el fondo de la cuenta anterior de la lista (José, 15-11: «Ese no es el fondo de ese usuario»).
  if [ -z "$ruta" ] || [ ! -f "$ruta" ]; then
    [ "$(cat "$ESTADO/fondo-login.sello" 2>/dev/null || true)" = gris ] && [ -s "$destino" ] && exit 0
    TMP="$(mktemp --suffix=.jpg)"
    trap 'rm -f "$TMP"' EXIT
    convert -size 64x40 'xc:#3D3D3D' -strip -quality 95 "$TMP" && cat "$TMP" > "$destino"
    mkdir -p "$ESTADO"; printf gris > "$ESTADO/fondo-login.sello"
    exit 0
  fi
  # Solo se rehace si cambió la foto.
  local sello
  sello="$ruta|$(stat -c '%Y|%s' "$ruta")"
  mkdir -p "$ESTADO"
  if [ -s "$destino" ] && [ "$(cat "$ESTADO/fondo-login.sello" 2>/dev/null || true)" = "$sello" ]; then exit 0; fi
  TMP="$(mktemp --suffix=.jpg)"
  trap 'rm -f "$TMP"' EXIT
  # A lo sumo 3840 px (una pantalla 4K) y sin metadatos: el greeter la escala a su pantalla.
  convert "${ruta}[0]" -auto-orient -resize '3840x3840>' -strip -quality 90 "$TMP"
  cat "$TMP" > "$destino"                           # en el sitio: la carpeta es de root y no deja renombrar
  printf '%s' "$sello" > "$ESTADO/fondo-login.sello"
}

# En Xfce el escritorio lo pinta xfdesktop con su propio ajuste (xfconf xfce4-desktop): se le pone el mismo fondo, en
# «zoom» (image-style 5), en todos los monitores y escritorios, para que el escritorio, la barra de Monterey (que pinta
# el fondo debajo) y el login muestren lo mismo. El fondo de verdad sigue siendo uno: org.cinnamon.desktop.background.
al_escritorio_xfce() {
  command -v xfconf-query >/dev/null || return 0
  pgrep -x -u "$(id -u)" xfdesktop >/dev/null || return 0   # solo con el escritorio de Xfce corriendo
  local uri ruta p
  uri="$(dconf read /org/cinnamon/desktop/background/picture-uri 2>/dev/null | sed "s/^'//; s/'\$//")"
  case "$uri" in file://*) ruta="$(printf '%b' "$(printf '%s' "${uri#file://}" | sed 's/%\([0-9A-Fa-f][0-9A-Fa-f]\)/\\x\1/g')")" ;; *) return 0 ;; esac
  [ -f "$ruta" ] || return 0
  for p in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E '/workspace[0-9]+/last-image$'); do
    xfconf-query -c xfce4-desktop -p "$p" -s "$ruta" 2>/dev/null || true
    xfconf-query -c xfce4-desktop -p "${p%/last-image}/image-style" -n -t int -s 5 2>/dev/null || true
  done
}

case "${1:-}" in
  --exportar) exportar ;;
  --vigilar)
    ( exportar )
    # xfdesktop arranca después que este servicio: se le pone el fondo apenas aparece (hasta 60 s).
    ( for _ in $(seq 60); do pgrep -x -u "$(id -u)" xfdesktop >/dev/null && { sleep 2; al_escritorio_xfce; break; }; sleep 1; done ) &
    # dconf watch escribe la clave y el valor nuevo en cada cambio (necesita el bus de la sesión del usuario).
    dconf watch /org/cinnamon/desktop/background/picture-uri | while read -r linea; do
      case "$linea" in /*) ( exportar ); al_escritorio_xfce ;; esac
    done ;;
  --quitar)
    systemctl --user disable --now mint-macos-fondo-login.service 2>/dev/null || true
    rm -f "$UNIDAD" "$BIN" "$ESTADO/fondo-login.sello"
    systemctl --user daemon-reload 2>/dev/null || true
    [ -w "$FONDOS/$USUARIO.jpg" ] && : > "$FONDOS/$USUARIO.jpg"
    echo "Quitado: el login vuelve al fondo de Catalina para $USUARIO." ;;
  "")
    command -v convert >/dev/null || { echo "✗ Falta ImageMagick (convert): sudo apt install imagemagick" >&2; exit 1; }
    install -Dm755 "$0" "$BIN"
    mkdir -p "$(dirname "$UNIDAD")"
    cat > "$UNIDAD" <<UNI
[Unit]
Description=Fondo de escritorio para la pantalla de inicio (mint-macos)

[Service]
ExecStart=$BIN --vigilar
ExecStop=$BIN --exportar
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
UNI
    systemctl --user daemon-reload
    systemctl --user enable --now mint-macos-fondo-login.service
    echo "Instalado: $BIN y el servicio de usuario (corre al entrar y al salir)."
    if [ -d "$FONDOS" ]; then echo "Fondo exportado a $FONDOS/$USUARIO.jpg"
    else echo "Falta la carpeta $FONDOS: corre  sudo login/instalar.sh  (crea la carpeta y un archivo por cuenta)."; fi ;;
  *) echo "uso: $0 [--quitar | --exportar]" >&2; exit 2 ;;
esac
