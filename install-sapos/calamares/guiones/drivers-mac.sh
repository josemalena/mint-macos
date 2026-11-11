#!/usr/bin/env bash
# install-sapos/calamares/guiones/drivers-mac.sh ROOT [--simular] — los drivers que ESTA máquina necesita, y nada
# más (José, 11-11-2026: «estos solo se instalan los necesarios»). Del pool de la ISO, sin internet.
#
#   Broadcom 14e4:43xx      bcmwl-kernel-source (dkms, headers y gcc vienen en el pool de Mint). La misma regla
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
RED="$(equipo red || true)"
if [ -z "$RED" ]; then
  dice "⚠ equipo.json no trae «red» (un mint-macos-equipo viejo): el Wi-Fi Broadcom queda para después"
elif grep -q '^14e4:43' <<<"$RED"; then
  dice "Wi-Fi Broadcom $(grep '^14e4:43' <<<"$RED" | head -1): bcmwl-kernel-source"
  PAQUETES+=(bcmwl-kernel-source)
fi
ES_MAC=false; [ "$TIPO" = mac ] && ES_MAC=true
if $ES_MAC; then PAQUETES+=(mbpfan); fi

if $SIMULAR; then
  dice "simular: instalaría ${PAQUETES[*]:-nada}$($ES_MAC && echo ', applesmc y coretemp al arrancar')"
  exit 0
fi

if [ ${#PAQUETES[@]} -gt 0 ]; then
  medio_poner
  trap medio_quitar EXIT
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
