#!/usr/bin/env bash
# iCloud Drive (y, si se quiere, Fotos) en Linux con rclone, montado como una
# carpeta y en el lateral de Fynder, como en el Finder. Sin sudo.
#
#   ./icloud.sh instalar     el rclone oficial (versión fija, checksum) en ~/.local/bin
#   ./icloud.sh alta         guía el alta del remoto «icloud» con rclone config:
#                            el Apple ID, la contraseña y el código los escribe
#                            el usuario; este guion no los ve ni los guarda
#   ./icloud.sh montar       el servicio de usuario que monta ~/iCloud Drive, los
#                            avisos de la sesión y la entrada en Fynder. Correrlo
#                            otra vez pone al día una instalación de antes
#   ./icloud.sh marcador     los marcadores que viven en iCloud Drive (selector de
#                            archivos) salen solo si iCloud contesta. Lo pone
#                            también montar; aparte, no toca el montaje
#   ./icloud.sh fotos        además, Fotos en solo lectura (~/Pictures/iCloud Photos)
#   ./icloud.sh estado       qué hay y cuándo vence la sesión
#   ./icloud.sh renovar      rclone reconnect (cada 30 días lo pide Apple). Sin
#                            terminal: System Preferences ▸ Apple ID, o «Continue»
#                            en el aviso (mac-settings appleid --renovar)
#   ./icloud.sh cifrar       rclone.conf entero cifrado, con su clave (al azar) en el
#                            llavero (José, 18-10-2026): la contraseña del Apple ID
#                            deja de estar recuperable en el disco
#   ./icloud.sh descifrar    la vuelta atrás: rclone.conf en claro otra vez
#   ./icloud.sh deshacer     quita servicios, aviso y la entrada de Fynder
#                            (el remoto queda en rclone.conf; se borra con
#                            «rclone config delete icloud»)
#
# OJO: el backend iclouddrive de rclone es experimental («Tier 4»). Requisitos
# del lado de Apple: en el iPhone, Ajustes → [nombre] → iCloud → «Access
# iCloud Data on the Web» encendido; la contraseña normal del Apple ID (no una
# de aplicación) y el código de 2FA. La sesión dura 30 días.
#
# Variables para probar sin la cuenta: ICLOUD_REMOTO (icloud), ICLOUD_CARPETA
# (~/iCloud Drive), ICLOUD_SERVICIO (rclone-icloud), RCLONE_CONFIG, y
# ICLOUD_SIN_FYNDER=1 para no tocar el lateral de Fynder.
set -euo pipefail

# RCLONE_VERSION y RCLONE_SHA256 (por arquitectura): el manifiesto.
source "$(cd "$(dirname "$0")/.." && pwd)/versiones.sh"
YO="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
# ~/.local/bin/rclone es un envoltorio: pone el --password-command (la clave de
# rclone.conf sale del llavero, por mint-macos-appleid --clave-config) y corre el
# binario de verdad. Así lo usa igual quien llame a rclone: el montaje, Spotlyte,
# System Preferences y la terminal.
BIN="$HOME/.local/bin/rclone"
REAL="$HOME/.local/lib/mint-macos/rclone/rclone"
AYUDANTE="$HOME/.local/lib/mint-macos/mint-macos-appleid"
REMOTO="${ICLOUD_REMOTO:-icloud}"
CARPETA="${ICLOUD_CARPETA:-$HOME/iCloud Drive}"
FOTOS_REMOTO="${REMOTO}-fotos"
FOTOS_CARPETA="${ICLOUD_FOTOS:-$HOME/Pictures/iCloud Photos}"
SERVICIO="${ICLOUD_SERVICIO:-rclone-icloud}"
UNIDADES="$HOME/.config/systemd/user"
ESTADO="$HOME/.local/state/mint-macos"
ALTA="$ESTADO/$REMOTO-alta"                # fecha del alta o de la última renovación
VENCIDA="$ESTADO/$REMOTO-vencida"          # la deja icloud-sesion si Apple ya no acepta la sesión
LIBEXEC="$HOME/.local/libexec/mint-macos"
CACHE_MAX="${ICLOUD_CACHE_MAX:-10G}"
paso() { printf '\n▸ %s\n' "$*"; }

