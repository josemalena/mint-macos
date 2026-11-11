# caso: la sesión de iCloud venció (org.mintmacos.AppleID1 de mentira): la insignia roja y «Update Apple ID Settings» con «Continue»
# en System Preferences; mac-preferencias appleid --renovar (el «Continue» de la notificación) abre «Apple ID Password» con el Apple ID
# guardado y después «Apple ID Verification Code». Con el código el aviso y la insignia se van. Los secretos no se anotan en ningún lado.
# límite: 150
# Los píxeles del rojo de la insignia (#ff3b30) en una captura: la insignia va dentro del botón de Apple ID, que no enseña sus hijos
# por accesibilidad.
rojos() { convert "$1" -fuzz 5% -fill black +opaque '#ff3b30' -fill white -opaque '#ff3b30' -format '%[fx:round(mean*w*h)]' info:; }

prueba() {
  requiere mac-preferencias xdotool python3 convert
  necesita_teclado
  export MP_PYTHON_DIR="$MINT_MACOS_REPO/settings"
  export APPLEID_REGISTRO="$HOME/appleid-registro.txt" APPLEID_FALSO_VENCIDA="prueba@example.com"
  : > "$APPLEID_REGISTRO"
  liberar_nombre_dbus org.mintmacos.AppleID1
  lanzar python3 "$MINT_MACOS_REPO/pruebas/ayudantes/appleid-falso.py"
  # Estado activaría el servicio de verdad (tiene activación por D-Bus): se espera el nombre sin llamarlo.
  for _ in $(seq 50); do
    [ "$(gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus -m org.freedesktop.DBus.NameHasOwner org.mintmacos.AppleID1 2>/dev/null)" = "(true,)" ] && break
    sleep 0.2
  done
  lanzar mac-preferencias
  local v pid atspi
  v="$(esperar_ventana '[Mm]ac-settings' 40)"
  pid="$(xdotool getwindowpid "$v")"
  atspi="$(dirname "$PRUEBAS_LIB")/atspi.py"
  esperar_texto "$v" "Update Apple ID Settings" 20
  esperar_texto "$v" "Some account services will not be available until you sign in again." 5
  python3 "$atspi" --pid "$pid" --texto "Apple ID" --rol "push button" --segundos 5 >&2 || falla "el botón de Apple ID perdió su nombre"
  captura aviso
  local n; n="$(rojos "$PRUEBAS_RES/$PRUEBAS_CASO-aviso.png")"
  paso "píxeles de la insignia: $n"
  [ "$n" -ge 30 ] || falla "sin la insignia roja sobre Apple ID ($n píxeles)"

  # Lo que hace «Continue» en la notificación (icloud-aviso): la línea de comando le llega a la ventana que ya está abierta.
  timeout 20 mac-preferencias appleid --renovar >&2 || falla "mac-preferencias appleid --renovar no terminó"
  esperar_texto "$v" "Apple ID Password" 15
  esperar_texto "$v" "Enter the Apple ID password for “prueba@example.com”." 5
  sleep 2
  captura clave
  xdotool type --delay 40 "mala"; xdotool key Return
  esperar_texto "$v" "Your Apple ID or password was incorrect." 15
  sleep 1
  xdotool type --delay 40 "password"; xdotool key Return
  esperar_texto "$v" "Apple ID Verification Code" 15
  sleep 2
  captura codigo
  xdotool type --delay 40 "123456"; xdotool key Return

  # Con el código la hoja se cierra; de vuelta en la cuadrícula (Show All, ⌘L), el aviso y la insignia ya no están.
  local arbol=""
  for _ in $(seq 30); do
    arbol="$(python3 "$atspi" --pid "$pid" --volcar 2>/dev/null)"
    grep -q "Apple ID Verification Code" <<<"$arbol" || break
    sleep 0.5
  done
  ! grep -q "Apple ID Verification Code" <<<"$arbol" || falla "la hoja del código sigue abierta"
  teclas ctrl+l
  esperar_texto "$v" "Software Update" 10
  for _ in $(seq 20); do
    arbol="$(python3 "$atspi" --pid "$pid" --volcar 2>/dev/null)"
    grep -q "Update Apple ID Settings" <<<"$arbol" || break
    sleep 0.5
  done
  ! grep -q "Update Apple ID Settings" <<<"$arbol" || falla "el aviso sigue después de renovar"
  sleep 1
  captura renovada
  n="$(rojos "$PRUEBAS_RES/$PRUEBAS_CASO-renovada.png")"
  paso "píxeles de la insignia después: $n"
  [ "$n" -lt 5 ] || falla "la insignia sigue después de renovar ($n píxeles)"

  grep -qx "Renovar prueba@example.com" "$APPLEID_REGISTRO" || falla "no llamó a Renovar con el Apple ID guardado: $(cat "$APPLEID_REGISTRO")"
  grep -qx "EnviarCodigo" "$APPLEID_REGISTRO" || falla "no llamó a EnviarCodigo"
  ! grep -q "IniciarSesion" "$APPLEID_REGISTRO" || falla "renovar no es un Sign In nuevo"
  ! grep -q "password\|123456\|mala" "$APPLEID_REGISTRO" || falla "un secreto quedó en el registro"
}
