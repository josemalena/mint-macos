#!/usr/bin/env bash
# install-sapos/imagen/en-chroot.sh — corre DENTRO del chroot de la imagen, como root (lo llama construir.sh).
# El repo está en /tmp/mint-macos (git archive del commit). Lo que hace (install-sapos/DISENO-INSTALADOR.md, 2.1 y 3):
#
#   1. Xfce junto a Cinnamon: las dos sesiones en la pantalla de inicio, en el vivo y en el disco instalado.
#   2. sapOS y el instalador, de apt: el repo de la casa (apt.koralis.internal) queda puesto en el sistema con
#      paquete/apt-cliente.sh y de ahí salen sapos, sapos-instalador y, si ya existe, mint-macos-escritorio. Con
#      DEBS (construir.sh), de esos .deb (para probar antes de publicar), pero el repo de la casa queda puesto igual.
#      Nada se compila aquí ni va al home de nadie: todo lo de sapOS es de un .deb y «apt upgrade» lo actualiza.
#   3. Las rutas de macOS (/Users, /Volumes, /Applications, ~/Library en /etc/skel).
#   4. En la imagen personal, lo de Apple ya convertido (MINT_MACOS_RECURSOS) y Darling.
#   5. Los esquemas y dconf.
#
# Lo que todavía no está en un .deb (la configuración del escritorio: tema, applets, la barra, el Dock; los
# instalar.sh de modo usuario) va en mint-macos-escritorio cuando exista: ver DISENO-INSTALADOR.md, 7. Antes de eso, el
# sistema instalado trae los programas de sapOS pero no su escritorio.
set -euo pipefail
M=/tmp/mint-macos
PERFIL="${PERFIL:-personal}"
export DEBIAN_FRONTEND=noninteractive
paso() { printf '\n▸ (chroot) %s\n' "$*"; }
instalado() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }  # una línea

paso "apt: las fuentes de Mint"
apt-get update -qq

paso "Xfce (al lado de Cinnamon)"
# xfce4-power-manager: la base es la ISO de Cinnamon, que no lo trae, y sin él Xfce no maneja el brillo (el Control
# Center de la barra lo usa por su ayudante con polkit), la tapa ni el apagado de la pantalla.
apt-get install -y xfce4 xfce4-terminal xfce4-power-manager

paso "el repo de apt de la casa (apt.koralis.internal)"
if ! bash "$M/paquete/apt-cliente.sh" --sin-instalar; then
  [ -d "$M/debs-locales" ] || { echo "✗ el repo de la casa no contesta y no hay DEBS: no hay de dónde sacar sapOS"; exit 1; }
  echo "  ⚠ el repo de la casa no contesta: el sistema instalado no queda apuntando a él"
fi
LOCAL=/etc/apt/sources.list.d/sapos-debs-locales.list
if [ -d "$M/debs-locales" ]; then
  echo "  y los .deb de DEBS ($(ls "$M"/debs-locales/*.deb | wc -l)), por encima del repo"
  echo "deb [trusted=yes] file:$M/debs-locales ./" > "$LOCAL"
  printf 'Package: *\nPin: origin ""\nPin-Priority: 1001\n' > /etc/apt/preferences.d/sapos-debs-locales
fi
apt-get update -qq

paso "sapOS y el instalador"
PAQUETES=(sapos sapos-instalador)
if apt-cache show mint-macos-escritorio >/dev/null 2>&1; then PAQUETES+=(mint-macos-escritorio)
else echo "  ⚠ mint-macos-escritorio todavía no existe: el disco instalado trae los programas, no el escritorio"; fi
apt-get install -y "${PAQUETES[@]}"
# Nuestro Muffin (tema/muffin: los semáforos, la hoja y el puntero que no se mueve al entrar), si viene en DEBS. Con hold,
# para que una actualización de Mint no lo pise; armar-pool.sh lo lleva también al pool de la ISO.
MUFFIN=(muffin libmuffin0 muffin-common gir1.2-meta-muffin-0.0)
if ls "$M"/debs-locales/muffin_*+semaforos*.deb >/dev/null 2>&1; then
  paso "nuestro Muffin ($(basename "$(ls "$M"/debs-locales/muffin_*+semaforos*.deb | head -n1)"))"
  apt-get install -y "${MUFFIN[@]}"
  apt-mark hold "${MUFFIN[@]}"
  grep -q '+semaforos' <<<"$(dpkg-query -W -f='${Version}' muffin)" || { echo "✗ muffin no quedó con el de tema/muffin"; exit 1; }
else
  echo "  ⚠ DEBS no trae nuestro Muffin (tema/muffin): queda el de Mint"