arquitectura() { case "$(uname -m)" in x86_64) echo amd64 ;; aarch64) echo arm64 ;; *) echo "✗ arquitectura $(uname -m) sin binario fijado" >&2; exit 1 ;; esac; }

envoltorio() { # [ruta] (por omisión ~/.local/bin/rclone; la imagen lo pone en /usr/local/bin)
  local dest="${1:-$BIN}"
  # Un rclone de antes (el binario mismo en ~/.local/bin) pasa a su sitio.
  if [ -z "${1:-}" ] && [ -f "$BIN" ] && ! grep -q 'mint-macos-appleid' "$BIN" 2>/dev/null; then
    install -D -m 755 "$BIN" "$REAL"
  fi
  install -D -m 755 /dev/stdin "$dest" <<'EOF'
#!/bin/sh
# rclone de mint-macos (lo pone icloud/icloud.sh): rclone.conf va cifrado y su clave
# la da el llavero, por mint-macos-appleid --clave-config. Sin el ayudante, rclone a secas.
# Lo del usuario si está; si no, lo de la imagen (/usr/local, lib/destino.sh).
A="$HOME/.local/lib/mint-macos/mint-macos-appleid"; [ -x "$A" ] || A=/usr/local/lib/mint-macos/mint-macos-appleid
R="$HOME/.local/lib/mint-macos/rclone/rclone"; [ -x "$R" ] || R=/usr/local/lib/mint-macos/rclone/rclone
if [ -z "${RCLONE_PASSWORD_COMMAND:-}" ] && [ -x "$A" ]; then
  RCLONE_PASSWORD_COMMAND="$A --clave-config"; export RCLONE_PASSWORD_COMMAND
fi
exec "$R" "$@"
EOF
}

instalar() {
  paso "rclone $RCLONE_VERSION en ~/.local/lib/mint-macos/rclone, con su envoltorio en ~/.local/bin (el del sistema no se toca)"
  envoltorio
  if [ -x "$REAL" ] && "$REAL" version 2>/dev/null | head -1 | grep -Eqx "rclone $RCLONE_VERSION(-mint[0-9]+)?"; then   # -mintN: icloud/rclone/compilar.sh
    echo "  ya está"; return
  fi
  local a tmp; a="$(arquitectura)"; tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/r.zip" "https://downloads.rclone.org/$RCLONE_VERSION/rclone-$RCLONE_VERSION-linux-$a.zip"
  echo "${RCLONE_SHA256[$a]}  $tmp/r.zip" | sha256sum -c --quiet - || { echo "  ✗ el checksum no cuadra: no se instala"; exit 1; }
  unzip -q -j "$tmp/r.zip" "rclone-$RCLONE_VERSION-linux-$a/rclone" -d "$tmp"
  install -D -m 755 "$tmp/rclone" "$REAL"
  echo "  $("$REAL" version | head -1) (checksum verificado)"
}

