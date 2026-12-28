# caso: el montaje de iCloud con la sesión vencida, con un rclone de mentira que contesta 424 INCORRECT_PCS_KEY. icloud.sh montar
# (systemctl de mentira) pone al día una instalación de antes: la unidad lleva TimeoutStartSec=600, RestartPreventExitStatus=77,
# ExecStopPost y OnFailure, y systemd-analyze la da por buena. Su ExecStart sale con 77 en menos de 45 s sin montar; el aviso sale una
# vez y su «Continue» abre mac-settings appleid --renovar; el de los 30 días ofrece «Renew…». Que systemd no reintente y levante el
# aviso solo se ve con el systemd de la sesión, que una prueba no toca.
# límite: 120
prueba() {
  requiere systemd-analyze timeout
  local falso="$HOME/falso" reg="$HOME/llamadas.txt" version
  local unidades="$HOME/.config/systemd/user" estado="$HOME/.local/state/mint-macos" libexec="$HOME/.local/libexec/mint-macos"
  version="$(bash -c 'source "$1/versiones.sh" >/dev/null 2>&1; echo "$RCLONE_VERSION"' _ "$MINT_MACOS_REPO")"
  mkdir -p "$falso" "$unidades" "$estado" "$libexec" "$HOME/.local/lib/mint-macos/rclone"
  : > "$reg"
  # El rclone de mentira (en el sitio del de verdad, con la versión fijada: instalar no baja nada): lsf contesta el 424 de José.
  cat > "$HOME/.local/lib/mint-macos/rclone/rclone" <<EOF
#!/bin/bash
echo "rclone \$*" >> "$reg"
case "\$1" in
  version) echo "rclone $version" ;;
  listremotes) echo "icloud:" ;;
  lsf) [ ! -e "$HOME/sesion-viva" ] || exit 0
    echo '2026/11/10 08:00:00 ERROR : : error listing: HTTP error 424 returned body: {"errorCode":"INCORRECT_PCS_KEY"}' >&2; exit 1 ;;
  mount) echo "montado"; exit 0 ;;
