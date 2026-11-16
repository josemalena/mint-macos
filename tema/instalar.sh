#!/usr/bin/env bash
# Instala y activa el tema Constanza (oscuro, estilo macOS Catalina/Mojave).
#   ./instalar.sh             construye todo y lo activa
#   ./instalar.sh --construir solo construye (no cambia nada de la sesión)
#   ./instalar.sh --deshacer  vuelve a como estaba antes de la última activación
# Respaldos en ~/.mint-macos-respaldo/<fecha>-constanza/.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/comun.sh"
source "$AQUI/dock.sh"   # Muelle o el Plank de antes
RESP_BASE="$HOME/.mint-macos-respaldo"
ULTIMO="$RESP_BASE/ultimo-constanza"
KITTY="$HOME/.config/kitty/kitty.conf"
GTKCSS="$HOME/.config/gtk-3.0/gtk.css"
LANZADORES="$DOCK_CONFIG/dock1/launchers"
paso() { printf '\n▸ %s\n' "$*"; }
source "$AQUI/../lib/destino.sh"

# En modo sistema (sapOS; lo corre armar-debs.sh para mint-macos-escritorio): Constanza sin nada de la Mac
# (MINT_MACOS_SIN_MAC=1: los semáforos de Mojave, Inter, los íconos de Adwaita y el cursor WhiteSur) en /usr/share,
# y activo como valor por defecto de todos, en Cinnamon y en las apps GNOME. El fondo es el de Mint: el de Catalina
# es de Apple. Lo de Apple lo pone la imagen «personal» desde MINT_MACOS_RECURSOS.
if es_sistema; then
  export MINT_MACOS_SIN_MAC=1
  # El cursor: WhiteSur-cursors en el commit fijo de versiones.sh (José, 11-11-2026, en lugar del Bibata de Mint). Es
  # GPL-3.0: su LICENSE y de dónde salió van al lado, en la carpeta del tema.
  source "$AQUI/../versiones.sh"
  CURSOR=WhiteSur-cursors
  paso "Cursor $CURSOR (${WHITESUR_CURSORES_COMMIT:0:8}) en $R_ICONOS"
  CT="$(mktemp -d)"
  git -C "$CT" init -q && git -C "$CT" fetch -q --depth 1 "$WHITESUR_CURSORES_REPO" "$WHITESUR_CURSORES_COMMIT" \
    && git -C "$CT" checkout -q FETCH_HEAD || { rm -rf "$CT"; echo "✗ no se pudo bajar $WHITESUR_CURSORES_REPO" >&2; exit 1; }
  [ -f "$CT/dist/index.theme" ] && [ -d "$CT/dist/cursors" ] || { rm -rf "$CT"; echo "✗ $CURSOR sin dist/" >&2; exit 1; }
  rm -rf "${D_ICONOS:?}/$CURSOR"; install -d "$D_ICONOS/$CURSOR"
  cp -a "$CT/dist/." "$D_ICONOS/$CURSOR/"
  install -m 644 "$CT/LICENSE" "$D_ICONOS/$CURSOR/LICENSE"
  printf 'WhiteSur-cursors de vinceliuice, GPL-3.0 (LICENSE al lado), sin cambios.\nOrigen: %s\nCommit: %s\n' \
    "$WHITESUR_CURSORES_REPO" "$WHITESUR_CURSORES_COMMIT" > "$D_ICONOS/$CURSOR/ORIGEN"
  # El cursor por defecto de X (la pantalla de inicio antes del greeter, las apps que no leen xsettings ni gsettings):
  # la alternativa x-cursor-theme, que escritorio.postinst registra con prioridad 120, por encima del Bibata de Mint (110).
  printf '[Icon Theme]\nInherits=%s\n' "$CURSOR" > "$D_ICONOS/$CURSOR/cursor.theme"
  rm -rf "$CT"
  paso "Tema GTK Constanza (16 variantes) en $R_TEMAS, y el del Dock"
  CONSTANZA_TEMAS="$D_TEMAS" CONSTANZA_PLANK="$RAIZ/usr/local/share/plank/themes" CONSTANZA_CURSORES="$CURSOR" \
    bash "$AQUI/gtk/construir.sh"
  # El Dock de Monterey (Samana-Claro y Samana-Oscuro): Appearance lo escoge con la versión Monterey (rust/apariencia) y, si
  # falta, Muelle cae en Default, con la placa corrida (José, 15-11-2026). Son solo medidas y colores sobre el Dock de
  # Mojave, nada de la Mac, así que van en el .deb; el GTK de Samaná (con los catálogos de la Mac) no: se arma al lado y
  # se tira.
  paso "Tema del Dock de Monterey (Samana-Claro y Samana-Oscuro)"
  SAMANA_GTK="$(mktemp -d)"
  TEMA_BASE=Samana CONSTANZA_VARIANTES="Oscuro Claro" CONSTANZA_TEMAS="$SAMANA_GTK" \
    CONSTANZA_PLANK="$RAIZ/usr/local/share/plank/themes" bash "$AQUI/gtk/construir.sh"
  rm -rf "$SAMANA_GTK"
  # El borde de ventana de Monterey en Xfce (xfwm4), entero, con semáforos propios (sin nada de Apple: la pública). La
  # ISO personal le pone después los de la Mac (install-sapos/imagen/en-chroot.sh).
  for x in "$D_TEMAS"/Constanza*/xfwm4; do
    [ -d "$x" ] || continue
    case "$x" in *Oscuro*|*oscuro*) v=oscuro ;; *) v=claro ;; esac
    python3 "$AQUI/xfwm4-monterey.py" "$x" "$v"
  done
  paso "Íconos Constanza en $R_ICONOS (sin la Mac: hereda de Mint-Y, Adwaita, gnome y hicolor)"
  CONSTANZA_DESTINO="$D_ICONOS/Constanza" bash "$AQUI/iconos/construir.sh"
  paso "Activo para todos (override)"
  for e in org.cinnamon.desktop.interface org.gnome.desktop.interface; do
    ajuste $e gtk-theme "'Constanza-Oscuro'"
    ajuste $e icon-theme "'Constanza'"
    ajuste $e font-name "'Inter 10'"
    ajuste $e cursor-theme "'$CURSOR'"
  done
  ajuste org.gnome.desktop.interface document-font-name "'Inter 10'"
  ajuste org.cinnamon.theme name "'Constanza-Oscuro'"
  for e in org.cinnamon.desktop.wm.preferences org.gnome.desktop.wm.preferences; do
    ajuste $e theme "'Constanza-Oscuro'"
    ajuste $e button-layout "'close,minimize,maximize:'"
    ajuste $e titlebar-font "'Inter 9.75'"
  done
  ajuste_ruta /org/mintmacos/muelle/docks/dock1/ theme "'Constanza-Oscuro'"
  # El fondo: gris liso #3D3D3D, ni el de Mint ni uno de Apple (José, 12-11-2026). Sin picture-uri, limpiar-raiz.sh y la
  # pantalla de inicio también quedan en gris.
  ajuste org.cinnamon.desktop.background picture-uri "''"
  ajuste org.cinnamon.desktop.background picture-options "'none'"
  ajuste org.cinnamon.desktop.background color-shading-type "'solid'"
  ajuste org.cinnamon.desktop.background primary-color "'#3D3D3D'"
  # El logo de sapOS (tema/logo/logo-sapos.png, José, 12-11-2026: en las dos ISO): el menú de la barra cuando no está la
  # manzana de la Mac (la personal la trae de sus recursos, nunca de un .deb).
  install -D -m 644 "$AQUI/logo/logo-sapos.png" "$RAIZ$R_DATOS/mint-macos/logo-sapos.png"
  echo "  Constanza-Oscuro, íconos Constanza, Inter y los semáforos a la izquierda"
  exit 0