alta() {
  instalar
  paso "Alta del remoto «$REMOTO» (iCloud Drive)"
  if "$BIN" listremotes 2>/dev/null | grep -qx "$REMOTO:"; then
    echo "  ya existe «$REMOTO:». Si la sesión venció: $0 renovar"; return
  fi
  cat <<EOF
  Antes, en el iPhone: Ajustes → [tu nombre] → iCloud → «Access iCloud Data
  on the Web» encendido. Ten el iPhone a mano: llega un código de 6 dígitos.

  Solo se piden tres cosas: el Apple ID, su contraseña NORMAL (no una de
  aplicación) y el código. Quedan solo en ${RCLONE_CONFIG:-~/.config/rclone/rclone.conf},
  en tu \$HOME; la contraseña no sale en pantalla, y en la lista de procesos
  solo aparece oscurecida (lo mismo que guarda rclone.conf).
EOF
  local id clave oscura
  read -r -p "  Apple ID (correo): " id
  [ -n "$id" ] || { echo "  no se hizo nada"; return; }
  read -r -s -p "  Contraseña del Apple ID: " clave; echo
  [ -n "$clave" ] || { echo "  no se hizo nada"; return; }
  # Se oscurece por stdin («rclone obscure -») para que la clave en claro no
  # vaya en la línea de comandos (ps la mostraría); a create va ya oscurecida.
  oscura="$(printf '%s' "$clave" | "$BIN" obscure -)"; clave=""
  echo "  Conectando con Apple; cuando lo pida, escribe el código que llegó al iPhone."
  # create sin --non-interactive pregunta en la terminal lo que falte: el 2FA.
  "$BIN" config create "$REMOTO" iclouddrive apple_id="$id" password="$oscura" --no-obscure
  "$BIN" listremotes | grep -qx "$REMOTO:" || { echo "  ✗ no quedó el remoto «$REMOTO»"; exit 1; }
  mkdir -p "$ESTADO"; date +%F > "$ALTA"
  cifrar
  echo "  listo. Ahora: $0 montar"
}

unidad_montaje() { # nombre remoto carpeta extra
  local nombre="$1" remoto="$2" carpeta="$3" extra="$4" aviso=""
  mkdir -p "$UNIDADES" "$carpeta"
  # El arranque pregunta antes si la sesión sigue viva (icloud-sesion.sh); el aviso, si venció.
  install -D -m 755 "$(dirname "$YO")/icloud-sesion.sh" "$LIBEXEC/icloud-sesion"
  install -D -m 755 "$(dirname "$YO")/icloud-aviso.sh" "$LIBEXEC/icloud-aviso"
  # El aviso de la sesión vencida es el de iCloud Drive (Fotos usa el mismo Apple ID).
  if [ "$nombre" = "$SERVICIO" ]; then aviso="OnFailure=$SERVICIO-sesion.service"; fi
  # --rc en un socket Unix ($XDG_RUNTIME_DIR, 0700): Fynder lee de ahí el
  # progreso de subidas y bajadas (vfs/queue, core/stats). Sin clave porque
  # solo el usuario llega al socket.
  cat > "$UNIDADES/$nombre.service" <<EOF
[Unit]
Description=$remoto montado en $carpeta (rclone, mint-macos)
After=network-online.target
$aviso

[Service]
Type=notify
${RCLONE_CONFIG:+Environment=RCLONE_CONFIG=$RCLONE_CONFIG}
# rclone.conf va cifrado: la clave la da el envoltorio desde el llavero; si el
# llavero sigue cerrado, el ayudante avisa y el montaje reintenta, nunca pregunta.
Environment=RCLONE_ASK_PASSWORD=false
# Si el primer arranque falla (sin red al encender, como tras un corte de luz),
# rclone deja el socket del --rc y cada reintento choca con él: se borra antes.
ExecStartPre=-/bin/rm -f %t/$nombre.sock
# --dir-cache-time 1h (José, 19-10-2026): con 1m cada carpeta no abierta en el último minuto volvía a la API de
# iCloud, que tarda segundos. Lo cambiado desde aquí se ve al momento (pasa por el montaje); lo de otro equipo,
# a la hora o con vfs/refresh por el socket.
# icloud-sesion monta con exec (rclone se queda con el pid: Type=notify). Si Apple ya no acepta la
# sesión (401, 421, 424 o INCORRECT_PCS_KEY) sale con 77 sin montar: no se reintenta y la unidad
# queda en failed, lo que levanta el aviso (OnFailure=). Antes reintentaba cada 30 s para siempre.
ExecStart=%h/.local/libexec/mint-macos/icloud-sesion $remoto $BIN mount "$remoto:" "$carpeta" --vfs-cache-mode full --vfs-cache-max-size $CACHE_MAX --cache-dir "%h/.cache/rclone/$nombre" --dir-cache-time 1h --rc --rc-addr "unix://%t/$nombre.sock" --rc-no-auth $extra
# -z: con el escritorio de Fynder dentro de iCloud Drive el montaje siempre está ocupado; sin
# soltarlo «lazy», rclone muere y deja el punto de montaje muerto (18-10-2026).
ExecStop=/bin/fusermount -uz "$carpeta"
# Si rclone muere solo (o no llegó a montar), ExecStop no corre y el punto de montaje queda muerto
# («Transport endpoint is not connected»): el siguiente arranque chocaría con él.
ExecStopPost=-/bin/fusermount -uz "$carpeta"
# La pregunta de icloud-sesion tiene tope de 25 s, pero rclone, antes de avisar que montó (Type=notify), recorre su caché
# del disco (vfs y vfsMeta: miles de archivos pequeños): en la Mac mini de José, tras una caída larga, tardó ~3 min
# (16-11-2026; con 45 s la unidad se mataba a mitad de ese recorrido y reintentaba para siempre). 10 min: lo que pase
# de ahí sí es rclone colgado.
TimeoutStartSec=600
Restart=on-failure
RestartPreventExitStatus=77
RestartSec=30

[Install]
WantedBy=default.target
EOF
}