esac
EOF
  # systemctl, notify-send, systemd-run y gsettings de mentira: anotan y nada más. notify-send contesta como el botón pulsado.
  for p in systemctl systemd-run gsettings; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$p" "$reg" > "$falso/$p"
  done
  printf '#!/bin/sh\necho "notify-send $*" >> "%s"\ncase "$*" in *continue=*) echo continue ;; *renew=*) echo renew ;; esac\n' "$reg" > "$falso/notify-send"
  chmod +x "$falso"/* "$HOME/.local/lib/mint-macos/rclone/rclone"
  export PATH="$falso:$PATH"

  # Una instalación de antes: la unidad que reintentaba cada 30 s y el aviso que mandaba a la terminal.
  printf '[Service]\nExecStart=%%h/.local/bin/rclone mount icloud: x\nRestart=on-failure\nRestartSec=30\n' > "$unidades/rclone-icloud.service"
  printf '#!/bin/bash\nnotify-send "iCloud Drive vence" "En una terminal: icloud.sh renovar"\n' > "$libexec/icloud-vence"
  date +%F > "$estado/icloud-alta"
  ICLOUD_SIN_FYNDER=1 bash "$MINT_MACOS_REPO/icloud/icloud.sh" montar >&2 || falla "icloud.sh montar falló"
  comprobar "se fue el aviso de antes (icloud-vence)" test ! -e "$libexec/icloud-vence"
  local u="$unidades/rclone-icloud.service"
  comprobar "TimeoutStartSec=600" grep -qx 'TimeoutStartSec=600' "$u"
  comprobar "RestartPreventExitStatus=77" grep -qx 'RestartPreventExitStatus=77' "$u"
  comprobar "Restart=on-failure (sin red sigue reintentando)" grep -qx 'Restart=on-failure' "$u"
  comprobar "ExecStopPost suelta el montaje" grep -q '^ExecStopPost=-/bin/fusermount -uz ' "$u"
  comprobar "OnFailure levanta el aviso" grep -qx 'OnFailure=rclone-icloud-sesion.service' "$u"
  comprobar "ExecStart pasa por icloud-sesion" grep -q '^ExecStart=%h/.local/libexec/mint-macos/icloud-sesion icloud ' "$u"
  comprobar "el aviso de la sesión" grep -qx 'ExecStart=%h/.local/libexec/mint-macos/icloud-aviso vencida icloud' "$unidades/rclone-icloud-sesion.service"
  comprobar "el aviso de los 30 días" grep -qx 'ExecStart=%h/.local/libexec/mint-macos/icloud-aviso vence icloud' "$unidades/rclone-icloud-vence.service"
  grep -q "systemctl --user restart rclone-icloud.service" "$reg" || falla "montar no reinició la unidad puesta al día"
  # systemd lee las unidades como las escribió icloud.sh (sin bus: verify no habla con ningún systemd).
  XDG_CONFIG_HOME="$HOME/.config" systemd-analyze --user verify "$u" "$unidades/rclone-icloud-sesion.service" \
    "$unidades/rclone-icloud-vence.service" "$unidades/rclone-icloud-vence.timer" >&2 || falla "systemd-analyze verify no las acepta"
  paso "systemd-analyze verify: bien"

  # El arranque, como lo corre systemd (%h y %t expandidos): sale con el código que la unidad no reintenta, sin montar, a tiempo.
  local linea r t0 seg salida
  linea="$(sed -n 's/^ExecStart=//p' "$u")"
  linea="${linea//%h/$HOME}"
  linea="${linea//%t/$XDG_RUNTIME_DIR}"
  t0="$(date +%s.%N)"
  set +e
  salida="$(eval "$linea" 2>>"$PRUEBAS_RES/$PRUEBAS_CASO-arranque.log")"
  r=$?
  set -e
  seg="$(awk -v a="$t0" -v b="$(date +%s.%N)" 'BEGIN { printf "%.1f", b - a }')"
  paso "ExecStart salió con $r en ${seg} s"
  [ "$r" -eq "$(sed -n 's/^RestartPreventExitStatus=//p' "$u")" ] || falla "salió con $r y la unidad solo deja de reintentar con 77"
  [ -z "$salida" ] || falla "montó con la sesión vencida: $salida"
  awk -v s="$seg" 'BEGIN { exit !(s < 45) }' || falla "tardó ${seg} s (la pregunta a Apple tiene tope de 25 s)"
  comprobar "la marca de sesión vencida" grep -q 'INCORRECT_PCS_KEY\|424' "$estado/icloud-vencida"

  # El aviso (lo que corre OnFailure): una sola vez por vencimiento, y «Continue» abre la hoja de renovar.
  local aviso; aviso="$(sed -n 's/^ExecStart=%h/'"${HOME//\//\\/}"'/p' "$unidades/rclone-icloud-sesion.service")"
  eval "$aviso"
  eval "$aviso"
  [ "$(grep -c '^notify-send .*Update Apple ID Settings' "$reg")" -eq 1 ] || falla "el aviso salió $(grep -c '^notify-send .*Update Apple ID Settings' "$reg") veces: $(cat "$reg")"
  grep -q '^notify-send .*-A continue=Continue -w Update Apple ID Settings Some account services will not be available until you sign in again\.$' "$reg" \
    || falla "el aviso no es el de Catalina: $(grep '^notify-send' "$reg")"
  [ "$(grep -c "^systemd-run --user --quiet --collect $HOME/.local/bin/mac-settings appleid --renovar$" "$reg")" -eq 1 ] \
    || falla "«Continue» no abrió mac-settings appleid --renovar: $(cat "$reg")"

  # El de los 30 días: con la marca no sale (ya venció); sin ella, desde el día 26, con «Renew…».
  date -d '-27 days' +%F > "$estado/icloud-alta"
  local vence; vence="$(sed -n 's/^ExecStart=%h/'"${HOME//\//\\/}"'/p' "$unidades/rclone-icloud-vence.service")"
  : > "$HOME/lsf-antes"; grep -c '^rclone lsf' "$reg" > "$HOME/lsf-antes"
  eval "$vence"
  [ "$(grep -c '^rclone lsf' "$reg")" = "$(cat "$HOME/lsf-antes")" ] || falla "con la sesión ya vencida le volvió a preguntar a Apple"
  ! grep -q '^notify-send .*renew=' "$reg" || falla "avisó que vence con la sesión ya vencida"
  # Renovada (Renovar quita las marcas) y Apple contesta bien.
  rm "$estado/icloud-vencida" "$estado/icloud-vencida-avisada"
  touch "$HOME/sesion-viva"
  eval "$vence"
  [ ! -e "$estado/icloud-vencida" ] && [ ! -e "$estado/icloud-vencida-avisada" ] || falla "con la sesión viva quedó la marca"
  grep -q '^notify-send .*-A renew=Renew… -w iCloud Drive Your iCloud sign-in ends in 3 days\.' "$reg" || falla "sin el aviso de los 30 días: $(grep '^notify-send' "$reg")"
  [ "$(grep -c "appleid --renovar$" "$reg")" -eq 2 ] || falla "«Renew…» no abrió la hoja de renovar"
  # Sin marca, el aviso de la sesión no sale: el montaje cayó por otra cosa.
  eval "$aviso"
  [ "$(grep -c '^notify-send .*Update Apple ID Settings' "$reg")" -eq 1 ] || falla "avisó sin la marca"

  # Vence con el montaje corriendo (nadie vuelve a montar): el repaso diario la marca y avisa.
  rm "$HOME/sesion-viva"
  eval "$vence"
  comprobar "el repaso diario marca la sesión vencida" test -f "$estado/icloud-vencida"
  [ "$(grep -c '^notify-send .*Update Apple ID Settings' "$reg")" -eq 2 ] || falla "el repaso diario no avisó: $(grep '^notify-send' "$reg")"

  # deshacer se lleva lo nuevo.
  ICLOUD_SIN_FYNDER=1 bash "$MINT_MACOS_REPO/icloud/icloud.sh" deshacer >&2
  for f in "$unidades/rclone-icloud-sesion.service" "$libexec/icloud-sesion" "$libexec/icloud-aviso" "$libexec/icloud-marcador" \
    "$unidades"/rclone-icloud-marcador.{service,path,timer}; do
    [ ! -e "$f" ] || falla "deshacer dejó $f"
  done
}
