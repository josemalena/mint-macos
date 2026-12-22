# caso: la sesión de iCloud vence con System Preferences ya abierto. icloud-aviso deja la marca sin pasar por org.mintmacos.AppleID1 (no hay
# señal Cambio) y la ventana se entera sola: sale «Update Apple ID Settings», y se va cuando la marca se quita.
# límite: 90
prueba() {
  requiere mac-preferencias python3
  export MP_PYTHON_DIR="$MINT_MACOS_REPO/settings"
  export APPLEID_REGISTRO="$HOME/appleid-registro.txt" APPLEID_FALSO_MARCA="prueba@example.com"
  local marca="$HOME/.local/state/mint-macos/icloud-vencida" v pid atspi arbol=""
  mkdir -p "$(dirname "$marca")"
  liberar_nombre_dbus org.mintmacos.AppleID1
  lanzar python3 "$MINT_MACOS_REPO/pruebas/ayudantes/appleid-falso.py"
  for _ in $(seq 50); do
    [ "$(gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus -m org.freedesktop.DBus.NameHasOwner org.mintmacos.AppleID1 2>/dev/null)" = "(true,)" ] && break
    sleep 0.2
  done
  lanzar mac-preferencias
  v="$(esperar_ventana '[Mm]ac-settings' 40)"
  pid="$(xdotool getwindowpid "$v")"
  atspi="$(dirname "$PRUEBAS_LIB")/atspi.py"
  esperar_texto "$v" "Software Update" 20
  sleep 2
  arbol="$(python3 "$atspi" --pid "$pid" --volcar 2>/dev/null)"
  ! grep -q "Update Apple ID Settings" <<<"$arbol" || falla "el aviso salió con la sesión viva"

  echo "2026-12-21 21:17:00 421" > "$marca"
  esperar_texto "$v" "Update Apple ID Settings" 10
  paso "la marca apareció y el aviso salió solo"
  captura vencida
  rm "$marca"
  for _ in $(seq 20); do
    arbol="$(python3 "$atspi" --pid "$pid" --volcar 2>/dev/null)"
    grep -q "Update Apple ID Settings" <<<"$arbol" || break
    sleep 0.5
  done
  ! grep -q "Update Apple ID Settings" <<<"$arbol" || falla "el aviso sigue sin la marca"
  paso "la marca se fue y el aviso también"
}
