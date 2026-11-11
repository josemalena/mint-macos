#!/bin/bash
# Las extensiones de Cinnamon de mint-macos.
#
#   ./instalar.sh              copia las extensiones a ~/.local/share/cinnamon/extensions
#   ./instalar.sh --encender   además las enciende (enabled-extensions), sin
#                              apagar las que ya estén encendidas
#
# Hoy:
#   cmdtab@macos         el ⌘Tab de Catalina; encendida reemplaza el selector
#                        de Cinnamon, apagada vuelve el de Cinnamon.
#   misioncontrol@macos  ⌃↑ todas las ventanas, ⌃↓ las de la app del frente,
#                        ⌃← ⌃→ entre escritorios (necesita la capa [control]
#                        de keyd/default.conf).
#   sombras@macos        la sombra de las ventanas medida en la Mac (perfil: apps/efectos.json);
#                        sin sombra medida queda la de Cinnamon.
#   entrada@macos        la espera de Catalina al iniciar sesión: solo el
#                        fondo, y la barra de menú con un fundido cuando iCloud
#                        y el escritorio de Fynder están listos.
#
# Respalda enabled-extensions y deja volver.sh en
# ~/.local/share/respaldos/extensiones-<fecha>/.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
source "$AQUI/../lib/destino.sh"
DESTINO="$HOME/.local/share/cinnamon/extensions"
EXTENSIONES=(cmdtab@macos misioncontrol@macos entrada@macos sombras@macos)
ENCENDER=false
[ "${1:-}" = "--encender" ] && ENCENDER=true

# En modo sistema (sapOS): las cuatro y Magic Lamp en /usr/share/cinnamon/extensions, encendidas para todos con el
# mismo orden que tiene José (Magic Lamp primero). Sin respaldo: el paquete se quita con apt.
if es_sistema; then
  for e in "${EXTENSIONES[@]}"; do
    rm -rf "${D_CINNAMON:?}/extensions/$e"; mkdir -p "$D_CINNAMON/extensions"
    cp -a "$AQUI/$e" "$D_CINNAMON/extensions/$e"
  done
  bash "$AQUI/magiclamp.sh"
  ajuste org.cinnamon enabled-extensions "['CinnamonMagicLamp@klangman', $(printf "'%s', " "${EXTENSIONES[@]}" | sed 's/, $//')]"
  echo "  extensiones: Magic Lamp ${EXTENSIONES[*]} (encendidas para todos)"
  exit 0
fi

RESPALDO="$HOME/.local/share/respaldos/extensiones-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESPALDO" "$DESTINO"
antes="$(gsettings get org.cinnamon enabled-extensions)"
echo "$antes" > "$RESPALDO/enabled-extensions.txt"

for e in "${EXTENSIONES[@]}"; do
  [ -d "$DESTINO/$e" ] && cp -a "$DESTINO/$e" "$RESPALDO/$e.anterior"
  rm -rf "$DESTINO/$e"
  cp -a "$AQUI/$e" "$DESTINO/$e"
done

cat > "$RESPALDO/volver.sh" <<EOF
#!/bin/bash
# Deja las extensiones como estaban antes de $(date '+%d-%m-%Y %H:%M').
gsettings set org.cinnamon enabled-extensions "$antes"
$(for e in "${EXTENSIONES[@]}"; do
    echo "rm -rf \"$DESTINO/$e\""
    echo "[ -d \"$RESPALDO/$e.anterior\" ] && cp -a \"$RESPALDO/$e.anterior\" \"$DESTINO/$e\""
  done)
echo "Listo: el ⌘Tab vuelve a ser el de Cinnamon."
EOF
chmod +x "$RESPALDO/volver.sh"

if $ENCENDER; then
  nueva="$(python3 - "$antes" "${EXTENSIONES[@]}" <<'PY'
import ast, sys
txt = sys.argv[1].replace("@as ", "")
lista = ast.literal_eval(txt) if txt.strip() else []
for e in sys.argv[2:]:
    if e not in lista:
        lista.append(e)
print(str(lista))
PY
)"
  gsettings set org.cinnamon enabled-extensions "$nueva"
  echo "Extensiones encendidas: $nueva"
else
  echo "Extensiones copiadas (sin encender): ${EXTENSIONES[*]}"
fi
echo "Respaldo y vuelta atrás: $RESPALDO/volver.sh"