marcador() { # no toca el montaje: se puede correr con la sesión vencida
  mkdir -p "$UNIDADES" "$ESTADO"
  install -D -m 755 "$(dirname "$YO")/icloud-marcador.py" "$LIBEXEC/icloud-marcador"
  cat > "$UNIDADES/$SERVICIO-marcador.service" <<EOF
[Unit]
Description=Los marcadores de iCloud Drive, según conteste (mint-macos)
# La marca puede cambiar varias veces seguidas (vence, se renueva): sin tope de arranques.
StartLimitIntervalSec=0
[Service]
Type=oneshot
ExecStart=%h/.local/libexec/mint-macos/icloud-marcador $REMOTO "$CARPETA"
TimeoutStartSec=60
# Corre cada 2 min: al diario solo va cuando quita o repone.
LogLevelMax=notice
EOF
  cat > "$UNIDADES/$SERVICIO-marcador.path" <<EOF
[Unit]
Description=La sesión de iCloud venció o volvió (mint-macos)
[Path]
PathChanged=%h/.local/state/mint-macos/$REMOTO-vencida
[Install]
WantedBy=default.target
EOF
  cat > "$UNIDADES/$SERVICIO-marcador.timer" <<EOF
[Unit]
Description=Revisa si iCloud Drive contesta (mint-macos)
[Timer]
OnActiveSec=10s
OnUnitInactiveSec=2min
AccuracySec=15s
[Install]
WantedBy=timers.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now "$SERVICIO-marcador.path" "$SERVICIO-marcador.timer"
  echo "  los marcadores de $CARPETA salen solo si contesta"
}