fi

DCONF_RUTAS=(/org/cinnamon/desktop/interface/ /org/gnome/desktop/interface/ \
             /org/cinnamon/desktop/wm/preferences/ /org/cinnamon/theme/ \
             "$DOCK_DCONF/docks/" /org/nemo/ \
             /org/cinnamon/desktop/background/ \
             /org/cinnamon/settings-daemon/plugins/xsettings/)

reiniciar_plank() {   # el Dock que toque (Muelle o Plank); para cualquiera de los dos que corra
  local n p
  for n in $DOCK_PROCESOS; do for p in $(pgrep -x "$n"); do kill "$p"; done; done; sleep 1
  setsid nohup "$DOCK_BIN" >/dev/null 2>&1 < /dev/null &
}

if [ "${1:-}" = "--deshacer" ]; then
  R="$(cat "$ULTIMO" 2>/dev/null)" || { echo "No hay respaldo de Constanza."; exit 1; }
  paso "Volviendo al respaldo $R"
  for ruta in "${DCONF_RUTAS[@]}"; do
    f="$R/$(echo "$ruta" | tr '/' '_' | sed 's/^_//;s/_$//').dconf"
    [ -f "$f" ] && dconf load "$ruta" < "$f"
  done
  [ -f "$R/kitty.conf" ] && cp "$R/kitty.conf" "$KITTY"
  [ -f "$R/gtk.css" ] && cp "$R/gtk.css" "$GTKCSS"
  if [ -d "$R/lanzadores" ]; then
    rm -f "$LANZADORES"/*.dockitem; cp "$R/lanzadores/"*.dockitem "$LANZADORES/" 2>/dev/null || true
  fi
  reiniciar_plank
  echo "  listo; en kitty, ctrl+shift+F5 recarga la fuente"
  exit 0
fi

trap desmontar_mac EXIT
paso "Disco de la Mac (íconos del Finder, San Francisco y fondo)"
if montar_mac_sistema; then echo "  $MAC_SISTEMA"; export MAC_SISTEMA; HAY_MAC=1
else echo "  no está: Adwaita e Inter"; HAY_MAC=0; fi

paso "Tema GTK Constanza-Oscuro";  "$AQUI/gtk/construir.sh"
paso "Íconos Constanza";           "$AQUI/iconos/construir.sh"
paso "Fuentes San Francisco";      "$AQUI/fuentes/desde-mac.sh" || true
paso "Fondo de Catalina";         "$AQUI/fondo/desde-mac.sh" || true
paso "Manzana del menú Apple";     python3 "$AQUI/manzana/desde-fuente.py" || true
desmontar_mac

[ "${1:-}" = "--construir" ] && { echo; echo "Construido; no se activó nada."; exit 0; }

paso "Respaldo de lo actual"
R="$RESP_BASE/$(date +%Y%m%d-%H%M%S)-constanza"; mkdir -p "$R"
for ruta in "${DCONF_RUTAS[@]}"; do
  dconf dump "$ruta" > "$R/$(echo "$ruta" | tr '/' '_' | sed 's/^_//;s/_$//').dconf"
done
[ -f "$KITTY" ] && cp "$KITTY" "$R/kitty.conf"
[ -f "$GTKCSS" ] && cp "$GTKCSS" "$R/gtk.css"
# Los lanzadores del dock son archivos, no dconf: van aparte.
[ -d "$LANZADORES" ] && { mkdir -p "$R/lanzadores"; cp "$LANZADORES"/*.dockitem "$R/lanzadores/" 2>/dev/null || true; }
echo "$R" > "$ULTIMO"; echo "  $R"

paso "Activando"
gsettings set org.cinnamon.desktop.interface gtk-theme 'Constanza-Oscuro'
gsettings set org.cinnamon.desktop.wm.preferences theme 'Constanza-Oscuro'
gsettings set org.cinnamon.theme name 'Constanza-Oscuro'
gsettings set org.cinnamon.desktop.interface icon-theme 'Constanza'
# Los cursores de Catalina van dentro de Constanza si construir.sh tuvo disco
# de Mac; si no, McMojave.
# libXcursor de Mint 22 busca solo en ~/.icons, /usr/share/icons y
# /usr/share/pixmaps, no en ~/.local/share/icons: va un enlace en ~/.icons.
if [ -d "$HOME/.local/share/icons/Constanza/cursors" ]; then
  CURSORES=Constanza
  mkdir -p "$HOME/.icons"
  if [ ! -e "$HOME/.icons/Constanza" ] || [ -L "$HOME/.icons/Constanza" ]; then
    ln -sfn ../.local/share/icons/Constanza "$HOME/.icons/Constanza"
  fi
else
  CURSORES=McMojave-cursors
fi
gsettings set org.cinnamon.desktop.interface cursor-theme "$CURSORES" 2>/dev/null || true
# El cursor por defecto del usuario, para las apps que no leen el de Cinnamon
# (sin esto sale el Bibata de Mint). Solo si no hay uno o es el nuestro.
DEF="$HOME/.icons/default/index.theme"
if [ ! -e "$DEF" ] || grep -q '^# mint-macos' "$DEF"; then
  mkdir -p "$HOME/.icons/default"
  printf '# mint-macos (tema/instalar.sh)\n[Icon Theme]\nInherits=%s\n' "$CURSORES" > "$DEF"
fi
gsettings set org.cinnamon.desktop.wm.preferences button-layout 'close,minimize,maximize:'
dconf write "$DOCK_DCONF/docks/dock1/theme" "'Constanza-Oscuro'"
# El resto del dock (tamaño, zoom, posición, monitor, lanzadores) lo pone
# plank/configurar.sh, de la sesión de Plank.
"$AQUI/plank/configurar.sh" || echo "  ✗ plank/configurar.sh falló; el dock queda como estaba"

# Fondo: Catalina al atardecer, si se pudo sacar de la Mac; si no, se queda
# el que haya. «zoom» llena los dos monitores (16:10 y 5:4) recortando
# arriba y abajo de la imagen cuadrada, sin franjas.
FONDO="$HOME/.local/share/backgrounds/constanza/catalina.jpg"
if [ -f "$FONDO" ]; then
  gsettings set org.cinnamon.desktop.background picture-uri "file://$FONDO"
  gsettings set org.cinnamon.desktop.background picture-options 'zoom'
  echo "  fondo: $FONDO"
fi

# Ojo con pipefail: «fc-list | grep -q» falla al azar porque grep corta la
# tubería y fc-list muere por SIGPIPE. Por eso se lee primero a una variable.
FAMILIAS="$(fc-list : family)"
if grep -q '^\.SF NS$\|,\.SF NS$\|^\.SF NS,' <<< "$FAMILIAS"; then
  FUENTE='.SF NS'; TITULO='.SF NS'
else
  dpkg -s fonts-inter >/dev/null 2>&1 || sudo apt install -y fonts-inter
  FUENTE='Inter'; TITULO='Inter'
fi
gsettings set org.cinnamon.desktop.interface font-name "$FUENTE 10"
gsettings set org.gnome.desktop.interface font-name "$FUENTE 10"
gsettings set org.gnome.desktop.interface document-font-name "$FUENTE 10"
# El título de la ventana, como en Catalina: 13 px (9.75 pt) en peso normal,
# un punto más chico que los menús (14 px, en catalina.css).
gsettings set org.cinnamon.desktop.wm.preferences titlebar-font "$TITULO 9.75"
# Los nombres del escritorio, como en macOS: negrita a 12 px (9 pt a 96 ppp).
# Sin la SF se queda la fuente de interfaz normal.
# Y sin hinting, como macOS: con «slight», la SF variable en negrita a 12 px
# pierde el punto de la «i» y se deforma (lo comprobó Planner con pango-view).
# Afecta a todo el escritorio; el suavizado en gris, sin colores en los bordes.
if [ "$FUENTE" = '.SF NS' ]; then
  gsettings set org.nemo.desktop font '.SF NS Bold 9'
  gsettings set org.cinnamon.settings-daemon.plugins.xsettings hinting 'none'
  gsettings set org.cinnamon.settings-daemon.plugins.xsettings antialiasing 'grayscale'
else
  gsettings set org.nemo.desktop font "$FUENTE 10"
fi
echo "  fuente: $FUENTE"

# El segmentado y demás retoques ya vienen dentro del tema: el gtk.css del
# usuario deja de importar mint-macos.css.
[ -f "$GTKCSS" ] && sed -i '/@import url("mint-macos.css");/d' "$GTKCSS"

# kitty con SF Mono, si está. Los glifos de Nerd Font del prompt siguen
# saliendo de MesloLGS NF con symbol_map.
if [ -f "$KITTY" ] && grep -qx 'SF Mono' <<< "$FAMILIAS"; then
  sed -i -e 's/^font_family .*/font_family      SF Mono/' \
         -e 's/^bold_font .*/bold_font        auto/' \
         -e 's/^italic_font .*/italic_font      auto/' \
         -e 's/^bold_italic_font .*/bold_italic_font auto/' "$KITTY"
  grep -q '^symbol_map .*MesloLGS' "$KITTY" || \
    printf '\n# Glifos de Nerd Font (prompt, íconos) desde MesloLGS NF\nsymbol_map U+E000-U+F8FF,U+F0000-U+FFFFF MesloLGS NF\n' >> "$KITTY"
  echo "  kitty: SF Mono (ctrl+shift+F5 para recargar)"
fi

reiniciar_plank
echo; echo "Constanza activado. Para volver atrás: $0 --deshacer"
