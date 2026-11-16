#!/usr/bin/env bash
# gestos/instalar.sh — los gestos del trackpad de la Mac en la sesión Xfce de sapOS (gestos.sh, con touchegg).
#
#   usuario: ~/.local/lib/mint-macos/gestos.sh y ~/.config/autostart/{mint-macos-gestos,touchegg}.desktop
#   sistema: /usr/local/lib/mint-macos/gestos.sh y /etc/xdg/sapos-xfce/autostart/{mint-macos-gestos,touchegg}.desktop
#            (para mint-macos-escritorio; /etc/xdg/sapos-xfce va primero en XDG_CONFIG_DIRS de la sesión de sapOS)
#
# El touchegg.desktop de aquí tapa el del paquete touchegg (/etc/xdg/autostart) con Hidden=true: el cliente lo arranca
# gestos.sh, y con dos clientes uno muere al arrancar. En modo usuario el Hidden vale en todas las sesiones, pero el
# nuestro solo arranca en Xfce: Cinnamon hace sus gestos solo con el demonio.
# --quitar deshace lo de usuario (en la imagen lo quita dpkg). Los ajustes de cada quien (~/.config/mint-macos/gestos.conf)
# y su touchegg.conf se quedan; el touchegg.conf de antes, si había, está en touchegg.conf.antes-sapos.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"

if es_sistema; then AUTO="$D_XDG/sapos-xfce/autostart"; else AUTO="$D_AUTOARRANQUE"; fi

if [ "${1:-}" = --quitar ]; then
  es_sistema && { echo "En la imagen lo quita dpkg (mint-macos-escritorio)."; exit 0; }
  pkill -u "$(id -u)" -x touchegg 2>/dev/null || true
  rm -f "$D_LIB/gestos.sh" "$AUTO/mint-macos-gestos.desktop" "$AUTO/touchegg.desktop"
  echo "Gestos de sapOS quitados (el touchegg de Mint vuelve en la próxima sesión)"
  exit 0
fi

install -d "$D_LIB" "$AUTO"
install -m 0755 "$AQUI/gestos.sh" "$D_LIB/gestos.sh"
cat > "$AUTO/mint-macos-gestos.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Trackpad gestures
Comment=Los gestos del trackpad de la Mac (gestos/gestos.sh, con touchegg)
Exec=$R_LIB/gestos.sh
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
cat > "$AUTO/touchegg.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Touchégg
Comment=sapOS: el cliente de touchegg lo arranca gestos.sh (mint-macos-gestos.desktop)
Exec=touchegg
Hidden=true
EOF
echo "Gestos del trackpad: $R_LIB/gestos.sh, autoarranque en ${AUTO#"$RAIZ"}"
if ! es_sistema; then
  "$D_LIB/gestos.sh" --escribir
  echo "  En la próxima sesión arranca solo; para ya: setsid $D_LIB/gestos.sh &"
fi
