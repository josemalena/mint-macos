#!/usr/bin/env bash
# Instala los diálogos de sesión en Vala (mac-sesion), compilados del HEAD commiteado.
#   ./instalar.sh            compila e instala; los atajos y el applet usan el binario
#   ./instalar.sh --reiniciar   además reinicia los residentes (mac-ventanas, mac-preferencias) para que atiendan con lo nuevo
#   ./instalar.sh --python   vuelta atrás: quita el binario y todo vuelve a applemenu.py
#   ./instalar.sh --sin-compilar   los binarios ya están en ~/.local/bin (el paquete, instalar-aqui.sh):
#                                  solo los lanzadores (App Store, Activity Monitor) y el de los emojis
# El lanzador (mac-sesion-lanzar) decide solo: con el binario puesto lo usa, sin él cae a Python.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
# En modo sistema (sapOS; armar-debs.sh): los binarios ya vienen en mint-macos-nativo (/usr/local/bin). Aquí va lo que los
# acompaña, para todos: el emoji de Python de respaldo y su lanzador, los .desktop del menú, y los residentes y las
# versiones en Vala activos, como los tiene José (ventanas, System Preferences, Launchpad y la barra de capturas).
if es_sistema; then
  install -D -m 755 "$AQUI/../capturas/emojis.py" "$RAIZ/usr/local/share/mint-macos/emojis.py"
  install -D -m 755 "$AQUI/mac-emojis-lanzar" "$D_BIN/mac-emojis"
  for d in mac-tienda mac-actividad mac-disk-utility; do install -D -m 644 "$AQUI/$d.desktop" "$D_APPS/$d.desktop"; done
  for m in ventanas preferencias-vala launchpad-vala captura-vala; do marcar_activo "$m"; done
  install -d "$D_AUTOARRANQUE"
  cat > "$D_AUTOARRANQUE/mint-macos-ventanas.desktop" <<'DESK'
[Desktop Entry]
Type=Application
Name=mint-macos-ventanas
Comment=Diálogos de sesión, Force Quit y la barra de capturas, listos para abrirse al instante
Exec=/usr/local/bin/mac-ventanas --residente
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
DESK
  echo "residentes y versiones en Vala activos para todos; lanzadores del App Store, Activity Monitor y Disk Utility"
  exit 0
fi

# Lo que va después de tener los binarios, se compilen aquí o vengan en el paquete.
lanzadores() {
    # ⌃⌘Espacio llama a ~/.local/bin/mac-emojis: pasa a ser el lanzador (residente → binario → Python, que queda copiado).
    install -D -m 755 "$AQUI/../capturas/emojis.py" "$HOME/.local/share/mint-macos/emojis.py"
    install -m 755 "$HOME/.local/bin/mac-emojis-lanzar" "$HOME/.local/bin/mac-emojis"
    # El App Store: lanzador en el menú de aplicaciones; el servicio de /Applications (aplicaciones.path) lo copia para
    # Launchpad. El Dock (tema/plank/configurar.sh, en el lugar de mintinstall) y el menú Apple (applemenu) apuntan a él.
    install -D -m 755 "$AQUI/mac-tienda.desktop" "$HOME/.local/share/applications/mac-tienda.desktop"
    install -D -m 755 "$AQUI/mac-actividad.desktop" "$HOME/.local/share/applications/mac-actividad.desktop"
    # Disk Utility: solo si el binario está (un paquete de antes no lo trae); los glifos de la barra, de recursos.sh
    if [ -x "$HOME/.local/bin/mac-disk-utility" ] || command -v mac-disk-utility >/dev/null; then
        install -D -m 755 "$AQUI/mac-disk-utility.desktop" "$HOME/.local/share/applications/mac-disk-utility.desktop"
    fi
    mkdir -p "$HOME/.config/mint-macos"
    grep -qs '^arriba mac-tienda.desktop' "$HOME/.config/mint-macos/aplicaciones.conf" \
      || echo 'arriba mac-tienda.desktop' >> "$HOME/.config/mint-macos/aplicaciones.conf"
}

