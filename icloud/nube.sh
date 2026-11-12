#!/usr/bin/env bash
# Otra nube (Google Drive, OneDrive o cualquier remoto de rclone) montada como
# carpeta, igual que iCloud Drive: mismo envoltorio de rclone (la clave de
# rclone.conf sale del llavero), caché completa y socket --rc para Fynder.
# Sin sudo. El remoto lo da de alta el usuario con «rclone config»; este guion
# no ve ni guarda nada de la cuenta.
#
#   ./nube.sh montar REMOTO "CARPETA" [SERVICIO]   p. ej. GDrive "$HOME/Google Drive"
#                                                  o OneDrive "$HOME/OneDrive"
#   ./nube.sh quitar REMOTO [SERVICIO]             la vuelta atrás: para y borra el servicio
#   ./nube.sh estado [REMOTO]                      qué remotos hay y qué servicios corren
#   ./nube.sh activar REMOTO [SERVICIO]            en una máquina instalada con la imagen: pone la
#                                                  marca del remoto y arranca su unidad global
#   MINT_MACOS_DESTINO=sistema ./nube.sh plantilla REMOTO "CARPETA en el home" [SERVICIO]
#                                                  la imagen (lib/destino.sh): una unidad global en
#                                                  /usr/local/lib/systemd/user, con %h, que solo arranca
#                                                  si existe ~/.config/mint-macos/nubes/REMOTO
#
# SERVICIO por omisión: rclone-<remoto en minúsculas> (GDrive → rclone-gdrive).
# Solo monta si el remoto existe en el rclone.conf del usuario; si no, no hace nada.
# Requiere el envoltorio de ./icloud.sh instalar (~/.local/bin/rclone).
#
# Variables para probar: NUBE_UNIDADES (~/.config/systemd/user), NUBE_SIN_SYSTEMCTL=1.
set -euo pipefail
source "$(cd "$(dirname "$0")/.." && pwd)/lib/destino.sh"

# El envoltorio de rclone: el del usuario si lo instaló él, si no el de la imagen.
BIN="$HOME/.local/bin/rclone"; [ -x "$BIN" ] || BIN="/usr/local/bin/rclone"
UNIDADES="${NUBE_UNIDADES:-$HOME/.config/systemd/user}"
# La marca de que el usuario conectó ese remoto: sin ella, la unidad global de la imagen no arranca.
# Así no hay que leer rclone.conf (va cifrado y su clave está en el llavero, que no viaja).
MARCAS="${XDG_CONFIG_HOME:-$HOME/.config}/mint-macos/nubes"
CACHE_MAX="${NUBE_CACHE_MAX:-10G}"
# Google Drive y OneDrive avisan sus cambios (ChangeNotify) y rclone pregunta cada
# --poll-interval: la caché de directorios puede durar una semana sin perder nada de
# otro aparato. Con 1h (lo de iCloud, que no avisa) cada carpeta no abierta en la
# última hora volvía al remoto: medido el 27-10-2026, 4 niveles de OneDrive en frío
# 7.5 s contra 0.19 s caliente; 8 niveles, 270 s contra 1 s.
DIR_CACHE="${NUBE_DIR_CACHE:-168h}"
# Al montar se recorren en segundo plano estos niveles, con prioridad baja, para que
# lo de arriba ya esté caliente cuando Fynder lo abra (vfs/refresh no sirve: solo
# refresca lo que ya está en caché). 0 = no se recorre.
CALENTAR="${NUBE_CALENTAR:-4}"
paso() { printf '\n▸ %s\n' "$*"; }
ctl() { [ -n "${NUBE_SIN_SYSTEMCTL:-}" ] && { echo "  (systemctl --user $*)"; return 0; }; systemctl --user "$@"; }

