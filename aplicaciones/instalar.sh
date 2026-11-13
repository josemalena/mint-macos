#!/bin/bash
# /Applications como en la Mac: una carpeta con una entrada por app instalada y
# la subcarpeta Utilities. Se mantiene sola: cuando se instala o se quita una
# app, systemd lo ve y la vuelve a armar.
#
#   ./instalar.sh            instala el generador y el servicio que lo vigila
#   ./instalar.sh --python   el generador de Python aunque esté compilado el de
#                            Rust: la vuelta atrás
#   ./instalar.sh --quitar   deja todo como estaba: para el servicio, borra lo
#                            generado en /Applications y quita los archivos
#
# /Applications tiene que existir y ser del usuario; crearla pide sudo y se
# hace una sola vez (requisitos.sh lo hace al instalar el paquete):
#   sudo install -d -o "$USER" -g "$(id -gn)" /Applications
#
# Qué entra, qué va en Utilities y cómo ajustarlo: aplicaciones.py --help
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
LIB="$HOME/.local/lib/mint-macos"
UNIDADES="$HOME/.config/systemd/user"
DESTINO="${APLICACIONES_DESTINO:-/Applications}"
PYTHON=false
[ "${1:-}" = "--python" ] && PYTHON=true
source "$AQUI/../lib/destino.sh"

# En modo sistema (sapOS; armar-debs.sh): /Applications es de todos, como en la Mac. La crea systemd-tmpfiles (de root,
# 0755) y la arma un servicio de sistema con el generador de Rust de mint-macos-servicios, que vigila las carpetas de
# lanzadores del sistema (las de cada usuario no: /Applications es una sola). Su configuración (el App Store arriba) va
# en un HOME propio, porque el generador la busca en ~/.config/mint-macos. Las AppImages soltadas en /Applications
# quedan para después: hoy se integran por usuario y la carpeta no es del usuario.
if es_sistema; then
  CASA=/usr/local/share/mint-macos/aplicaciones
  install -d "$D_SYSTEMD_SISTEMA" "$RAIZ/usr/local/lib/tmpfiles.d" "$RAIZ$CASA/.config/mint-macos"
  # System Monitor de GNOME no sale: en la Mac hay un solo Activity Monitor, el nuestro (mac-actividad, de mint-macos-nativo).
  printf '# El App Store va arriba, como en /Applications de la Mac (aplicaciones/instalar.sh, modo sistema)\narriba mac-tienda.desktop\n# Un solo Activity Monitor: mac-actividad\nocultar org.gnome.SystemMonitor.desktop\n' \
    > "$RAIZ$CASA/.config/mint-macos/aplicaciones.conf"
  # Las herramientas de Mint no salen en /Applications (la VM del 12-11-2026): siguen instaladas, y System Preferences
  # abre las que hacen falta por comando (pkexec mintsources, mintlocale…).
  printf 'ocultar %s.desktop\n' mintupdate mintupdate-kde mintwelcome mintreport mintreport-tray mintsources mintbackup \
    mintdrivers mintlocale mintlocale-im \
    >> "$RAIZ$CASA/.config/mint-macos/aplicaciones.conf"
  printf '# /Applications de mint-macos (aplicaciones/instalar.sh, modo sistema)\nd /Applications 0755 root root -\n' \
    > "$RAIZ/usr/local/lib/tmpfiles.d/mint-macos-aplicaciones.conf"
  cat > "$D_SYSTEMD_SISTEMA/mint-macos-aplicaciones.service" <<EOF