montar() {
  instalar
  "$BIN" listremotes 2>/dev/null | grep -qx "$REMOTO:" || { echo "✗ no hay remoto «$REMOTO»: corre antes $0 alta"; exit 1; }
  paso "Servicio $SERVICIO: «$REMOTO:» en $CARPETA"
  unidad_montaje "$SERVICIO" "$REMOTO" "$CARPETA" ""
  # Los avisos (icloud-aviso.sh): el de la sesión vencida, una vez, cuando el montaje falla por
  # ella; el de vencimiento, cada día desde el día 26 de los 30. Los dos abren la hoja de renovar
  # de System Preferences. Esperan la respuesta (notify-send -w): oneshot, sin tope de arranque.
  rm -f "$LIBEXEC/icloud-vence"           # el aviso de antes, que mandaba a la terminal
  cat > "$UNIDADES/$SERVICIO-sesion.service" <<EOF
[Unit]
Description=Aviso de la sesión de iCloud vencida (mint-macos)
[Service]
Type=oneshot
ExecStart=%h/.local/libexec/mint-macos/icloud-aviso vencida $REMOTO
EOF
  cat > "$UNIDADES/$SERVICIO-vence.service" <<EOF
[Unit]
Description=Aviso de vencimiento de la sesión de iCloud (mint-macos)
[Service]
Type=oneshot
ExecStart=%h/.local/libexec/mint-macos/icloud-aviso vence $REMOTO
EOF
  cat > "$UNIDADES/$SERVICIO-vence.timer" <<EOF
[Unit]
Description=Revisa cada día si vence la sesión de iCloud (mint-macos)
[Timer]
OnCalendar=daily
Persistent=true
[Install]
WantedBy=timers.target
EOF
  # El escritorio de Fynder espera a que iCloud monte (ruedita de espera y
  # aviso mientras tanto): si arranca antes, ve ~/Desktop vacío y no se
  # refresca solo. Solo se toca si el autostart apunta al binario a secas.
  install -D -m 755 "$(dirname "$YO")/esperar-icloud.sh" "$HOME/.local/libexec/mint-macos/esperar-icloud"
  local auto="$HOME/.local/share/applications/nemo-autostart.desktop"
  if [ -f "$auto" ] && grep -q '^Exec=[^ ]*fynder-desktop$' "$auto"; then
    sed -i "s|^Exec=\(.*fynder-desktop\)$|Exec=$HOME/.local/libexec/mint-macos/esperar-icloud \1|" "$auto"
  fi
  # Si Desktop o Documents viven dentro de iCloud Drive y el montaje no ha
  # subido al iniciar sesión, xdg-user-dirs-update los da por perdidos y los
  # cambia a «$HOME/»: el escritorio enseña el $HOME. Se le apaga la
  # reescritura; user-dirs.dirs se queda como está.
  local conf="$HOME/.config/user-dirs.conf"
  if ! grep -qx 'enabled=False' "$conf" 2>/dev/null; then
    [ -f "$conf" ] && cp "$conf" "$ESTADO/user-dirs.conf.antes"
    printf 'enabled=False\n' > "$conf"
    touch "$ESTADO/user-dirs.conf.nuestro"
  fi
  systemctl --user daemon-reload
  systemctl --user enable --now "$SERVICIO.service" "$SERVICIO-vence.timer"
  # enable --now no reinicia una unidad que ya corre: sin esto, una unidad
  # regenerada (opciones nuevas) seguiría con el rclone viejo.
  systemctl --user restart "$SERVICIO.service"
  [ -f "$ALTA" ] || { mkdir -p "$ESTADO"; date +%F > "$ALTA"; }
  marcador
  paso "En el lateral de Fynder (iCloud → iCloud Drive)"
  if [ -n "${ICLOUD_SIN_FYNDER:-}" ]; then
    echo "  se salta (ICLOUD_SIN_FYNDER)"
  elif gsettings list-keys io.github.josemalena.fynder.preferences 2>/dev/null | grep -qx sidebar-icloud-path; then
    gsettings get io.github.josemalena.fynder.preferences sidebar-icloud-path > "$ESTADO/$SERVICIO-fynder-antes.txt"
    gsettings set io.github.josemalena.fynder.preferences sidebar-icloud-path "$CARPETA"
    echo "  sidebar-icloud-path = $CARPETA"
  else
    echo "  Fynder no está (o no trae la clave): se salta"
  fi
  estado
}

