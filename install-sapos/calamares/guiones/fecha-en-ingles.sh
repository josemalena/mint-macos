#!/usr/bin/env bash
# install-sapos/calamares/guiones/fecha-en-ingles.sh ROOT — solo en la imagen personal: la fecha y la hora del sistema
# en inglés (LC_TIME=en_US.UTF-8), como en la Mac de José. Lo demás de la región (números, moneda, papel, medidas) se
# queda como lo dejó localecfg (es_DO con Santo Domingo). Decisión de José del 16-11-2026; en la MacBook5,1 lo puso Infra.
# Va después de localecfg. La imagen pública no lo toca: ahí manda la región que se escoja al instalar.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
grep -qx 'imagen=personal' /etc/mint-macos/imagen 2>/dev/null || { dice "fecha: como la región (no es la imagen personal)"; exit 0; }
L="$ROOT/etc/default/locale"
[ -f "$L" ] || falla "no está /etc/default/locale en el disco instalado (¿no corrió localecfg?)"
if grep -q '^LC_TIME=' "$L"; then sed -i 's/^LC_TIME=.*/LC_TIME=en_US.UTF-8/' "$L"; else echo 'LC_TIME=en_US.UTF-8' >> "$L"; fi
# Que en_US.UTF-8 exista en el disco instalado (localecfg genera solo los que escogió).
G="$ROOT/etc/locale.gen"
if ! grep -qx 'en_US.UTF-8 UTF-8' "$G" 2>/dev/null; then
  sed -i 's/^# *en_US.UTF-8 UTF-8$/en_US.UTF-8 UTF-8/' "$G" 2>/dev/null || true
  grep -qx 'en_US.UTF-8 UTF-8' "$G" 2>/dev/null || echo 'en_US.UTF-8 UTF-8' >> "$G"
  en_destino locale-gen >/dev/null || falla "locale-gen en el disco instalado"
fi
dice "la fecha y la hora en inglés (LC_TIME=en_US.UTF-8)"
