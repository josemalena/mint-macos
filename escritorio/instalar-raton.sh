#!/usr/bin/env bash
# escritorio/instalar-raton.sh — «Scroll direction: Natural» marcado por defecto, como en la Mac, en el ratón y en el
# trackpad. Solo en modo sistema: lo corre armar-debs.sh para mint-macos-escritorio (paquete/deb/ESCRITORIO-SISTEMA.md).
# En las máquinas de José cada uno ya tiene su ajuste y no se toca.
#
# Dos lugares, porque cada sesión lo aplica distinto:
#   /usr/share/X11/xorg.conf.d/41-mint-macos-natural.conf
#                      NaturalScrolling de libinput para todo dispositivo que apunta: vale desde que X lo abre, en el
#                      login, en Xfce y en Cinnamon. Xfce (xfsettsd) solo lo cambia si el usuario lo toca en sus
#                      ajustes; mientras tanto queda este. Va después del 40-libinput.conf, que es el que pone el driver.
#   org.cinnamon.desktop.peripherals.{mouse,touchpad} natural-scroll
#                      Cinnamon (csd-mouse) le pone a cada dispositivo lo que diga esta clave: sin ella, a false, deshacía
#                      lo de X. Es también lo que lee la casilla de System Preferences ▸ Mouse (nativo/preferencias/
#                      paneles/raton.vala, settings/raton.py).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
if ! es_sistema; then
  echo "El scroll natural por defecto se pone en la imagen (MINT_MACOS_DESTINO=sistema): aquí no se toca nada."; exit 0
fi

X="$RAIZ/usr/share/X11/xorg.conf.d"
install -d "$X"
cat > "$X/41-mint-macos-natural.conf" <<'EOF'
# mint-macos (escritorio/instalar-raton.sh): el scroll natural de la Mac, en el ratón y en el trackpad
Section "InputClass"
        Identifier "mint-macos natural scroll pointer"
        MatchIsPointer "on"
        MatchDriver "libinput"
        Option "NaturalScrolling" "true"
EndSection

Section "InputClass"
        Identifier "mint-macos natural scroll touchpad"
        MatchIsTouchpad "on"
        MatchDriver "libinput"
        Option "NaturalScrolling" "true"
EndSection
EOF
ajuste org.cinnamon.desktop.peripherals.mouse natural-scroll true
ajuste org.cinnamon.desktop.peripherals.touchpad natural-scroll true
echo "Scroll natural: X (libinput) y Cinnamon, en el ratón y en el trackpad"
