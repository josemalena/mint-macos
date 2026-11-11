#!/bin/sh
# install-sapos/vivo/sapos-vivo.sh — en la memoria, antes de lightdm: qué sesión abre el inicio automático, según
# sapos.sesion= del arranque (imagen/grub.cfg): instalador (la de por defecto), cinnamon o xfce. Escribe en
# /etc/lightdm/lightdm.conf.d del vivo, que es la capa de casper en memoria: no pasa al disco instalado (unpackfs copia
# el squashfs). Lo corre sapos-vivo.service, que solo arranca con boot=casper.
SESION=instalador
for a in $(cat /proc/cmdline); do
  case "$a" in sapos.sesion=*) SESION="${a#sapos.sesion=}" ;; esac
done
case "$SESION" in
  cinnamon) S=cinnamon ;;
  xfce) S=xfce ;;
  *) S=sapos-instalador ;;
esac
mkdir -p /etc/lightdm/lightdm.conf.d
printf '[Seat:*]\nautologin-session=%s\nuser-session=%s\n' "$S" "$S" > /etc/lightdm/lightdm.conf.d/90-sapos-vivo.conf