fotos() {
  "$BIN" listremotes 2>/dev/null | grep -qx "$FOTOS_REMOTO:" || {
    paso "Remoto «$FOTOS_REMOTO» (Fotos, solo lectura)"
    echo "  Es el mismo Apple ID con service = photos. En «rclone config»: n, name> $FOTOS_REMOTO,"
    echo "  Storage> iclouddrive, y en la configuración avanzada (y) service> photos."
    echo "  La primera lista de una fototeca grande puede tardar minutos."
    read -r -p "  ¿Abro rclone config? [s/N] " r; [[ "$r" =~ ^[sS] ]] || return 0
    "$BIN" config
  }
  "$BIN" listremotes | grep -qx "$FOTOS_REMOTO:" || { echo "  ✗ no quedó «$FOTOS_REMOTO»"; exit 1; }
  unidad_montaje "$SERVICIO-fotos" "$FOTOS_REMOTO" "$FOTOS_CARPETA" "--read-only"
  systemctl --user daemon-reload
  systemctl --user enable --now "$SERVICIO-fotos.service"
  echo "  Fotos en $FOTOS_CARPETA (solo lectura)"
}

estado() {
  paso "Estado"
  echo "  rclone: $("$BIN" version 2>/dev/null | sed -n 1p || echo 'no está')"
  echo "  remotos: $("$BIN" listremotes 2>/dev/null | tr '\n' ' ')"
  for u in "$SERVICIO.service" "$SERVICIO-fotos.service" "$SERVICIO-vence.timer"; do
    [ -f "$UNIDADES/$u" ] && echo "  $u: $(systemctl --user is-active "$u" 2>/dev/null || true)"
  done
  if [ -f "$ALTA" ]; then
    d=$(( ( $(date +%s) - $(date -d "$(cat "$ALTA")" +%s) ) / 86400 ))
    echo "  sesión: alta o renovación el $(cat "$ALTA"); vence en $(( 30 - d )) días"
  fi
  if [ -f "$VENCIDA" ]; then
    echo "  ✗ sesión vencida desde $(cut -d' ' -f1,2 "$VENCIDA"): System Preferences ▸ Apple ID, o $0 renovar"
  fi
  mountpoint -q "$CARPETA" && echo "  montado: $CARPETA" || echo "  sin montar: $CARPETA"
}

renovar() {
  paso "Renovar la sesión de «$REMOTO» (pide un código nuevo en el iPhone)"
  "$BIN" config reconnect "$REMOTO:"
  mkdir -p "$ESTADO"; date +%F > "$ALTA"
  rm -f "$VENCIDA" "$VENCIDA-avisada"
  systemctl --user restart "$SERVICIO.service" 2>/dev/null || true
  echo "  renovada el $(date +%F)"
}

conf_rclone() { "$BIN" config file | tail -1; }
es_cifrada() { grep -q '^RCLONE_ENCRYPT_V0' "$1" 2>/dev/null; }

# Los montajes guardan en rclone.conf la sesión que renuevan: si corren mientras se
# cifra, escribirían la vieja en claro encima. Se paran antes y se levantan después.
parar_montajes() {
  for u in "$SERVICIO" "$SERVICIO-fotos"; do systemctl --user stop "$u.service" 2>/dev/null || true; done
  # Una unidad de antes (fusermount sin -z) deja el punto de montaje muerto si estaba ocupado.
  for c in "$CARPETA" "$FOTOS_CARPETA"; do grep -qF " $(printf '%s' "$c" | sed 's/ /\\040/g') " /proc/self/mountinfo && fusermount -uz "$c" 2>/dev/null; done
  true
}
levantar_montajes() { for u in "$SERVICIO" "$SERVICIO-fotos"; do [ -f "$UNIDADES/$u.service" ] && systemctl --user restart "$u.service"; done; true; }

