#!/bin/bash
# Los informes de System Reports de Mint como notificaciones, sin el ícono de
# mintreport-tray en la barra (José, 18-10-2026). Sin sudo: todo es del usuario.
#
#   ./instalar.sh            instala mint-macos-avisos (avisos.service) y esconde
#                            mintreport-tray
#   ./instalar.sh --quitar   la vuelta atrás: quita el servicio y devuelve la bandeja
#
# Cómo decide qué avisar: la cabecera de rust/avisos/src/main.rs. Su prueba:
# rust/avisos/prueba.sh (bus aparte; no toca la sesión).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
LIB="$HOME/.local/lib/mint-macos"
UNIDADES="$HOME/.config/systemd/user"
AUTOSTART="$HOME/.config/autostart/mintreport.desktop"
source "$AQUI/../lib/destino.sh"
# En modo sistema (sapOS; armar-debs.sh): el servicio para todos (el binario viene en mint-macos-servicios) y la bandeja
# de mintreport escondida en Cinnamon por /etc/xdg/xdg-cinnamon/autostart, que tapa la de /etc/xdg/autostart sin tocarla.
if es_sistema; then
  install -d "$D_SYSTEMD_USUARIO" "$D_XDG/xdg-cinnamon/autostart"
  cat > "$D_SYSTEMD_USUARIO/avisos.service" <<EOF
[Unit]
Description=Los informes de System Reports como notificaciones (mint-macos)
# Global (--global): sin esto corría también en la sesión del greeter, como lightdm.
ConditionUser=!@system
[Service]
ExecStart=$R_LIB/mint-macos-avisos
Restart=on-failure
RestartSec=30
EOF
  # Lo arranca la sesión gráfica (Cinnamon o Xfce), no default.target: sin pantalla no tiene a quién avisar, y con
  # default.target arrancaba con cualquier user@, también entrando por ssh (MacBook5,1, 16-11-2026; Planner). Igual que el
  # registrador del menú global (menu-global/instalar.sh): ninguna de las dos sesiones llega a graphical-session.target.
  install -d "$D_AUTOARRANQUE"
  printf '[Desktop Entry]\nType=Application\nName=mint-macos: avisos\nExec=systemctl --user start avisos.service\nNoDisplay=true\nX-GNOME-Autostart-enabled=true\n' \
    > "$D_AUTOARRANQUE/mint-macos-avisos.desktop"
  # En sapOS no sale nada de Mint en la primera sesión (José, 11-11-2026): ni la bandeja de System Reports (los
  # informes van por mint-macos-avisos), ni el Welcome, ni la bandeja del Update Manager (las actualizaciones son del
  # App Store de sapOS). Se tapan en las dos sesiones sin tocar /etc/xdg/autostart.
  # En Xfce van en /etc/xdg/sapos-xfce (escritorio/instalar-xfce.sh): /etc/xdg/xdg-xfce es un enlace a la carpeta de
  # mint-artwork y lo de ahí caía dentro de ese paquete.
  esconder() { # sesión archivo nombre exec
    local d="$D_XDG/xdg-$1/autostart"
    [ "$1" = xfce ] && d="$D_XDG/sapos-xfce/autostart"
    install -d "$d"
    printf '[Desktop Entry]\n# mint-macos: avisos. En sapOS no arranca en la sesión.\nType=Application\nName=%s\nExec=%s\nHidden=true\nX-GNOME-Autostart-enabled=false\n' \
      "$3" "$4" > "$d/$2.desktop"
  }
  for s in cinnamon xfce; do
    esconder "$s" mintreport "System Reports" mintreport-tray
    esconder "$s" mintwelcome "Welcome Screen" mintwelcome-launcher
    esconder "$s" mintupdate "Update Manager" mintupdate-launcher
  done
  # Los informes de Mint que no se avisan en sapOS (la lista del botón Ignore de System Reports, la misma que respeta
  # mint-macos-avisos): los códecs van instalados desde la ISO, los drivers los pone sapOS según equipo.json, y
  # Timeshift no se configura con el aviso de Mint. Tampoco los de versión de Mint (070_new-release,
  # 071_new_major_release y 080_release-eol): el salto de versión lo decide sapOS y lo anuncia su Software Update
  # (José, 11-11-2026). El uuid es lo que va después del último «_» del nombre de la carpeta, como lo calcula
  # mintreport (app.py y tray.py: dir_name.split("_")[-1]): de 071_new_major_release sale «release».
  ajuste com.linuxmint.report ignored-reports "['drivers', 'install-media-codecs', 'timeshift-no-setup', 'new-release', 'release', 'release-eol']"
  # El Update Manager no avisa nada: las actualizaciones se anuncian solo en el Software Update de sapOS (José,
  # 11-11-2026). Se queda instalado (otros metapaquetes de Mint lo piden) y su bandeja ya no arranca (arriba), pero si
  # alguien lo abre a mano tampoco se pone a revisar solo, ni enseña el ícono, ni el aviso del kernel, ni el
  # «hay actualizaciones desde hace N días».
  ajuste com.linuxmint.updates refresh-schedule-enabled false
  ajuste com.linuxmint.updates hide-systray true
  ajuste com.linuxmint.updates hide-kernel-update-warning true
  ajuste com.linuxmint.updates tracker-disable-notifications true
  echo "avisos.service para todos; fuera de la sesión: System Reports, Welcome y Update Manager; sin avisar códecs, drivers ni Timeshift"
  exit 0
