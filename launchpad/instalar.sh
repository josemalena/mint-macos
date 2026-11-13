#!/bin/bash
# Launchpad de Catalina: el programa, el comando mac-launchpad y el lanzador del usuario.
#
#   ./instalar.sh            instala (el lanzador de rofi de este usuario se respalda)
#   ./instalar.sh --quitar   lo deja como estaba: devuelve el lanzador anterior
#
# El atajo es ⌥⌘L. keyd manda ⌘ como Ctrl y la tecla con ⌥ llega a Cinnamon como
# Ctrl+Alt+L (como ⌘⌥F en VS Code), así que el atajo de Cinnamon es <Control><Alt>l.
# kitty recibe ⌘ y ⌥ sin traducir (keyd/app.conf): ahí llega como Super+Alt+L, y por
# eso el atajo lleva también <Super><Alt>l (comprobado con xinput el 14-10-2026).
#
# Solo toca el home del usuario: no escribe en /usr/share ni borra rofi.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
LIB="$HOME/.local/lib/mint-macos/launchpad"
BIN="$HOME/.local/bin/mac-launchpad"
LANZADOR="$HOME/.local/share/applications/launchpad.desktop"
RESPALDO="$HOME/.local/share/mint-macos/respaldos/launchpad.desktop.antes"
MARCA="X-MintMacos-Launchpad=1"
AUTOARRANQUE="$HOME/.config/autostart/mint-macos-launchpad.desktop"
APP_ID=io.github.josemalena.MintMacosLaunchpad
RUTA_DBUS="/$(echo "$APP_ID" | tr . /)"
CLAVES=org.cinnamon.desktop.keybindings
RUTA=/org/cinnamon/desktop/keybindings/custom-keybindings
ATAJO="<Control><Alt>l"
ATAJO_KITTY="<Super><Alt>l"
source "$AQUI/../lib/destino.sh"
# En modo sistema (sapOS; armar-debs.sh): el Launchpad para todos, en /usr/local, con su residente al entrar y el atajo en
# la base de dconf de sistema (custom8: install.sh, que va antes en el orden de armar-debs.sh, pone custom0…custom7).
if es_sistema; then
  install -D -m 644 "$AQUI/launchpad.py" "$D_LIB/launchpad/launchpad.py"
  install -d "$D_BIN" "$D_AUTOARRANQUE" "$D_APPS"
  cat > "$D_BIN/mac-launchpad" <<LANZ
#!/bin/sh
if [ "\$#" -eq 0 ]; then
  gdbus call --session --dest $APP_ID --object-path $RUTA_DBUS \\
    --method org.freedesktop.Application.Activate '{}' >/dev/null 2>&1 && exit 0
fi
# El de Vala (el del home o el de /usr/local/bin) si está activado (el marcador del usuario o el de sistema).
for b in "\$HOME/.local/bin/mac-launchpad-vala" /usr/local/bin/mac-launchpad-vala; do
  if [ -z "\$MAC_LAUNCHPAD_PYTHON" ] && [ -x "\$b" ] && { [ -f "\$HOME/.config/mint-macos/launchpad-vala.activo" ] || [ -f /usr/local/share/mint-macos/activo/launchpad-vala ]; }; then
    exec "\$b" "\$@"
  fi
done
exec python3 "$R_LIB/launchpad/launchpad.py" "\$@"
LANZ
  chmod 755 "$D_BIN/mac-launchpad"
  cat > "$D_AUTOARRANQUE/mint-macos-launchpad.desktop" <<AUTO
[Desktop Entry]
Type=Application
Name=Launchpad (residente)
Comment=Deja el Launchpad armado y oculto para que el atajo lo muestre al instante
Exec=$R_BIN/mac-launchpad --residente
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
$MARCA
AUTO
  cat > "$D_APPS/launchpad.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Launchpad
Comment=Abre las aplicaciones de /Applications
Exec=$R_BIN/mac-launchpad
# Nombre propio (regla de tema/README.md): el de Launchpad.app con disco de Mac; si no, la cuadrícula de Mint-Y
# (appgrid, RESPALDOS en tema/iconos/construir.sh).
Icon=sapos-launchpad
Terminal=false
Categories=Utility;
StartupNotify=false
$MARCA
DESKTOP
  K=$RUTA/custom8/
  ajuste_ruta $K name "'Launchpad (⌥⌘L)'"
  ajuste_ruta $K command "'$R_BIN/mac-launchpad'"
  ajuste_ruta $K binding "['$ATAJO', '$ATAJO_KITTY']"
  ajuste_ruta_lista /org/cinnamon/desktop/keybindings/ custom-list custom8
  echo "Launchpad para todos: $R_BIN/mac-launchpad, residente al entrar y ⌥⌘L"
  exit 0
fi