servicio_de() { echo "${2:-rclone-$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9-' '-')}"; }
hay_remoto() { grep -qx "$1:" <<<"$("$BIN" listremotes 2>/dev/null || true)"; }
tipo_de() { "$BIN" listremotes --long 2>/dev/null | awk -v r="$1:" '$1==r {print $2}'; }
# Lo que no se lista. En OneDrive, la bóveda («Personal Vault») pide autenticación aparte
# y en Linux siempre da Input/output error: por omisión no se monta (José, 27-10-2026).
# NUBE_EXCLUIR (patrones de filtro de rclone, separados por «|») lo cambia; vacío = nada.
excluir_de() { if [ -n "${NUBE_EXCLUIR+x}" ]; then echo "$NUBE_EXCLUIR"; elif [ "$(tipo_de "$1")" = onedrive ]; then echo "/Personal Vault/**"; fi; }

unidad_texto() { # remoto carpeta servicio filtros bin [condición]
  local remoto="$1" carpeta="$2" servicio="$3" filtros="$4" BIN="$5" cond="${6:-}"
  # La misma unidad que la de iCloud (icloud.sh, unidad_montaje): ver allí el porqué de cada opción.
  cat <<EOF
[Unit]
Description=$remoto montado en $carpeta (rclone, mint-macos)
After=network-online.target
${cond:+$cond
}
[Service]
Type=notify
${RCLONE_CONFIG:+Environment=RCLONE_CONFIG=$RCLONE_CONFIG}
# rclone.conf va cifrado: la clave la da el envoltorio desde el llavero; si el
# llavero sigue cerrado, el montaje reintenta, nunca pregunta.
Environment=RCLONE_ASK_PASSWORD=false
ExecStartPre=-/bin/rm -f %t/$servicio.sock
ExecStartPre=/bin/mkdir -p "$carpeta"
ExecStart=$BIN mount "$remoto:" "$carpeta" --vfs-cache-mode full --vfs-cache-max-size $CACHE_MAX --cache-dir "%h/.cache/rclone/$servicio" --dir-cache-time $DIR_CACHE --poll-interval 1m$filtros --rc --rc-addr "unix://%t/$servicio.sock" --rc-no-auth
$( [ "$CALENTAR" -gt 0 ] && printf '%s\n' "ExecStartPost=-/bin/sh -c \"nice -n 19 ionice -c3 find '$carpeta' -mindepth 1 -maxdepth $CALENTAR >/dev/null 2>&1 &\"" )
ExecStop=/bin/fusermount -uz "$carpeta"
Restart=on-failure
RestartSec=30

[Install]
WantedBy=default.target
EOF
}

