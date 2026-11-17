#!/usr/bin/env bash
# install-sapos/calamares/guiones/drivers-mac.sh ROOT [--simular] — los drivers que ESTA máquina necesita, y nada
# más (José, 11-11-2026: «estos solo se instalan los necesarios»). Del pool de la ISO, sin internet.
#
#   BCM4322 y BCM4331       b43 con los arreglos de sapOS (sapos-b43-dkms) y su firmware: AirDrop junto al Wi-Fi
#   (14e4:432b, 432c, 4331) (José, 16-11-2026, sabiendo que la 4322 queda en 54 Mbit/s sin 802.11n). El firmware de
#                           Broadcom: el que trae la personal en /sapos/b43-firmware, o el que baja
#                           firmware-b43-installer; sin ninguno de los dos, wl como antes.
#   otro Broadcom 14e4:43xx bcmwl-kernel-source (dkms, headers y gcc vienen en el pool de Mint). La misma regla
#                           de instalar-todo.sh, probada en la MacBook5,1 (BCM4322).
#   una Mac                 mbpfan (el abanico según la temperatura) habilitado, y applesmc y coretemp al arrancar.
#   una Mac con teclado us  los acentos con ⌥ (acentos-option.sh --raiz, sobre el keyd de sapOS).
#
# Qué equipo es lo dice /run/mint-macos/equipo.json del vivo (tipo, identificador y red, de mint-macos-equipo):
# este guion no lee /sys/class/dmi ni lspci (regla de José del 18-10-2026). Sin ese archivo no instala nada y lo
# dice. SAPOS_EQUIPO=archivo.json para probar con otro equipo; --simular dice lo que haría sin tocar nada.
SIMULAR=false; [ "${2:-}" = --simular ] && SIMULAR=true
source "$(dirname "$(readlink -f "$0")")/comun.sh"
AQUI="$(dirname "$(readlink -f "$0")")"

if [ ! -r "$EQUIPO" ]; then
  dice "⚠ no está $EQUIPO (mint-macos-equipo no corrió en el vivo): no se instala ningún driver"
  exit 0
fi
TIPO="$(equipo tipo)"; MODELO="$(equipo identificador)"
dice "equipo: ${MODELO:-?} (${TIPO:-?})"

PAQUETES=()
WIFI_B43=false
RED="$(equipo red || true)"
if [ -z "$RED" ]; then
  dice "⚠ equipo.json no trae «red» (un mint-macos-equipo viejo): el Wi-Fi Broadcom queda para después"
else
  BCM="$(grep -o '^14e4:43[0-9a-f]*' <<<"$RED" | head -1 || true)"
  case "$BCM" in
    14e4:432b|14e4:432c|14e4:4331)
      dice "Wi-Fi Broadcom $BCM: b43 con los arreglos de sapOS (sapos-b43-dkms)"
      WIFI_B43=true ;;
    14e4:43*)
      dice "Wi-Fi Broadcom $BCM: bcmwl-kernel-source"
      PAQUETES+=(bcmwl-kernel-source) ;;
  esac
fi
ES_MAC=false; [ "$TIPO" = mac ] && ES_MAC=true
if $ES_MAC; then PAQUETES+=(mbpfan); fi

if $SIMULAR; then
  dice "simular: instalaría ${PAQUETES[*]:-nada}$($WIFI_B43 && echo ' y b43 (sapos-b43-dkms, con su firmware)')$($ES_MAC && echo ', applesmc y coretemp al arrancar')"
  exit 0
fi

if [ ${#PAQUETES[@]} -gt 0 ] || $WIFI_B43; then
  medio_poner
  trap medio_quitar EXIT
fi
if $WIFI_B43; then
  # El firmware primero: sin él b43 no levanta la tarjeta, y entonces mejor wl.
  FW="$ROOT/lib/firmware/b43"
  if [ -d "$ROOT/media/cdrom/sapos/b43-firmware" ]; then
    mkdir -p "$FW" && cp -a "$ROOT/media/cdrom/sapos/b43-firmware/." "$FW/"
    dice "firmware de b43: el de la imagen ($(ls "$FW" | wc -l) archivos)"
  else
    # Lo baja de internet al configurarse (de la página de OpenWrt); sin red, falla y no deja nada.
    instalar_del_medio b43-fwcutter firmware-b43-installer || true
  fi
  if ls "$FW"/ucode16_mimo.fw >/dev/null 2>&1 && instalar_del_medio sapos-b43-dkms; then
    dice "Wi-Fi: b43 con los arreglos de sapOS, compilado para $(uname -r)"
    # Las conexiones guardadas con el nombre de la interfaz de wl (wls3…) no le sirven a b43 (wlan0): sin el nombre,
    # sirven para cualquiera (MacBook5,1, 16-11-2026: «No suitable device found» con DrackStar).
    for c in "$ROOT"/etc/NetworkManager/system-connections/*.nmconnection; do
      [ -f "$c" ] || continue
      if grep -q '^type=wifi' "$c" && grep -q '^interface-name=' "$c"; then
        sed -i '/^interface-name=/d' "$c"
        dice "Wi-Fi: «${c##*/}» ya no va atada a una interfaz (sirve con b43)"
      fi
    done
  else
    dice "⚠ b43 sin su firmware o sin sapos-b43-dkms en la imagen: wl, como antes"
    PAQUETES+=(bcmwl-kernel-source)
  fi
fi
if [ ${#PAQUETES[@]} -gt 0 ]; then
  # bcmwl se compila con dkms para el kernel del destino, que es el mismo de la ISO (uname -r).
  instalar_del_medio "${PAQUETES[@]}"
fi

if $ES_MAC; then
  printf 'applesmc\ncoretemp\n' > "$ROOT/etc/modules-load.d/sapos-mac.conf"
  dice "applesmc y coretemp al arrancar (/etc/modules-load.d/sapos-mac.conf)"
  if [ -e "$ROOT/lib/systemd/system/mbpfan.service" ] || [ -e "$ROOT/usr/lib/systemd/system/mbpfan.service" ]; then
    en_destino systemctl enable mbpfan.service >/dev/null 2>&1 && dice "el abanico: mbpfan habilitado"
  fi
  # El driver wl en vez de b43/bcma/ssb, que se cargan antes si nadie los aparta (bcmwl ya lo pone en su
  # blacklist; se dice para el registro).
  if [[ " ${PAQUETES[*]} " == *" bcmwl-kernel-source "* ]]; then
    dice "Wi-Fi: el driver wl, compilado para $(uname -r)"
  fi
  DISTRIBUCION="$(. "$ROOT/etc/default/keyboard" 2>/dev/null; echo "${XKBLAYOUT:-}")"
  if [[ "$DISTRIBUCION" == us* ]]; then
    bash "$AQUI/acentos-option.sh" --raiz "$ROOT" | sed 's/^/sapos: /'
  else
    dice "teclado ${DISTRIBUCION:-?}: los acentos se quedan como vienen"
  fi
fi
dice "drivers: listo"
