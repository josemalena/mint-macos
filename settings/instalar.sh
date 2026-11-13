#!/bin/bash
# System Preferences (Settings.app) para Cinnamon, con el diseño de Catalina.
#
#   ./instalar.sh            instala la app, el comando mac-settings y el lanzador
#   ./instalar.sh --quitar   lo deja como estaba: borra lo que instaló
#
# No reemplaza nada: cinnamon-settings sigue igual y el menú Apple, el Dock y los
# atajos siguen abriendo lo que abrían. Para que «System Preferences…» del menú
# Apple abra esta ventana, hay que cambiar ese applet (es de otra sesión).
#
# Los íconos de Apple salen de la Mac con ./desde-mac.sh; sin ellos la app se ve
# igual pero con los íconos del tema.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
LIB="$HOME/.local/lib/mint-macos/settings"
BIN="$HOME/.local/bin/mac-settings"
LANZADOR="$HOME/.local/share/applications/mint-macos-settings.desktop"
ICONO="$HOME/.local/share/mint-macos/settings/iconos/sistema.png"
AUTOARRANQUE="$HOME/.config/autostart/mint-macos-settings.desktop"
APP_ID=io.github.josemalena.MintMacosSettings
RUTA_DBUS="/$(echo "$APP_ID" | tr . /)"
source "$AQUI/../lib/destino.sh"
# Cada ruta en dos (lib/destino.sh): *_D es dónde se copia y la otra es la que va escrita dentro de los archivos. En modo
# usuario son la misma. En modo sistema (sapOS; armar-debs.sh) todo va a /usr/local para todos, sin los íconos de la Mac.
LIB_D="$LIB"; BIN_D="$BIN"
if es_sistema; then
  LIB="$R_LIB/settings"; LIB_D="$D_LIB/settings"; BIN="$R_BIN/mac-settings"; BIN_D="$D_BIN/mac-settings"
  LANZADOR="$D_APPS/mint-macos-settings.desktop"; AUTOARRANQUE="$D_AUTOARRANQUE/mint-macos-settings.desktop"; ICONO=""
fi

if [ "${1:-}" = "--quitar" ]; then
  rm -f "$AUTOARRANQUE"
  pkill -f "$LIB/preferencias.py" 2>/dev/null || true      # el residente de esta sesión
  rm -rf "$LIB" "$BIN" "$LANZADOR"
  update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
  echo "Listo: System Preferences quitada. Los íconos de Apple en ~/.local/share/mint-macos/settings se quedan (son tuyos)."
  exit 0
fi

for f in /usr/share/cinnamon/cinnamon-settings/cinnamon-settings.py; do
  [ -f "$f" ] || { echo "✗ No encuentro $f: esta app corre sobre cinnamon-settings (Cinnamon 6.x)." >&2; exit 1; }
done
for m in gi; do
  python3 -c "import $m" 2>/dev/null || { echo "✗ Falta python3-gi." >&2; exit 1; }
done
python3 -c "import cairo" 2>/dev/null || { echo "✗ Falta python3-gi-cairo (pycairo)." >&2; exit 1; }

mkdir -p "$LIB_D/estilo" "$(dirname "$BIN_D")" "$(dirname "$LANZADOR")"
install -m 755 "$AQUI/preferencias.py" "$LIB_D/preferencias.py"
install -m 644 "$AQUI/paneles.py" "$LIB_D/paneles.py"
install -m 644 "$AQUI/apple_id.py" "$LIB_D/apple_id.py"
install -m 644 "$AQUI/propios.py" "$LIB_D/propios.py"
install -m 644 "$AQUI/teclado.py" "$LIB_D/teclado.py"
install -m 644 "$AQUI/raton.py" "$LIB_D/raton.py"
install -m 644 "$AQUI/general.py" "$LIB_D/general.py"
install -m 644 "$AQUI/sonido.py" "$LIB_D/sonido.py"
install -m 644 "$AQUI/pantallas.py" "$LIB_D/pantallas.py"
install -m 644 "$AQUI/avisos.py" "$LIB_D/avisos.py"
install -m 644 "$AQUI/fecha.py" "$LIB_D/fecha.py"
install -m 644 "$AQUI/energia.py" "$LIB_D/energia.py"
install -m 644 "$AQUI/bt.py" "$LIB_D/bt.py"
install -m 644 "$AQUI/ausentes.py" "$LIB_D/ausentes.py"
install -m 644 "$AQUI/screentime.py" "$LIB_D/screentime.py"
install -m 644 "$AQUI/iconos_catalina.py" "$LIB_D/iconos_catalina.py"
install -m 644 "$AQUI/apariencia.py" "$LIB_D/apariencia.py"
install -m 644 "$AQUI/fondos.py" "$LIB_D/fondos.py"
install -m 644 "$AQUI/respaldo.py" "$LIB_D/respaldo.py"
install -m 644 "$AQUI/idioma.py" "$LIB_D/idioma.py"
install -m 644 "$AQUI/seguridad.py" "$LIB_D/seguridad.py"
install -m 644 "$AQUI/red.py" "$LIB_D/red.py"
install -m 644 "$AQUI/red_avanzado.py" "$LIB_D/red_avanzado.py"
install -m 644 "$AQUI/usuarios.py" "$LIB_D/usuarios.py"
install -m 644 "$AQUI/escritorio.py" "$LIB_D/escritorio.py"
install -m 644 "$AQUI/impresoras.py" "$LIB_D/impresoras.py"
install -m 644 "$AQUI/compartir.py" "$LIB_D/compartir.py"
install -m 644 "$AQUI/actualizaciones.py" "$LIB_D/actualizaciones.py"
install -m 644 "$AQUI/estilo/catalina.css" "$LIB_D/estilo/catalina.css"
install -m 644 "$AQUI/estilo/catalina-claro.css" "$LIB_D/estilo/catalina-claro.css"