montar() {
  local remoto="${1:?falta REMOTO}" carpeta="${2:?falta CARPETA}" servicio; servicio="$(servicio_de "$1" "${3:-}")"
  case "$carpeta" in /*) ;; *) echo "✗ CARPETA tiene que ser una ruta absoluta"; exit 1 ;; esac
  [ -x "$BIN" ] || { echo "✗ falta el rclone de mint-macos: corre antes ./icloud.sh instalar"; exit 1; }
  if ! hay_remoto "$remoto"; then
    echo "  no hay remoto «$remoto» en rclone.conf: no se monta nada (dalo de alta con «rclone config»)"
    return 0
  fi
  paso "$remoto en $carpeta ($servicio)"
  local filtros="" f; while IFS= read -r f; do [ -n "$f" ] && filtros="$filtros --exclude \"$f\""; done < <(excluir_de "$remoto" | tr '|' '\n')
  [ -n "$filtros" ] && echo "  no se lista:$filtros"
  mkdir -p "$UNIDADES" "$MARCAS"
  unidad_texto "$remoto" "$carpeta" "$servicio" "$filtros" "$BIN" > "$UNIDADES/$servicio.service"
  : > "$MARCAS/$remoto"
  ctl daemon-reload
  ctl enable --now "$servicio.service"
  # enable --now no reinicia una unidad que ya corre: una regenerada seguiría con las opciones viejas.
  ctl restart "$servicio.service"
  echo "  listo: $UNIDADES/$servicio.service (vuelta atrás: $0 quitar $remoto${3:+ $3})"
}

quitar() {
  local remoto="${1:?falta REMOTO}" servicio; servicio="$(servicio_de "$1" "${2:-}")"
  paso "Quitando $servicio"
  local u="$UNIDADES/$servicio.service"
  if [ ! -f "$u" ]; then echo "  no está $u: nada que quitar"; return 0; fi
  grep -q '(rclone, mint-macos)' "$u" || { echo "  ✗ $u no lo hizo mint-macos: no se toca"; exit 1; }
  local carpeta; carpeta="$(sed -n 's/^ExecStop=\/bin\/fusermount -uz "\(.*\)"$/\1/p' "$u")"
  ctl disable --now "$servicio.service" || true
  rm -f "$u"
  ctl daemon-reload
  # La carpeta solo se quita si quedó vacía (desmontada no tiene nada).
  [ -n "$carpeta" ] && rmdir -- "$carpeta" 2>/dev/null && echo "  quitada la carpeta vacía $carpeta"
  echo "  listo. Quedan: el remoto en rclone.conf («rclone config delete $remoto» lo borra) y la caché en ~/.cache/rclone/$servicio."
}

# La imagen: unidad global con %h (cada usuario la ve con su home) y la condición de la marca.
plantilla() {
  es_sistema || { echo "✗ plantilla es para la imagen: MINT_MACOS_DESTINO=sistema"; exit 1; }
  local remoto="${1:?falta REMOTO}" rel="${2:?falta CARPETA (dentro del home)}" servicio; servicio="$(servicio_de "$1" "${3:-}")"
  local filtros="" f; while IFS= read -r f; do [ -n "$f" ] && filtros="$filtros --exclude \"$f\""; done < <(echo "${NUBE_EXCLUIR:-}" | tr '|' '\n')
  mkdir -p "$D_SYSTEMD_USUARIO"
  unidad_texto "$remoto" "%h/$rel" "$servicio" "$filtros" "$R_BIN/rclone" "ConditionPathExists=%E/mint-macos/nubes/$remoto" > "$D_SYSTEMD_USUARIO/$servicio.service"
  # Sin habilitar para todos (11-11-2026, a confirmar con José): cada usuario la habilita al conectar su cuenta
  # («nube.sh activar», o System Preferences ▸ Apple ID). NUBE_PARA_TODOS=1 la deja habilitada para todos, como antes; aun
  # así solo arranca con la marca del usuario.
  [ "${NUBE_PARA_TODOS:-}" != 1 ] || unidad_usuario enable "$servicio.service" >/dev/null 2>&1 || true
  echo "  plantilla: $R_SYSTEMD_USUARIO/$servicio.service (se habilita al conectar la cuenta; arranca si existe ~/.config/mint-macos/nubes/$remoto)"
}

activar() {
  local remoto="${1:?falta REMOTO}" servicio; servicio="$(servicio_de "$1" "${2:-}")"
  hay_remoto "$remoto" || { echo "  no hay remoto «$remoto» en rclone.conf: dalo de alta antes con «rclone config»"; exit 1; }
  mkdir -p "$MARCAS"; : > "$MARCAS/$remoto"
  ctl daemon-reload; ctl enable "$servicio.service" >/dev/null 2>&1 || true; ctl start "$servicio.service"
  echo "  $remoto activado ($servicio)"
}

estado() {
  echo "remotos: $("$BIN" listremotes 2>/dev/null | tr '\n' ' ')"
  for u in "$UNIDADES"/rclone-*.service; do
    [ -f "$u" ] && grep -q '(rclone, mint-macos)' "$u" || continue
    local n; n="$(basename "$u" .service)"
    { [ -z "${1:-}" ] || [ "$n" = "$(servicio_de "$1")" ]; } || continue
    echo "  $n: $(systemctl --user is-active "$n.service" 2>/dev/null || true)"
  done
}

case "${1:-}" in
  montar) shift; montar "$@" ;;
  quitar) shift; quitar "$@" ;;
  estado) shift; estado "$@" ;;
  plantilla) shift; plantilla "$@" ;;
  activar) shift; activar "$@" ;;
  *) sed -n '2,23p' "$0"; exit 2 ;;
esac