# El atajo de Cinnamon: una entrada personalizada que corre mac-launchpad.
quitar_atajo() {
  local lista nueva="" k
  lista=$(gsettings get $CLAVES custom-list | tr -d "[]',")
  for k in $lista; do
    if [ "$(gsettings get $CLAVES.custom-keybinding:$RUTA/$k/ command 2>/dev/null)" = "'$BIN'" ]; then
      gsettings reset-recursively $CLAVES.custom-keybinding:$RUTA/$k/ 2>/dev/null || true
    else
      nueva="$nueva'$k', "
    fi
  done
  gsettings set $CLAVES custom-list "[${nueva%, }]"
}
poner_atajo() {
  quitar_atajo
  local lista n=0 k
  lista=$(gsettings get $CLAVES custom-list | tr -d "[]',")
  while echo " $lista " | grep -q " custom$n "; do n=$((n + 1)); done  # una línea
  k=custom$n
  gsettings set $CLAVES.custom-keybinding:$RUTA/$k/ name "Launchpad (⌥⌘L)"
  gsettings set $CLAVES.custom-keybinding:$RUTA/$k/ command "$BIN"
  gsettings set $CLAVES.custom-keybinding:$RUTA/$k/ binding "['$ATAJO', '$ATAJO_KITTY']"
  gsettings set $CLAVES custom-list "[$(for x in $lista $k; do printf "'%s', " "$x"; done | sed 's/, $//')]"
}

if [ "${1:-}" = "--quitar" ]; then
  if [ -f "$RESPALDO" ]; then
    cp "$RESPALDO" "$LANZADOR"
    rm -f "$RESPALDO"
    echo "Lanzador anterior devuelto: $LANZADOR"
  elif grep -q "$MARCA" "$LANZADOR" 2>/dev/null; then
    rm -f "$LANZADOR"
    echo "Lanzador propio quitado."
  fi
  quitar_atajo
  rm -f "$AUTOARRANQUE"
  pkill -f "$LIB/launchpad.py" 2>/dev/null || true      # el residente de esta sesión
  pkill -f "^$HOME/.local/bin/mac-launchpad-vala( |\$)" 2>/dev/null || true     # por ruta: pkill -x trunca a 15 caracteres
  rm -f "$BIN"; rm -rf "$LIB"
  echo "Listo. mac-launchpad ya no está instalado."
  exit 0
fi

mkdir -p "$LIB" "$(dirname "$BIN")" "$(dirname "$RESPALDO")"
install -m 0644 "$AQUI/launchpad.py" "$LIB/launchpad.py"
# El Launchpad es residente: arranca oculto con la sesión y el atajo solo le pide, por
# D-Bus y sin arrancar Python, que se muestre o se esconda. Si el proceso no está (se cayó
# o aún no arrancó), el mismo comando lo levanta y lo muestra.
cat > "$BIN" <<LANZ
#!/bin/sh
if [ "\$#" -eq 0 ]; then
  gdbus call --session --dest $APP_ID --object-path $RUTA_DBUS \\
    --method org.freedesktop.Application.Activate '{}' >/dev/null 2>&1 && exit 0
fi
# El de Vala solo se usa si José lo activó (nativo/activar-launchpad.sh deja el marcador) y el binario está instalado;
# nativo/activar-launchpad.sh --quitar, quitar el binario o MAC_LAUNCHPAD_PYTHON=1 devuelven el de Python.
# Los dos comparten el id de aplicación: solo uno es el residente.
NATIVO="\$HOME/.local/bin/mac-launchpad-vala"
if [ -z "\$MAC_LAUNCHPAD_PYTHON" ] && [ -f "\$HOME/.config/mint-macos/launchpad-vala.activo" ] && [ -x "\$NATIVO" ]; then exec "\$NATIVO" "\$@"; fi
exec python3 "$LIB/launchpad.py" "\$@"
LANZ
chmod +x "$BIN"
mkdir -p "$(dirname "$AUTOARRANQUE")"
cat > "$AUTOARRANQUE" <<AUTO
[Desktop Entry]
Type=Application
Name=Launchpad (residente)
Comment=Deja el Launchpad armado y oculto para que el atajo lo muestre al instante
Exec=$BIN --residente
Terminal=false
X-GNOME-Autostart-enabled=true
$MARCA
AUTO

# El lanzador del usuario: el Dock (Plank) apunta a este archivo. Si ya había uno que
# no es nuestro (el de rofi), se guarda una sola vez para poder devolverlo.
if [ -f "$LANZADOR" ] && ! grep -q "$MARCA" "$LANZADOR" && [ ! -f "$RESPALDO" ]; then
  cp "$LANZADOR" "$RESPALDO"
fi
cat > "$LANZADOR" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Launchpad
Comment=Abre las aplicaciones de /Applications
Exec=$BIN
Icon=sapos-launchpad
Terminal=false
Categories=Utility;
StartupNotify=false
$MARCA
DESKTOP
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
poner_atajo
echo "Instalado: $BIN"
echo "Atajo:     ⌥⌘L (Cinnamon: $ATAJO)"
echo "Lanzador:  $LANZADOR (el Dock lo usa)"
# Con if y no con &&: como última línea, sin respaldo (una máquina nueva) el guion
# salía con 1 y paraba a quien lo llama con set -e (MacBook5,1, 09-11-2026).
if [ -f "$RESPALDO" ]; then echo "El anterior quedó en $RESPALDO; ./instalar.sh --quitar lo devuelve."; fi