fi

if [ "${1:-}" = "--quitar" ]; then
  systemctl --user disable --now avisos.service 2>/dev/null || true
  rm -f "$UNIDADES/avisos.service" "$LIB/mint-macos-avisos"
  systemctl --user daemon-reload
  # Solo si la copia es nuestra: una de José se queda.
  if grep -q '^# mint-macos: avisos' "$AUTOSTART" 2>/dev/null; then
    rm -f "$AUTOSTART"
    pgrep -u "$USER" -x mintreport-tray >/dev/null || (setsid mintreport-tray >/dev/null 2>&1 < /dev/null &)
  fi
  echo "Quitado: mintreport-tray vuelve a la barra. El estado ($HOME/.local/state/mint-macos/avisos-mint) se queda."
  exit 0
fi

RUST="$AQUI/../rust/target/release/mint-macos-avisos"
[ -x "$RUST" ] || { echo "✗ falta compilar $RUST (cd rust && cargo build --release -p mint-macos-avisos)"; exit 1; }
mkdir -p "$LIB" "$UNIDADES" "$(dirname "$AUTOSTART")"
install -m 755 "$RUST" "$LIB/mint-macos-avisos"
cat > "$UNIDADES/avisos.service" <<EOF
[Unit]
Description=Los informes de System Reports como notificaciones (mint-macos)

[Service]
ExecStart=%h/.local/lib/mint-macos/mint-macos-avisos
Restart=on-failure
RestartSec=30

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now avisos.service >/dev/null 2>&1
echo "  avisos.service: $(systemctl --user is-active avisos.service)"

# El ícono de la bandeja: una copia en ~/.config/autostart tapa la de /etc/xdg sin
# tocarla.
if [ ! -e "$AUTOSTART" ]; then
  cat > "$AUTOSTART" <<'EOF'
[Desktop Entry]
# mint-macos: avisos. Los informes van por notificaciones (mint-macos-avisos);
# vuelta atrás: avisos/instalar.sh --quitar, o borrar este archivo.
Type=Application
Name=System Reports
Exec=mintreport-tray
Hidden=true
X-GNOME-Autostart-enabled=false
EOF
fi
pkill -u "$USER" -x mintreport-tray 2>/dev/null || true
echo "  mintreport-tray: fuera de la barra"