[Unit]
Description=Arma /Applications con las apps instaladas (mint-macos)
StartLimitIntervalSec=0
# Después del login y cediendo el disco: al arrancar leía ~29 s de disco en paralelo con dbus y NetworkManager, que son
# la cadena del login en un disco mecánico (TIEMPO-ARRANQUE.md de Arranque, 12-11-2026). /Applications ya está del
# arranque anterior; esto solo la pone al día.
# WantedBy=graphical.target y After=multi-user.target además: con WantedBy=multi-user.target, el target se ponía solo After= este servicio, y con
# After=graphical.target eso era un ciclo que systemd rompía BORRANDO este trabajo (/Applications no se armaba al
# arrancar; Arranque, journal del 12-11-2026). Con el orden explícito, multi-user.target ya no lo espera.
After=graphical.target multi-user.target
[Service]
Type=oneshot
IOSchedulingClass=idle
Nice=10
Environment=HOME=$CASA
ExecStartPre=/bin/sleep 2
ExecStart=$R_LIB/mint-macos-aplicaciones --destino /Applications
ProtectSystem=strict
ReadWritePaths=/Applications
ProtectHome=yes
PrivateTmp=yes
NoNewPrivileges=yes
[Install]
WantedBy=graphical.target
EOF
  cat > "$D_SYSTEMD_SISTEMA/mint-macos-aplicaciones.path" <<'EOF'
[Unit]
Description=Vigila los lanzadores del sistema para /Applications (mint-macos)
[Path]
PathChanged=/usr/share/applications
PathChanged=/usr/local/share/applications
PathChanged=/var/lib/flatpak/exports/share/applications
PathChanged=/var/lib/snapd/desktop/applications
Unit=mint-macos-aplicaciones.service
[Install]
WantedBy=multi-user.target
EOF
  systemctl ${RAIZ:+--root="$RAIZ"} enable mint-macos-aplicaciones.service mint-macos-aplicaciones.path >/dev/null 2>&1
  echo "/Applications para todos: tmpfiles.d y mint-macos-aplicaciones.path (sistema)"
  exit 0
fi

if [ "${1:-}" = "--quitar" ]; then
  systemctl --user disable --now aplicaciones.path aplicaciones.service appimages.path appimages.service 2>/dev/null || true
  [ ! -x "$LIB/mint-macos-appimages" ] || "$LIB/mint-macos-appimages" --quitar
  if [ -x "$LIB/aplicaciones.py" ] && [ -d "$DESTINO" ]; then
    python3 "$LIB/aplicaciones.py" --destino "$DESTINO" --quitar
  fi
  rm -f "$UNIDADES/aplicaciones.path" "$UNIDADES/aplicaciones.service" "$LIB/aplicaciones.py" "$LIB/mint-macos-aplicaciones" \
    "$UNIDADES/appimages.path" "$UNIDADES/appimages.service" "$LIB/mint-macos-appimages"
  systemctl --user daemon-reload
  echo "Listo. La carpeta $DESTINO no se borra (es del sistema); si ya no la quieres: sudo rmdir $DESTINO"
  exit 0
fi

if [ ! -d "$DESTINO" ] || [ ! -w "$DESTINO" ]; then
  echo "Falta $DESTINO (o no es tuya). Créala una vez con:" >&2
  echo "  sudo install -d -o \"\$USER\" -g \"\$(id -gn)\" $DESTINO" >&2
  echo "y vuelve a correr este guion." >&2
  exit 1
fi

mkdir -p "$LIB" "$UNIDADES"
install -m 755 "$AQUI/aplicaciones.py" "$LIB/aplicaciones.py"
# El de Rust (rust/aplicaciones, mismo comportamiento, 17-10-2026) si está
# compilado: cd rust && cargo build --release. Se copia junto al Python, que se
# queda instalado para volver con --python.
RUST="$AQUI/../rust/target/release/mint-macos-aplicaciones"
if ! $PYTHON && [ -x "$RUST" ]; then
  install -m 755 "$RUST" "$LIB/mint-macos-aplicaciones"
  EJECUTAR="%h/.local/lib/mint-macos/mint-macos-aplicaciones"; echo "  generador: Rust"
else
  EJECUTAR="/usr/bin/python3 %h/.local/lib/mint-macos/aplicaciones.py"; echo "  generador: Python"
fi