case "${1:-}" in
  --sin-compilar)
    for b in mac-tienda mac-actividad mac-emojis-lanzar; do
      [ -x "$HOME/.local/bin/$b" ] || { echo "✗ falta ~/.local/bin/$b: corre ./instalar.sh (compila) o instala el paquete" >&2; exit 1; }
    done
    lanzadores
    echo "lanzadores del App Store y del Activity Monitor puestos (los binarios ya estaban)" ;;
  --python)
    rm -f "$HOME/.local/bin/mac-sesion" "$HOME/.local/bin/mac-gatekeeper" "$HOME/.local/bin/mac-polkit" "$HOME/.local/bin/mac-forcequit" "$HOME/.local/bin/mac-launchpad-vala" "$HOME/.config/mint-macos/launchpad-vala.activo" \
      "$HOME/.local/bin/mac-captura-herramienta-vala" "$HOME/.config/mint-macos/captura-vala.activo" \
      "$HOME/.local/bin/mac-ventanas" "$HOME/.config/mint-macos/ventanas.activo" \
      "$HOME/.local/bin/mac-preferencias" "$HOME/.local/bin/mac-acerca" "$HOME/.local/bin/mac-acerca-lanzar" "$HOME/.local/bin/mac-emojis-vala" "$HOME/.local/bin/mac-emojis-lanzar" "$HOME/.config/mint-macos/preferencias-vala.activo" "$HOME/.config/autostart/mint-macos-ventanas.desktop" \
      "$HOME/.local/bin/mac-disk-utility" "$HOME/.local/share/applications/mac-disk-utility.desktop"
    install -m 755 "$AQUI/../capturas/emojis.py" "$HOME/.local/bin/mac-emojis"       # ⌃⌘Espacio vuelve al guion de Python
    echo "mac-sesion, mac-forcequit, mac-launchpad-vala, mac-captura-herramienta-vala, mac-ventanas, mac-preferencias y mac-polkit quitados (cierra antes el residente con activar-preferencias.sh --quitar) (si había un residente mac-ventanas, ciérralo con activar-ventanas.sh --quitar antes): los diálogos de sesión vuelven a applemenu.py, Force Quit a forcekill.py y el agente a agente.py, ⇧⌘5 a herramienta.py" ;;
  ""|--reiniciar)
    "$AQUI/compilar-desde-head.sh" "$HOME"
    echo "instalado en ~/.local/bin (mac-sesion, mac-forcequit, mac-launchpad-vala, mac-captura-herramienta-vala, mac-ventanas, mac-preferencias, mac-sesion-lanzar y, si hay headers de polkit, mac-polkit)"
    lanzadores
    # Un residente sigue con el código viejo en memoria y es el que atiende los atajos (⇧⌘5, Force Quit, los
    # diálogos de sesión, System Preferences): con el binario nuevo en disco no basta. Se compara la hora de
    # arranque del proceso con la del binario, y se avisa o, con --reiniciar, se reinicia.
    viejo=0
    for r in mac-ventanas mac-preferencias; do
      bin="$HOME/.local/bin/$r"
      [ -x "$bin" ] || continue
      for pid in $(pgrep -f "^$bin --residente" 2>/dev/null || true); do
        arranque="$(date -d "$(ps -o lstart= -p "$pid")" +%s)"
        if [ "$arranque" -lt "$(stat -c %Y "$bin")" ]; then
          echo "⚠ $r --residente (pid $pid, arrancó $(date -d @"$arranque" '+%F %T')) sigue con el código viejo: el binario es de $(date -d @"$(stat -c %Y "$bin")" '+%F %T')"
          viejo=1
        fi
      done
    done
    if [ "$viejo" = 1 ]; then
      if [ "${1:-}" = "--reiniciar" ]; then
        "$AQUI/activar-ventanas.sh" >/dev/null
        [ -f "$HOME/.config/mint-macos/preferencias-vala.activo" ] && "$AQUI/activar-preferencias.sh" >/dev/null
        echo "residentes reiniciados"
      else
        echo "  → reinícialos con: $0 --reiniciar (o activar-ventanas.sh / activar-preferencias.sh)"
      fi
    fi ;;
  *) echo "uso: $0 [--reiniciar|--python]" >&2; exit 2 ;;
esac
