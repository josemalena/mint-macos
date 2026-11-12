#!/usr/bin/env bash
# Acentos con ⌥ como en la Mac, para un teclado en INGLÉS (la MacBook5,1).
#   ⌥e + vocal → á é í ó ú     ⌥n + n → ñ     ⌥u + u → ü     ⌥1 → ¡     ⌥⇧/ → ¿
#
#   bash acentos-option.sh             lo pone
#   bash acentos-option.sh --deshacer  vuelve keyd a como estaba
#   acentos-option.sh --raiz DIR       sobre un sistema instalado montado en DIR (el instalador de sapOS, como
#                                      root): solo keyd y /etc/default/keyboard, sin sesión ni keyd corriendo
#
# Se corre DESPUÉS de instalar-aqui.sh: necesita el keyd de mint-macos.
# NO en una computadora con teclado español: ahí AltGr+e da €.
#
# Cómo: la distribución English (Macintosh) ya trae los acentos en AltGr (la ⌥
# derecha). keyd traduce SOLO ⌥e, ⌥n, ⌥u, ⌥i, ⌥` y ⌥1 a AltGr; lo demás con ⌥
# sigue siendo Alt, así que Force Quit (⌘⌥Esc), kitty (⌥← ⌥→) y Fynder (⌘↑)
# no se tocan. Nunca la opción lv3:lalt_switch de XKB: esa sí los rompe.
set -euo pipefail
# keyd reload necesita el demonio corriendo: si no está su socket, se habilita y se arranca primero (MacBook5,1,
# 11-11-2026: keyd instalado pero sin correr).
recargar_keyd() {
  if [ ! -S /var/run/keyd.socket ] && [ ! -S /run/keyd.socket ]; then
    echo "  keyd no estaba corriendo: lo arranco"
    sudo systemctl enable --now keyd
  fi
  $SUDO keyd reload
}
RAIZ=""; [ "${1:-}" = "--raiz" ] && { RAIZ="${2:?--raiz DIR}"; shift 2; }
CONF="${KEYD_CONF:-$RAIZ/etc/keyd/default.conf}"
RESP="$CONF.antes-acentos"
SUDO=sudo; [ -w "$CONF" ] && SUDO=

if [ "${1:-}" = "--deshacer" ]; then
  [ -f "$RESP" ] || { echo "✗ no hay $RESP: nada que deshacer"; exit 1; }
  $SUDO cp "$RESP" "$CONF"
  recargar_keyd
  echo "✓ keyd como antes. La distribución sigue en English (Macintosh): se cambia en Keyboard ▸ Layouts."
  exit 0
fi

[ -f "$CONF" ] || { echo "✗ no está $CONF: corre primero instalar-aqui.sh"; exit 1; }
grep -q '^\[alt\]' "$CONF" || { echo "✗ $CONF no tiene la capa [alt] de mint-macos"; exit 1; }

echo "▸ keyd: ⌥ + letra de acento → AltGr"
if grep -q '^e = G-e' "$CONF"; then
  echo "  ya estaba"
else
  [ -f "$RESP" ] || $SUDO cp "$CONF" "$RESP"
  TMP="$(mktemp)"
  awk '
    { print }
    $0 == "[alt]" {
      print "# Acentos como en la Mac con teclado en inglés (acentos-option.sh):"
      print "# en English (Macintosh), AltGr+e es el acento, AltGr+n la tilde de la ñ…"
      print "e = G-e"; print "n = G-n"; print "u = G-u"; print "i = G-i"
      print "grave = G-grave"; print "1 = G-1"
    }
    END { print ""; print "# ⌥⇧/ → ¿ (acentos-option.sh)"; print "[alt+shift]"; print "slash = G-S-slash" }
  ' "$CONF" > "$TMP"
  $SUDO cp "$TMP" "$CONF"; rm -f "$TMP"
  echo "  listo (respaldo: $RESP)"
fi

if [ -n "$RAIZ" ]; then
  # Sin sesión: la distribución del sistema (la pantalla de inicio y la sesión que no tenga otra) va en
  # /etc/default/keyboard; keyd la toma al arrancar.
  echo "▸ distribución English (Macintosh) en $RAIZ/etc/default/keyboard"
  sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="us"/; s/^XKBVARIANT=.*/XKBVARIANT="mac"/' "$RAIZ/etc/default/keyboard"
  grep -q '^XKBVARIANT=' "$RAIZ/etc/default/keyboard" || echo 'XKBVARIANT="mac"' >> "$RAIZ/etc/default/keyboard"
  echo "✓ los acentos con ⌥, desde el primer arranque"
  exit 0
fi

echo "▸ distribución English (Macintosh), en la sesión y en la pantalla de inicio"
gsettings set org.gnome.libgnomekbd.keyboard layouts "['us\tmac']"
if gsettings get org.gnome.libgnomekbd.keyboard options | grep -q 'lv3'; then  # una línea
  echo "  ⚠ hay una opción «3rd level» puesta: quítala en Keyboard ▸ Layouts ▸ Options…, choca con keyd"
fi
# La del sistema (la pantalla de inicio, la consola) en /etc/default/keyboard, como con --raiz: «localectl
# set-x11-keymap» no sirve en Mint («Setting X11 and console keymaps is not supported in Debian», MacBook5,1,
# 11-11-2026). keyboard-configuration es el dueño del archivo; setupcon lo aplica a la consola.
sudo sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="us"/; s/^XKBVARIANT=.*/XKBVARIANT="mac"/' /etc/default/keyboard
grep -q '^XKBVARIANT=' /etc/default/keyboard || echo 'XKBVARIANT="mac"' | sudo tee -a /etc/default/keyboard >/dev/null
! command -v setupcon >/dev/null || sudo setupcon --keyboard-only 2>/dev/null || true

recargar_keyd
echo "✓ Prueba en un editor: ⌥e y después a → á; ⌥n y después n → ñ. Para quitarlo: bash $0 --deshacer"
