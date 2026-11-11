#!/usr/bin/env bash
# install-sapos/calamares/guiones/registro-al-destino.sh ROOT — el registro de la instalación (el session.log de
# Calamares, el mismo de Window ▸ Installer Log) al disco instalado: /var/log/sapos-instalacion.log, 0640 root:adm.
source "$(dirname "$(readlink -f "$0")")/comun.sh"
LOG="${XDG_CACHE_HOME:-/run/sapos-instalador}/calamares/session.log"
[ -r "$LOG" ] || LOG="/root/.cache/calamares/session.log"
[ -r "$LOG" ] || { dice "⚠ no encuentro el registro de Calamares"; exit 0; }
install -m 640 -g adm "$LOG" "$ROOT/var/log/sapos-instalacion.log" 2>/dev/null || install -m 640 "$LOG" "$ROOT/var/log/sapos-instalacion.log"
dice "el registro, en /var/log/sapos-instalacion.log del disco instalado"
