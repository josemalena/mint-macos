#!/usr/bin/env bash
# install-sapos/instalar-todo.sh — sapOS en una Mac, de un solo paso (José, 10-11-2026).
#
# Se corre UNA vez, después de instalar Linux Mint desde la memoria «Install sapOS», como el
# usuario (no con sudo), desde la carpeta del paquete en la memoria:
#
#   cd /media/$USER/Ventoy/mint-macos-paquete && ./instalar-todo.sh
#
# La clave se pide una sola vez. Los pasos:
#   1. Los drivers de la Mac, si es una (en la MacBook5,1: el Wi-Fi Broadcom BCM4322):
#      - el Wi-Fi (bcmwl-kernel-source) y lm-sensors, del ISO que está en la misma memoria, sin
#        internet;
#      - el abanico: mbpfan (viene en drivers/), con applesmc y coretemp al arrancar.
#      El video de la 9400M lo maneja nouveau, que ya viene: el driver de NVIDIA (340) no existe
#      para los kernels de ahora.
#   2. Internet: si no hay, ofrece conectar el Wi-Fi ahí mismo (nmcli pide la clave de la red).
#   3. El repo de apt de la casa (apt-cliente.sh): si contesta, Fynder, el Dock, la pantalla de
#      inicio, keyd y los programas de mint-macos vienen de ahí y se actualizan con
#      «sudo apt update && sudo apt upgrade»; si no, van del paquete, como siempre.
#   4. mint-macos: instalar-aqui.sh (el tema, Fynder, el Dock, la pantalla de inicio…).
#   5. Los acentos con ⌥ si el teclado es en inglés (macbook/acentos-option.sh).
#   6. El arranque y el apagado sin texto (silencio.sh), y el ícono y el nombre del disco
#      (icono-disco.sh, «sapOS»).
#
# Se puede volver a correr: lo que ya está se salta. Si una corrida anterior dejó dpkg a medias (se cortó, o
# se corrió con sudo y se paró en «córrelo como tu usuario»), primero la termina con «dpkg --configure -a». Todo queda en
# ~/.cache/mint-macos/instalar-todo-<fecha>.log; si algo falla, dice en qué paso y con qué comando.
#   SAPOS_NOMBRE="Macintosh HD" ./instalar-todo.sh   otro nombre debajo del ícono
#   ISO=/ruta/linuxmint.iso ./instalar-todo.sh       el ISO, si no está en la memoria
set -eEuo pipefail

PAQ="$(cd "$(dirname "$0")" && pwd)"
REPO="$HOME/mint-macos"
NOMBRE="${SAPOS_NOMBRE:-sapOS}"
LOG="$HOME/.cache/mint-macos/instalar-todo-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

PASO="inicio"
paso() { PASO="$*"; printf '\n■ %s\n' "$*"; }
fallo() { printf '\n✗ Falló «%s», línea %s: %s\n  El registro completo: %s\n' "$PASO" "$1" "$2" "$LOG"; }
trap 'fallo "$LINENO" "$BASH_COMMAND"' ERR

[ "$(id -u)" != 0 ] || { echo "✗ córrelo como tu usuario, sin sudo: ./instalar-todo.sh"; exit 1; }
[ -x "$PAQ/instalar-aqui.sh" ] || { echo "✗ no está instalar-aqui.sh al lado: córrelo desde la carpeta del paquete"; exit 1; }

echo "sapOS: instalación completa ($(date '+%d-%m-%Y %I:%M %p'))"
sudo -v
( while kill -0 $$ 2>/dev/null; do sudo -n -v 2>/dev/null; sleep 50; done ) &

# ── 0. Una instalación a medias ───────────────────────────────────────────────
# Si dpkg quedó interrumpido, el primer apt-get falla con «dpkg was interrupted, you must manually run
# 'sudo dpkg --configure -a'» (la MacBook5,1, 11-11-2026). Se termina aquí, antes de tocar nada.
dpkg_a_medias() { [ -n "$(dpkg --audit 2>/dev/null)" ] || [ -n "$(ls -A /var/lib/dpkg/updates 2>/dev/null)" ]; }
# El candado de dpkg lo tiene otro (el Update Manager, una actualización automática): se espera, diciéndolo una vez.
esperar_candado() {
  local dicho=0
  while sudo fuser /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock >/dev/null 2>&1; do
    [ "$dicho" = 1 ] || { echo "  otro programa está instalando (¿el Update Manager?): espero a que termine…"; dicho=1; }
    sleep 5
  done
}
if dpkg_a_medias; then
  paso "0. Una instalación que había quedado a medias"
  esperar_candado
  sudo DEBIAN_FRONTEND=noninteractive dpkg --configure -a
  echo "  se terminó una instalación que había quedado a medias"
