#!/bin/bash
# El arranque del montaje de iCloud (ExecStart de rclone-icloud.service; lo instala icloud.sh montar
# como ~/.local/libexec/mint-macos/icloud-sesion). Antes de montar le pregunta a Apple si la sesión
# sigue viva, con una lista corta de la raíz:
#
#   - Contesta 401, 421, 424 o INCORRECT_PCS_KEY: la sesión venció. Deja la marca
#     ~/.local/state/mint-macos/REMOTO-vencida (System Preferences la lee por org.mintmacos.AppleID1:
#     icloud_sesion_vencida) y sale con 77. La unidad no reintenta ese código
#     (RestartPreventExitStatus=77) y queda en failed, lo que dispara el aviso (OnFailure=).
#   - Contesta bien: quita las marcas y monta.
#   - Otra cosa (sin red, el tope de 25 s): monta igual, y si rclone falla la unidad reintenta.
#
# Monta con exec: rclone se queda con el pid de la unidad y su READY=1 vale (Type=notify).
#
#   icloud-sesion REMOTO RCLONE mount …     lo que pone icloud.sh en la unidad
set -u
[ "$#" -ge 2 ] || { echo "uso: icloud-sesion REMOTO RCLONE mount …" >&2; exit 2; }
remoto="$1"
shift
estado="$HOME/.local/state/mint-macos"
marca="$estado/$remoto-vencida"

# Lo que dice rclone cuando Apple ya no acepta la sesión (10-11-2026, la de José: 424 y
# INCORRECT_PCS_KEY). Los números van sueltos para no confundirlos con una hora o un tamaño.
vencida='(^|[^0-9./:])(401|421|424)([^0-9./:]|$)|INCORRECT_PCS_KEY|Missing PCS'

salida="$(timeout 25 "$1" lsf --max-depth 1 --dirs-only --retries 1 --low-level-retries 1 "$remoto:" 2>&1 >/dev/null)"
r=$?
if [ "$r" -eq 0 ]; then
  rm -f "$marca" "$marca-avisada"
elif motivo="$(grep -Eo -- "$vencida" <<<"$salida" | head -1 | tr -d ' ')" && [ -n "$motivo" ]; then
  mkdir -p "$estado"
  printf '%s %s\n' "$(date '+%F %T')" "$motivo" > "$marca"
  echo "icloud-sesion: Apple ya no acepta la sesión de «$remoto:» ($motivo). Se renueva en System Preferences ▸ Apple ID." >&2
  exit 77
fi
exec "$@"