fi
# Nuestro xfwm4 (tema/xfwm4: el compositor pinta su primer cuadro al prender, sin el negro al entrar) y nuestro xfdesktop
# (tema/xfdesktop: el menú de Fynder, el disco con su etiqueta y el fondo antes del map), si vienen en DEBS. Con hold,
# como Muffin; armar-pool.sh los lleva al pool. fork NOMBRE MARCA PAQUETE…: MARCA es lo que trae la versión (+sapos, +fynder).
fork() {
  local nombre="$1" marca="$2"; shift 2
  local deb; deb="$(ls "$M"/debs-locales/"$1"_*"$marca"*.deb 2>/dev/null | head -n1)"
  if [ -z "$deb" ]; then echo "  ⚠ DEBS no trae nuestro $nombre: queda el de Mint"; return 0; fi
  paso "nuestro $nombre ($(basename "$deb"))"
  apt-get install -y "$@"
  apt-mark hold "$@"
  grep -q -- "$marca" <<<"$(dpkg-query -W -f='${Version}' "$1")" || { echo "✗ $1 no quedó con el de tema/"; exit 1; }
}
fork xfwm4 +sapos xfwm4
fork xfdesktop +fynder xfdesktop4 xfdesktop4-data
rm -f "$LOCAL" /etc/apt/preferences.d/sapos-debs-locales
for p in "${PAQUETES[@]}"; do instalado "$p" || { echo "✗ $p no quedó instalado"; exit 1; }; done

# /etc/skel: ~/Library vacía (requisitos.sh la crea para un usuario que ya existe; aquí es para los que nazcan) y las
# rutas de macOS (/Users, /Volumes, /Applications) del sistema.
paso "rutas de macOS"
install -d -m 700 /etc/skel/Library
MINT_MACOS_RAIZ="" bash "$M/requisitos.sh" --solo-rutas-mac 2>/dev/null \
  || echo "  requisitos.sh todavía no tiene --solo-rutas-mac: las rutas se ponen en el primer arranque"

if [ "$PERFIL" = personal ]; then
  # Los semáforos de la Mac en el borde de ventana de Xfce (recursos-apple/semaforos: los de car__Aqua y DarkAqua.car;
  # tema/xfwm4-monterey.py). La pública se queda con los propios.
  if [ -d "$M/recursos-apple/semaforos" ]; then
    for x in /usr/share/themes/Constanza*/xfwm4; do
      case "$x" in *Oscuro*|*oscuro*) v=oscuro ;; *) v=claro ;; esac
      python3 "$M/tema/xfwm4-monterey.py" "$x" "$v" "$M/recursos-apple/semaforos"
    done
  fi
  # La letra de la interfaz en Xfce: la SF de la Mac (la pública se queda con Inter 10 de escritorio/instalar-xfce.sh).
  # Pendiente (15-11-2026): poner Gtk/FontName = «.SF NS 10» en /etc/xdg/sapos-xfce/…/xsettings.xml cuando estén las
  # fuentes SF en /usr/local/share/fonts (en la MacBook ya está así en prueba-b).
  # Lo de Apple (solo la imagen personal de José): el tema, los íconos, los cursores y los fondos ya convertidos en
  # Data. Se ponen como del sistema; el usuario los escoge con su sesión.
  # AirDrop «Contacts Only»: los certificados de Apple del receptor (sapos-omdrop-apple-ca). La pública va sin ellos.
  apt-get install -y sapos-omdrop-apple-ca || echo "  ⚠ sin sapos-omdrop-apple-ca: AirDrop solo como Everyone"
  paso "recursos de Apple (personal)"
  R="$M/recursos-apple"
  [ -d "$R/themes" ] && cp -a "$R/themes/." /usr/share/themes/
  if [ -d "$R/icons" ]; then
    cp -a "$R/icons/." /usr/share/icons/
    # La caché de cada tema copiado (sin ella GTK recorre las carpetas en cada arranque de cada programa).
    for t in "$R"/icons/*/; do
      [ -f "/usr/share/icons/$(basename "$t")/index.theme" ] && gtk-update-icon-cache -q -f "/usr/share/icons/$(basename "$t")" || true
    done
  fi
  [ -d "$R/fondos" ] && { mkdir -p /usr/share/backgrounds/mint-macos; cp -a "$R/fondos/." /usr/share/backgrounds/mint-macos/; }
  [ -d "$R/mint-macos" ] && { mkdir -p /usr/local/share/mint-macos; cp -a "$R/mint-macos/." /usr/local/share/mint-macos/; }
  # Darling vino copiado a /opt/darling (setuid). El DPREFIX de cada usuario se crea al primer «darling shell»;
  # aquí solo el enlace para tenerlo en el PATH.
  [ -x /opt/darling/bin/darling ] && ln -sf /opt/darling/bin/darling /usr/local/bin/darling
fi

paso "esquemas y dconf"
glib-compile-schemas /usr/share/glib-2.0/schemas/
[ -d /usr/local/share/glib-2.0/schemas ] && glib-compile-schemas /usr/local/share/glib-2.0/schemas/
[ -d /etc/dconf/db ] && dconf update || true
