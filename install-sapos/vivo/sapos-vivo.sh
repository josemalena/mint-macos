#!/bin/sh
# install-sapos/vivo/sapos-vivo.sh — en la memoria, antes de lightdm: qué sesión abre el inicio automático, según
# sapos.sesion= del arranque (imagen/grub.cfg): instalador (la de por defecto), cinnamon o xfce. Escribe en
# /etc/lightdm/lightdm.conf.d del vivo, que es la capa de casper en memoria: no pasa al disco instalado (unpackfs copia
# el squashfs). Lo corre sapos-vivo.service, que solo arranca con boot=casper.
SESION=instalador
USUARIO=mint
for a in $(cat /proc/cmdline); do
  case "$a" in sapos.sesion=*) SESION="${a#sapos.sesion=}" ;; username=*) USUARIO="${a#username=}" ;; esac
done
# El usuario del vivo en el grupo users, como las personas de un sapOS instalado: así lee /run/mint-macos/equipo.json
# (0640 root:users), que dice si es una Mac (el teclado de la Mac en el instalador, vivo/sesion-instalador.sh).
id "$USUARIO" >/dev/null 2>&1 && usermod -aG users "$USUARIO" 2>/dev/null || true
case "$SESION" in
  cinnamon) S=cinnamon ;;
  xfce) S=xfce ;;
  *) S=sapos-instalador ;;
esac
mkdir -p /etc/lightdm/lightdm.conf.d
printf '[Seat:*]\nautologin-session=%s\nuser-session=%s\n' "$S" "$S" > /etc/lightdm/lightdm.conf.d/90-sapos-vivo.conf