cifrar() {
  instalar
  paso "rclone.conf cifrado, con la clave en el llavero"
  local conf antes resp; conf="$(conf_rclone)"
  if es_cifrada "$conf"; then echo "  ya está cifrado ($conf)"; return; fi
  [ -x "$AYUDANTE" ] || { echo "  ✗ falta $AYUDANTE (appleid/instalar.sh)"; exit 1; }
  # Los mismos remotos con los mismos valores, antes y después.
  antes="$("$BIN" config dump | sha256sum)"
  # El respaldo en claro (0600) solo vive hasta comprobar el cifrado: dejarlo sería dejar la
  # contraseña en el disco. La vuelta atrás es «$0 descifrar».
  resp="$conf.antes-de-cifrar"; install -m 600 "$conf" "$resp"
  parar_montajes
  if "$AYUDANTE" --cifrar-config && es_cifrada "$conf" && [ "$("$BIN" config dump | sha256sum)" = "$antes" ] \
     && ! env -u RCLONE_PASSWORD_COMMAND "$REAL" listremotes --ask-password=false >/dev/null 2>&1; then
    shred -u "$resp" 2>/dev/null || rm -f "$resp"
    chmod 600 "$conf"
    echo "  cifrado: sin la clave del llavero no se lee ($conf)"
  else
    install -m 600 "$resp" "$conf"; shred -u "$resp" 2>/dev/null || rm -f "$resp"
    levantar_montajes
    echo "  ✗ no se pudo cifrar: rclone.conf quedó como estaba"; exit 1
  fi
  levantar_montajes
}

descifrar() {
  instalar
  paso "rclone.conf en claro otra vez"
  local conf; conf="$(conf_rclone)"
  es_cifrada "$conf" || { echo "  no está cifrado"; return; }
  parar_montajes
  "$BIN" config encryption remove
  levantar_montajes
  echo "  en claro ($conf). La clave sigue en el llavero; «$0 cifrar» la vuelve a usar."
}

deshacer() {
  paso "Quitando el montaje de iCloud"
  for u in "$SERVICIO-fotos.service" "$SERVICIO.service" "$SERVICIO-vence.timer" "$SERVICIO-marcador.path" "$SERVICIO-marcador.timer"; do
    systemctl --user disable --now "$u" 2>/dev/null || true
    rm -f "$UNIDADES/$u"
  done
  rm -f "$UNIDADES/$SERVICIO-vence.service" "$UNIDADES/$SERVICIO-sesion.service"
  rm -f "${UNIDADES:?}/${SERVICIO:?}-marcador.service" "${LIBEXEC:?}/icloud-marcador"
  rm -f "$LIBEXEC/icloud-sesion" "$LIBEXEC/icloud-aviso" "$LIBEXEC/icloud-vence" "$VENCIDA" "$VENCIDA-avisada"
  systemctl --user daemon-reload
  if [ -f "$ESTADO/user-dirs.conf.nuestro" ]; then
    if [ -f "$ESTADO/user-dirs.conf.antes" ]; then mv "$ESTADO/user-dirs.conf.antes" "$HOME/.config/user-dirs.conf"
    else rm -f "$HOME/.config/user-dirs.conf"; fi
    rm -f "$ESTADO/user-dirs.conf.nuestro"
  fi
  if [ -f "$ESTADO/$SERVICIO-fynder-antes.txt" ]; then
    gsettings set io.github.josemalena.fynder.preferences sidebar-icloud-path "$(tr -d "'" < "$ESTADO/$SERVICIO-fynder-antes.txt")" 2>/dev/null || true
  fi
  echo "  listo. Quedan: el remoto en rclone.conf («rclone config delete $REMOTO» lo borra),"
  echo "  la caché en ~/.cache/rclone/$SERVICIO y la carpeta vacía $CARPETA."
}

case "${1:-}" in
  instalar) instalar ;; alta) alta ;; montar) montar ;; marcador) marcador ;; fotos) fotos ;;
  envoltorio) envoltorio "${2:?falta la ruta}" ;;   # lo usa icloud/instalar.sh para la imagen
  estado) estado ;; renovar) renovar ;; deshacer) deshacer ;;
  cifrar) cifrar ;; descifrar) descifrar ;;
  *) sed -n '2,35p' "$0"; exit 2 ;;
esac
