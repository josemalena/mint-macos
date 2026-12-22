# caso: los marcadores que viven en iCloud Drive salen del selector de archivos cuando iCloud no contesta (la marca de sesión vencida, sin
# montar, error o demora) y vuelven a su mismo lugar cuando contesta. Los demás no se tocan, el que el usuario quitó no vuelve, no se
# repiten, y con la marca puesta ni se mira la carpeta. icloud.sh marcador pone las unidades sin tocar el montaje.
# límite: 90
prueba() {
  requiere python3 timeout systemd-analyze
  local bm="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/bookmarks" estado="$HOME/.local/state/mint-macos" falso="$HOME/falso" reg="$HOME/llamadas.txt"
  local unidades="$HOME/.config/systemd/user" carpeta="$HOME/iCloud Drive" base
  mkdir -p "$(dirname "$bm")" "$estado" "$falso" "$carpeta"
  : > "$reg"
  rm -f "$estado/icloud-vencida" "$estado/icloud-marcadores"      # el HOME de prueba es el mismo para todos los casos
  # ls de mentira: contesta según $HOME/ls-modo. Como punto de montaje se le pasa /dev/shm, que lo es de verdad.
  cat > "$falso/ls" <<EOF
#!/bin/sh
echo "ls \$*" >> "$reg"
case "\$(cat "$HOME/ls-modo")" in bien) exit 0 ;; error) exit 2 ;; lento) exec sleep 60 ;; esac
EOF
  printf '#!/bin/sh\necho "systemctl $*" >> "%s"\n' "$reg" > "$falso/systemctl"
  chmod +x "$falso"/*
  export PATH="$falso:$PATH" ICLOUD_MARCADOR_ESPERA=0
  marcador() { python3 "$MINT_MACOS_REPO/icloud/icloud-marcador.py" icloud /dev/shm >&2 || falla "icloud-marcador falló ($1)"; }
  igual() { [ "$(cat "$bm")" = "$2" ] || falla "$1: quedó $(cat "$bm")"; paso "$1"; }

  # El de iCloud en el medio, uno que solo se parece (/dev/shmotro) y uno remoto.
  base=$'file:///home/x/Videos Videos\nfile:///dev/shm/Mis%20Documentos Documents\nfile:///dev/shmotro/a Otro\nsftp://dev/shm Remoto'
  local sin=$'file:///home/x/Videos Videos\nfile:///dev/shmotro/a Otro\nsftp://dev/shm Remoto'
  printf '%s\n' "$base" > "$bm"
  echo bien > "$HOME/ls-modo"
  marcador bien; igual "contesta: todo sigue igual" "$base"

  echo "2026-12-21 21:17:00 421" > "$estado/icloud-vencida"; : > "$reg"
  marcador vencida; igual "sesión vencida: sale solo el de iCloud" "$sin"
  [ ! -s "$reg" ] || falla "con la marca puesta miró la carpeta: $(cat "$reg")"
  marcador vencida-otra-vez; igual "dos veces seguidas: lo guardado no se pierde" "$sin"
  rm "$estado/icloud-vencida"
  echo error > "$HOME/ls-modo"
  marcador aun-no; igual "sin la marca pero todavía sin contestar: no vuelve" "$sin"
  echo bien > "$HOME/ls-modo"
  marcador volvio; igual "contesta: vuelve a su lugar" "$base"
  [ ! -e "$estado/icloud-marcadores" ] || falla "quedó la copia guardada"

  echo lento > "$HOME/ls-modo"
  marcador lento; igual "no contesta a tiempo: sale" "$sin"
  # El usuario lo puso de nuevo por su cuenta: no se repite.
  printf '%s\n' "$base" > "$bm"
  echo bien > "$HOME/ls-modo"
  marcador repuesto-a-mano; igual "puesto a mano: no se repite" "$base"
  # Lo quita con iCloud funcionando: no vuelve.
  printf '%s\n' "$sin" > "$bm"
  marcador quitado; igual "el que quitó el usuario no vuelve" "$sin"
  # Sin montar (una carpeta común, con espacio en el nombre).
  printf 'file://%s/iCloud%%20Drive/Documents Documents\nfile:///a A\n' "$HOME" > "$bm"
  python3 "$MINT_MACOS_REPO/icloud/icloud-marcador.py" icloud "$carpeta" >&2 || falla "falló sin montar"
  igual "sin montar: sale" "file:///a A"

  : > "$reg"
  bash "$MINT_MACOS_REPO/icloud/icloud.sh" marcador >&2 || falla "icloud.sh marcador falló"
  XDG_CONFIG_HOME="$HOME/.config" systemd-analyze --user verify "$unidades"/rclone-icloud-marcador.{service,path,timer} >&2 \
    || falla "systemd-analyze verify no las acepta"
  ! grep -q 'rclone-icloud\.service' "$reg" || falla "tocó el montaje: $(cat "$reg")"
  grep -q '^systemctl --user enable --now rclone-icloud-marcador.path rclone-icloud-marcador.timer$' "$reg" || falla "no activó las unidades"
}