fi
# Lo que la corrida cortada dejó en «reinst-required» (la tercera letra de db:Status-Abbrev es R): apt no instala
# nada más hasta reponerlo, y la fuente del ISO del paso 1 no lo trae (yelp, MacBook5,1, 11-11-2026). Se repone
# de las fuentes normales, con internet, con «apt-get -f install»: «--reinstall yelp» no basta cuando la corrida
# dejó dos versiones distintas (yelp pedía libyelp0 .2 y había .1); -f sube las dos.
hay_internet() { curl -sfI --max-time 6 https://github.com >/dev/null 2>&1; }
mapfile -t REPONER < <(dpkg-query -W -f='${db:Status-Abbrev}|${Package}\n' 2>/dev/null | awk -F'|' 'substr($1, 3, 1) == "R" { print $2 }')
if [ ${#REPONER[@]} -gt 0 ]; then
  paso "0. Paquetes que quedaron dañados: ${REPONER[*]}"
  until hay_internet; do
    read -r -p "  para reponerlos hace falta internet: conecta el cable de red y pulsa Enter " _ </dev/tty
  done
  esperar_candado
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get -f install -y
  echo "  repuestos: ${REPONER[*]}"
fi

# ── 1. Los drivers de la Mac ──────────────────────────────────────────────────
MODELO="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo desconocido)"
paso "1. Los drivers ($MODELO)"
ES_MAC=0; case "$MODELO" in MacBook*|iMac*|Macmini*|MacPro*) ES_MAC=1 ;; esac
BROADCOM=0
if grep -qiE 'network controller.*\[14e4:43' <<<"$(lspci -nn 2>/dev/null || true)"; then BROADCOM=1; fi

FALTAN=()
if [ "$BROADCOM" = 1 ] && ! dpkg -s bcmwl-kernel-source >/dev/null 2>&1; then FALTAN+=(bcmwl-kernel-source); fi
if [ "$ES_MAC" = 1 ] && ! dpkg -s lm-sensors >/dev/null 2>&1; then FALTAN+=(lm-sensors); fi

# Con internet, de las fuentes normales: en cuanto la máquina vio un «apt-get update», el ISO queda desfasado y su
# bcmwl-kernel-source pide un broadcom-sta-dkms más viejo que el que apt escoge («held broken packages», MacBook5,1,
# 11-11-2026). El ISO es solo para cuando no hay internet.
DE_INTERNET=0
if [ ${#FALTAN[@]} -gt 0 ] && hay_internet; then
  DE_INTERNET=1
  if [[ " ${FALTAN[*]} " == *" bcmwl-kernel-source "* ]] && ! dpkg -s "linux-headers-$(uname -r)" >/dev/null 2>&1; then
    FALTAN+=("linux-headers-$(uname -r)")
  fi
  echo "  de internet: ${FALTAN[*]}"
  esperar_candado
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${FALTAN[@]}"
  FALTAN=()
fi
if [ ${#FALTAN[@]} -gt 0 ]; then
  if [[ " ${FALTAN[*]} " == *" bcmwl-kernel-source "* ]] && ! dpkg -s "linux-headers-$(uname -r)" >/dev/null 2>&1; then
    # Sin los headers no se compila el driver: se sigue sin Wi-Fi y el paso 2 pide el cable.
    echo "  ⚠ faltan los headers del kernel (linux-headers-$(uname -r)): el Wi-Fi queda para después."
    echo "    Con internet por cable: sudo apt install linux-headers-$(uname -r), y vuelve a correr esto."
    SIN_WL=(); for p in "${FALTAN[@]}"; do [ "$p" = bcmwl-kernel-source ] || SIN_WL+=("$p"); done
    FALTAN=("${SIN_WL[@]}")
  fi
fi
if [ ${#FALTAN[@]} -gt 0 ]; then
  # El ISO de Mint trae un repositorio (pool y dists) con estos paquetes: se usa sin internet.
  if [ -z "${ISO:-}" ]; then
    ISO="$(ls "$PAQ"/../linuxmint-*.iso /media/"$USER"/*/linuxmint-*.iso 2>/dev/null | head -1 || true)"
  fi
  [ -f "${ISO:-}" ] || { echo "✗ no encuentro el ISO de Linux Mint en la memoria (ISO=/ruta/…iso)"; exit 1; }
  echo "  del ISO: $(basename "$ISO") → ${FALTAN[*]}"
  MNT=/mnt/sapos-iso; LISTA=/etc/apt/sources.list.d/sapos-iso.list
  sudo mkdir -p "$MNT"
  mountpoint -q "$MNT" || sudo mount -o loop,ro "$ISO" "$MNT"
  quitar_iso() { sudo rm -f "$LISTA"; sudo umount "$MNT" 2>/dev/null || true; }
  trap quitar_iso EXIT
  CODENAME="$(. /etc/os-release && echo "$UBUNTU_CODENAME")"
  echo "deb [trusted=yes] file:$MNT $CODENAME main contrib" | sudo tee "$LISTA" >/dev/null
  # Solo esta fuente: sin internet, las otras fallarían y dejarían candidatos que no se pueden bajar.
  SOLO_ISO=(-o "Dir::Etc::sourcelist=$LISTA" -o "Dir::Etc::sourceparts=-" -o "APT::Get::List-Cleanup=0")
  sudo apt-get "${SOLO_ISO[@]}" update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get "${SOLO_ISO[@]}" install -y "${FALTAN[@]}"
  quitar_iso; trap - EXIT
elif [ "$DE_INTERNET" = 0 ]; then
  echo "  el Wi-Fi y los sensores: ya estaban (o no hacen falta)"
fi

if [ "$BROADCOM" = 1 ] && ! grep -q '^wl ' <<<"$(lsmod)"; then
  sudo modprobe -r b43 bcma ssb 2>/dev/null || true
  sudo modprobe wl && echo "  Wi-Fi: el driver wl ya está cargado"
fi

if [ "$ES_MAC" = 1 ]; then
  if ! dpkg -s mbpfan >/dev/null 2>&1; then
    DEB="$(ls "$PAQ"/drivers/mbpfan_*.deb 2>/dev/null | head -1 || true)"
    if [ -n "$DEB" ]; then sudo apt-get install -y "$DEB"; else echo "  ⚠ no está drivers/mbpfan_*.deb: el abanico se instala en el paso 3 si hay internet"; fi
  fi
  printf 'applesmc\ncoretemp\n' | sudo tee /etc/modules-load.d/sapos-mac.conf >/dev/null
  sudo modprobe applesmc 2>/dev/null || true; sudo modprobe coretemp 2>/dev/null || true
  if dpkg -s mbpfan >/dev/null 2>&1; then sudo systemctl enable --now mbpfan >/dev/null 2>&1 && echo "  el abanico: mbpfan lo regula según la temperatura"; fi
fi

# ── 2. Internet ───────────────────────────────────────────────────────────────
paso "2. Internet"
until hay_internet; do
  echo "  no hay internet. Redes Wi-Fi que se ven:"
  nmcli -t -f SSID,SIGNAL device wifi list --rescan yes 2>/dev/null | awk -F: '$1 != "" {printf "    %-32s %s%%\n", $1, $2}' | sort -u | head -15
  read -r -p "  Escribe el nombre de la red (o Enter si ya conectaste por cable): " RED </dev/tty
  if [ -n "$RED" ]; then nmcli --ask device wifi connect "$RED" </dev/tty || true; fi
  sleep 3
done
echo "  conectada"
if [ "$ES_MAC" = 1 ] && ! dpkg -s mbpfan >/dev/null 2>&1; then
  sudo apt-get install -y mbpfan && sudo systemctl enable --now mbpfan
fi

# ── 3. El repo de apt de la casa ──────────────────────────────────────────────
paso "3. El repo de apt de la casa (apt.koralis.internal)"
# Con sapos de apt, requisitos.sh y login/instalar.sh no copian encima lo del paquete.
if [ -x "$PAQ/apt-cliente.sh" ] && sudo "$PAQ/apt-cliente.sh"; then
  echo "  Fynder, el Dock, keyd y los demás vienen de apt: se actualizan con  sudo apt update && sudo apt upgrade"
else
  echo "  sin el repo de apt: van del paquete de la memoria, como siempre"
fi

# ── 4. mint-macos ─────────────────────────────────────────────────────────────
paso "4. mint-macos (instalar-aqui.sh; tiene su propio registro)"
( cd "$PAQ" && ./instalar-aqui.sh )

# ── 5. El teclado ─────────────────────────────────────────────────────────────
paso "5. El teclado"
DISTRIBUCION="$(localectl status 2>/dev/null | awk -F': *' '/X11 Layout/ {print $2}')"
if [ "$ES_MAC" = 1 ] && [[ "${DISTRIBUCION:-}" == us* ]]; then
  # Un fallo aquí no deja sin hacer el paso 6: se avisa y se sigue.
  bash "$REPO/install-sapos/macbook/acentos-option.sh" \
    || echo "  ⚠ los acentos con ⌥ no quedaron puestos (el registro dice por qué): sigo con el paso 6"
else
  echo "  el teclado no es en inglés (${DISTRIBUCION:-?}): los acentos se quedan como vienen"
fi

# ── 6. El arranque, el apagado y el disco ─────────────────────────────────────
paso "6. Arranque sin texto, el fondo al apagar, y el ícono y el nombre del disco"
sudo "$REPO/tema/arranque/silencio.sh"
IMAGEN="$PAQ/icono-disco.png"
mkdir -p "$HOME/.local/share/mint-macos/arranque"
[ ! -f "$IMAGEN" ] || cp "$IMAGEN" "$HOME/.local/share/mint-macos/arranque/icono-disco.png"
sudo "$REPO/install-sapos/icono-disco.sh" --etiqueta "$NOMBRE"

paso "Listo"
echo "  Reinicia para verlo todo: la manzana sin texto, y con ⌥ al encender, el disco «$NOMBRE»."
echo "  El registro: $LOG"
read -r -p "  ¿Reiniciar ahora? [s/N] " R </dev/tty || true
case "${R:-}" in s|S|si|sí|Sí) systemctl reboot ;; esac