# System Preferences es residente: arranca escondida con la sesión y mac-settings solo le
# pide, por D-Bus y sin arrancar Python, que se muestre (con el panel pedido). Si el
# proceso no está (se cayó o aún no arrancó), el mismo comando lo levanta.
cat > "$BIN_D" <<EOF
#!/bin/sh
case "\${1:-}" in
  -*) ;;                                   # --lista y demás van al programa
  *) if [ "\$#" -le 1 ]; then
       gdbus call --session --dest $APP_ID --object-path $RUTA_DBUS \\
         --method org.gtk.Actions.Activate abrir "[<'\${1:-}'>]" '{}' >/dev/null 2>&1 && exit 0
     fi ;;
esac
# Con el System Preferences en Vala activado (nativo/activar-preferencias.sh) se usa ese binario; los paneles que
# todavía no son suyos los abre con este mismo programa de Python (otro id de aplicación).
# La de Vala: la del home (instalación de usuario) o la de /usr/local/bin (sapOS), con el marcador del usuario o el de sistema.
for b in "\$HOME/.local/bin/mac-preferencias" /usr/local/bin/mac-preferencias; do
  if [ -x "\$b" ] && { [ -f "\$HOME/.config/mint-macos/preferencias-vala.activo" ] || [ -f /usr/local/share/mint-macos/activo/preferencias-vala ]; }; then
    exec "\$b" "\$@"
  fi
done
exec python3 "$LIB/preferencias.py" "\$@"
EOF
chmod +x "$BIN_D"
mkdir -p "$(dirname "$AUTOARRANQUE")"
cat > "$AUTOARRANQUE" <<EOF
[Desktop Entry]
Type=Application
Name=System Preferences (residente)
Comment=Deja System Preferences armada y escondida para que se abra al instante
Exec=$BIN --residente
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

icono="sapos-system-preferences"
[ -n "$ICONO" ] && [ -f "$ICONO" ] && icono="$ICONO"
cat > "$LANZADOR" <<EOF
[Desktop Entry]
Type=Application
Name=System Preferences
Comment=Personalize your computer
Exec=$BIN %U
Icon=$icono
Terminal=false
Categories=Settings;
StartupWMClass=mac-settings
Keywords=settings;preferences;system;control;
EOF
# Clic secundario en el Dock: todos los paneles por orden alfabético, como el menú de System Preferences de la Mac; cada uno
# abre ese panel. X-Muelle-Actions es la lista de Muelle (el Plank de antes y los demás programas no la leen).
if lista="$(if es_sistema; then python3 -B "$LIB_D/preferencias.py" --lista; else "$BIN" --lista; fi 2>/dev/null)" && [ -n "$lista" ]; then
  mapfile -t paneles < <(printf '%s\n' "$lista" | awk '{ id=$1; $1=""; sub(/^ +/, ""); print tolower($0) "\t" $0 "\t" id }' | LC_ALL=C sort | cut -f2-)
  ids=""; grupos=""
  for l in "${paneles[@]}"; do
    nombre="${l%%$'\t'*}"; id="${l##*$'\t'}"
    clave="panel-$(printf '%s' "$id" | tr -c 'A-Za-z0-9\n' '-')"
    ids="$ids$clave;"
    grupos="$grupos
[Desktop Action $clave]
Name=$nombre
Exec=$BIN $id
"
  done
  { echo "X-Muelle-Actions=$ids"; printf '%s\n' "$grupos"; } >> "$LANZADOR"
fi
es_sistema && { echo "System Preferences para todos: $BIN"; exit 0; }
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo "System Preferences instalada: $BIN"
echo "  mac-settings            la cuadrícula"
echo "  mac-settings sound      un panel (por su nombre de Cinnamon o de Catalina)"
echo "  mac-settings --lista    los paneles que hay"
[ -f "$ICONO" ] || echo "  (sin los íconos de la Mac: corre ./desde-mac.sh para que se vea como Catalina)"
echo "Para quitarla: $AQUI/instalar.sh --quitar"