cat > "$UNIDADES/aplicaciones.service" <<EOF
[Unit]
Description=Arma $DESTINO con las apps instaladas (mint-macos)
# Un instalador que escribe muchos lanzadores seguidos dispara el .path una vez
# por archivo; con el límite de systemd (5 en 10 s) la unidad quedaba «failed»
# y /Applications a medias (14-10-2026, trece lanzadores de golpe).
StartLimitIntervalSec=0

[Service]
Type=oneshot
# Deja que termine la ráfaga: lo que llegue mientras tanto entra en esta corrida.
ExecStartPre=/bin/sleep 2
ExecStart=$EJECUTAR --destino $DESTINO

[Install]
WantedBy=default.target
EOF

# Las carpetas de lanzadores que existen en esta máquina. Una que aparezca
# después (Flatpak instalado más tarde) entra con el próximo inicio de sesión.
{
  echo "[Unit]"
  echo "Description=Vigila los lanzadores para $DESTINO"
  echo
  echo "[Path]"
  for d in /usr/share/applications /usr/local/share/applications \
           "$HOME/.local/share/applications" \
           /var/lib/flatpak/exports/share/applications \
           "$HOME/.local/share/flatpak/exports/share/applications" \
           /var/lib/snapd/desktop/applications; do
    [ -d "$d" ] && echo "PathChanged=${d/#$HOME/%h}"
  done
  echo "Unit=aplicaciones.service"
  echo
  echo "[Install]"
  echo "WantedBy=default.target"
} > "$UNIDADES/aplicaciones.path"

# Las AppImages soltadas en /Applications (y en ~/Applications si existe):
# mint-macos-appimages, solo en Rust. Ver APPIMAGE.md.
APPIMAGES="$AQUI/../rust/target/release/mint-macos-appimages"
if [ -x "$APPIMAGES" ]; then
  install -m 755 "$APPIMAGES" "$LIB/mint-macos-appimages"
  PROPIA=""; [ -d "$HOME/Applications" ] && PROPIA=" --destino %h/Applications"
  cat > "$UNIDADES/appimages.service" <<EOF
[Unit]
Description=Integra las AppImages de $DESTINO, sin ejecutarlas (mint-macos)
StartLimitIntervalSec=0

[Service]
Type=oneshot
# Una AppImage grande tarda en copiarse: el .path salta al cerrarse el archivo,
# y esto deja pasar la ráfaga de la copia.
ExecStartPre=/bin/sleep 2
ExecStart=%h/.local/lib/mint-macos/mint-macos-appimages --destino $DESTINO$PROPIA

[Install]
WantedBy=default.target
EOF
  {
    echo "[Unit]"
    echo "Description=Vigila las AppImages de $DESTINO"
    echo
    echo "[Path]"
    for d in "$DESTINO" "$DESTINO"/*/ "$HOME/Applications" "$HOME"/Applications/*/; do
      d="${d%/}"
      [ -d "$d" ] && echo "PathChanged=${d/#$HOME/%h}"
    done
    echo "Unit=appimages.service"
    echo
    echo "[Install]"
    echo "WantedBy=default.target"
  } > "$UNIDADES/appimages.path"
  echo "  AppImages: se integran solas"
else
  echo "  AppImages: sin integrar (falta compilar rust/appimages)"
fi

systemctl --user daemon-reload
systemctl --user enable aplicaciones.service >/dev/null 2>&1
systemctl --user enable --now aplicaciones.path >/dev/null
systemctl --user start aplicaciones.service
if [ -f "$UNIDADES/appimages.path" ]; then
  systemctl --user enable appimages.service >/dev/null 2>&1
  systemctl --user enable --now appimages.path >/dev/null
  systemctl --user start appimages.service
fi
echo "$DESTINO armada ($(find "$DESTINO" -maxdepth 2 -name '*.desktop' | wc -l) apps). Se mantiene sola."
echo "Vuelta atrás al Python: $AQUI/instalar.sh --python.  Para deshacerlo: $AQUI/instalar.sh --quitar"
