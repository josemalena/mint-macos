#!/usr/bin/env bash
# tema/arranque/sapos-arranque.sh RAIZ [--quitar] — el arranque de sapOS sin texto, sin franjas y con Plymouth desde el primer
# segundo: lo que Infra y Arranque dejaron andando en la MacBook5,1 (11/12-11-2026; la entrega en
# Data/mint-macos-arranque-efi/entrega/maquina, con su SHA256SUMS), escrito para cualquier Mac o PC. Escribe los
# archivos debajo de RAIZ y nada más: quien lo llama corre update-initramfs (y el cargador toma la línea del kernel).
#   silencio.sh                  RAIZ vacía, en una máquina instalada a mano (instalar-todo.sh, paso 6)
#   tema/arranque/instalar-sistema.sh
#                                RAIZ de armar-debs.sh, para mint-macos-escritorio (la ISO)
#
#   /etc/default/grub.d/95-sapos-video.cfg
#       en /bin/sh (grub-mkconfig lo lee con sh: nada de bash). Al correr update-grub saca la salida y el modo de
#       pantalla: (1) de /sys/class/drm, la primera salida conectada y su primer modo; (2) sin KMS (el vivo va con
#       nomodeset), de la tabla de modelos por equipo.json; (3) si nada, solo gfxpayload=keep. Con eso, una sola
#       resolución desde GRUB hasta el escritorio (las franjas eran el framebuffer leído con otro ancho de línea en cada
#       cambio de modo). La línea del kernel es la que probó Arranque.
#   /etc/initramfs-tools/conf.d/zz-sapos-dep.conf
#       MODULES=dep: el initramfs a la medida de la máquina (en la MacBook5,1, de 196 a 132 MB; con el hook, 24 MB). El
#       firmware de la Mac lo lee completo de un disco lento antes del kernel.
#   /etc/initramfs-tools/hooks/zz-sapos-sin-firmware-gsp
#       fuera /usr/lib/firmware/nvidia (el GSP de las RTX, 103 MB), salvo que haya una NVIDIA que lo use.
#   /etc/initramfs-tools/scripts/init-top/00-sapos-nouveau-temprano, 01-sapos-plymouth-temprano
#   /etc/initramfs-tools/scripts/init-premount/plymouth
#       nouveau lo primero y Plymouth sin esperar el «udevadm settle» del disco; el de init-premount se sale si ya
#       corre. Todo con exit 0: si algo falla, sigue el flujo de siempre.
#   /etc/lightdm/lightdm.conf.d/91-sapos-sin-parpadeo.conf, /usr/local/lib/mint-macos/{pintar-arranque,limpiar-raiz}.sh
#       X sin fondo propio (se queda la última imagen de Plymouth hasta que el greeter funde desde ella) y el puntero en
#       (10,10) solo en el primer X del arranque; al entrar, la raíz con el fondo del usuario (o el gris de la Mac). arranque-continuacion.png (la genera
#       Arranque en la máquina: lleva la manzana de Apple y no va al repo) es solo el respaldo del fundido del greeter.
#   /etc/systemd/system/plymouth-quit.service.d/sapos-retain-splash.conf   Plymouth deja su imagen al irse
#   /etc/systemd/system/sapos-sin-wall.service      sin «The system will reboot now!» en la consola (logind)
#   /etc/sysctl.d/90-sapos-consola.conf             kernel.printk 3 4 1 3 (Mint lo sube con 10-console-messages.conf)
#   /etc/systemd/system/dmesg.service.d/90-sapos-sin-journal.conf
#       /var/log/dmesg del búfer del kernel, no de «journalctl --boot 0» (leía todo el journal: 24 s de disco)
#   /etc/systemd/system/fwupd-refresh.timer.d/90-sapos-no-al-arrancar.conf   fwupd no se pone al día al arrancar
#   /etc/systemd/system/lightdm.service.d/90-sapos-consola-de-plymouth.conf
#       lightdm (minimum-vt=1 en 91-sapos-sin-parpadeo.conf) corre en VT1, donde está Plymouth, y se queda con su
#       última imagen: sin negro ni salto de la barra. getty@tty1 no corre con el login gráfico; Ctrl+Alt+F2 da consola.
#   /etc/systemd/system/sapos-apagado-sin-texto.service, /usr/local/lib/mint-macos/consola-en-negro.sh
#       al apagar o reiniciar, la paleta de la consola en negro justo antes de que pare lightdm: ni el texto de systemd
#       ni «Broadcast message» entre X y Plymouth (que pinta negro y, si tarda más de 2 s, el spinner).
#   /etc/systemd/user/{pipewire,pipewire-pulse}.{service,socket}.d, wireplumber.service.d: 90-sapos-sin-greeter.conf
#       el audio no arranca en la sesión del greeter (ConditionUser=!lightdm): el login no suena, como la Mac, y llega
#       ~2.5 s antes en la MacBook5,1 (de X al greeter: 8.8 s contra 12.1).
#
# El rescate: sin GRUB (José, 12-11-2026), el cargador de Arranque (tema/arranque/cargador): Shift sostenida al encender
# da la consola de rescate, y con 4 arranques fallidos seguidos entra solo; el kernel anterior queda de respaldo.
# install-sapos/DISENO-INSTALADOR.md.
set -euo pipefail
RAIZ="${1-}"

ARCHIVOS=(/etc/default/grub.d/95-sapos-video.cfg /etc/initramfs-tools/conf.d/zz-sapos-dep.conf
  /etc/initramfs-tools/hooks/zz-sapos-sin-firmware-gsp /etc/initramfs-tools/scripts/init-top/00-sapos-nouveau-temprano
  /etc/initramfs-tools/scripts/init-top/01-sapos-plymouth-temprano /etc/initramfs-tools/scripts/init-premount/plymouth
  /etc/lightdm/lightdm.conf.d/91-sapos-sin-parpadeo.conf /usr/local/lib/mint-macos/pintar-arranque.sh
  /usr/local/lib/mint-macos/limpiar-raiz.sh /etc/systemd/system/plymouth-quit.service.d/sapos-retain-splash.conf
  /etc/systemd/system/multi-user.target.wants/sapos-sin-wall.service /etc/systemd/system/sapos-sin-wall.service
  /etc/sysctl.d/90-sapos-consola.conf /etc/systemd/system/sapos-initramfs-a-medida.service
  /etc/systemd/system/multi-user.target.wants/sapos-initramfs-a-medida.service
  /usr/local/lib/mint-macos/afinar-servicios.sh /etc/systemd/system/sapos-afinar-servicios.service
  /etc/systemd/system/multi-user.target.wants/sapos-afinar-servicios.service
  /etc/systemd/system/{avahi-daemon,blueman-mechanism,bluetooth,fwupd,iio-sensor-proxy,power-profiles-daemon,udisks2}.service.d/90-sapos-ceder-disco.conf
  /etc/systemd/system/dmesg.service.d/90-sapos-sin-journal.conf /etc/systemd/system/fwupd-refresh.timer.d/90-sapos-no-al-arrancar.conf
  /etc/systemd/system/lightdm.service.d/90-sapos-consola-de-plymouth.conf
  /etc/systemd/system/getty@tty1.service.d/90-sapos-esperar-login.conf
  /usr/local/lib/mint-macos/consola-en-negro.sh /etc/systemd/system/sapos-apagado-sin-texto.service
  /etc/systemd/system/multi-user.target.wants/sapos-apagado-sin-texto.service
  /etc/systemd/user/{pipewire,pipewire-pulse}.{service,socket}.d/90-sapos-sin-greeter.conf
  /etc/systemd/user/wireplumber.service.d/90-sapos-sin-greeter.conf)
if [ "${2:-}" = --quitar ]; then
  for f in "${ARCHIVOS[@]}"; do rm -f "$RAIZ$f"; done
  for d in plymouth-quit avahi-daemon blueman-mechanism bluetooth fwupd iio-sensor-proxy power-profiles-daemon udisks2 dmesg getty@tty1 lightdm; do
    rmdir "$RAIZ/etc/systemd/system/$d.service.d" 2>/dev/null || true
  done
  rmdir "$RAIZ/etc/systemd/system/fwupd-refresh.timer.d" 2>/dev/null || true
  for d in pipewire.service pipewire.socket pipewire-pulse.service pipewire-pulse.socket wireplumber.service; do
    rmdir "$RAIZ/etc/systemd/user/$d.d" 2>/dev/null || true
  done
  echo "  sin el arranque de sapOS en ${RAIZ:-/} (falta update-initramfs -u)"
  exit 0
fi

poner() { # ruta modo: el contenido por la entrada
  install -d "$RAIZ$(dirname "$1")"
  cat > "$RAIZ$1"
  chmod "$2" "$RAIZ$1"
}

poner /etc/default/grub.d/95-sapos-video.cfg 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): una sola resolución nativa desde GRUB hasta el escritorio, y el arranque
# sin texto. grub-mkconfig lee esto con /bin/sh: nada de bash. Para quitarlo: borrar este archivo y update-grub.
GRUB_GFXPAYLOAD_LINUX=keep
_sapos_salida=
_sapos_modo=
_sapos_hz=
# (1) Con KMS: la primera salida conectada y su primer modo (el nativo). La pantalla de la laptop (eDP, LVDS, DSI)
# gana sobre una externa.
for _sapos_c in /sys/class/drm/card*-eDP-* /sys/class/drm/card*-LVDS-* /sys/class/drm/card*-DSI-* /sys/class/drm/card*-*; do
  [ "$(cat "$_sapos_c/status" 2>/dev/null)" = connected ] || continue
  _sapos_modo="$(head -n 1 "$_sapos_c/modes" 2>/dev/null)"
  [ -n "$_sapos_modo" ] || continue
  _sapos_salida="${_sapos_c##*/}"
  _sapos_salida="${_sapos_salida#card*-}"
  break
done
# (2) Sin KMS (el vivo con nomodeset): la tabla de modelos, por el identificador de equipo.json.
if [ -z "$_sapos_modo" ] && [ -r /run/mint-macos/equipo.json ]; then
  case "$(sed -n 's/.*"identificador": *"\([^"]*\)".*/\1/p' /run/mint-macos/equipo.json | head -n 1)" in
    MacBook5,1) _sapos_salida=LVDS-1 _sapos_modo=1280x800 _sapos_hz=@60 ;;
  esac
fi
if [ -n "$_sapos_modo" ]; then
  GRUB_GFXMODE="${_sapos_modo}x32,${_sapos_modo},auto"
fi
# La línea del kernel (la que probó Arranque en la MacBook5,1): lo que ya traiga, sin su show_status ni su video=, y
# lo de sapOS. loglevel=3 ya esconde los KERN_ERR (como el msvld de nouveau); todo queda en journalctl.
_sapos_linea=
for _sapos_p in $GRUB_CMDLINE_LINUX_DEFAULT; do
  case "$_sapos_p" in systemd.show_status=*|video=*) ;; *) _sapos_linea="$_sapos_linea $_sapos_p" ;; esac
done
for _sapos_p in quiet splash loglevel=3 rd.udev.log_level=3 systemd.show_status=false vt.global_cursor_default=0 \
                fbcon=nodefer vt.handoff=7 plymouth.use-simpledrm; do
  case " $_sapos_linea " in *" $_sapos_p "*) ;; *) _sapos_linea="$_sapos_linea $_sapos_p" ;; esac
done
[ -z "$_sapos_modo" ] || [ -z "$_sapos_salida" ] || _sapos_linea="$_sapos_linea video=$_sapos_salida:$_sapos_modo$_sapos_hz"
GRUB_CMDLINE_LINUX_DEFAULT="${_sapos_linea# }"
unset _sapos_salida _sapos_modo _sapos_hz _sapos_c _sapos_p _sapos_linea
EOF

poner /etc/initramfs-tools/conf.d/zz-sapos-dep.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): el initramfs a la medida de esta máquina. Para volver a «most»: borrar este
# archivo y update-initramfs -u.
# Solo en la máquina de verdad: en un chroot (el armado de la ISO, Calamares) «dep» no sabe qué hardware hay y
# update-initramfs puede fallar. Ahí queda «most», y sapos-initramfs-a-medida.service lo rehace en el primer arranque.
if [ "$(stat -c %d:%i / 2>/dev/null)" = "$(stat -c %d:%i /proc/1/root/. 2>/dev/null)" ]; then
  MODULES=dep
fi
EOF

poner /etc/systemd/system/sapos-initramfs-a-medida.service 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): una vez, en el primer arranque de verdad, el initramfs a la medida de la
# máquina (MODULES=dep y sin el firmware GSP). El instalador lo arma en un chroot, donde queda «most». Corre en
# segundo plano, con la menor prioridad; se nota desde el arranque siguiente.
[Unit]
Description=sapOS: el initramfs a la medida de esta máquina (una vez)
ConditionPathExists=!/var/lib/sapos/initramfs-a-medida
After=multi-user.target
[Service]
Type=oneshot
Nice=19
IOSchedulingClass=idle
ExecStart=/usr/sbin/update-initramfs -u
ExecStartPost=/bin/sh -c 'mkdir -p /var/lib/sapos && touch /var/lib/sapos/initramfs-a-medida'
[Install]
WantedBy=multi-user.target
EOF
install -d "$RAIZ/etc/systemd/system/multi-user.target.wants"
ln -sfn /etc/systemd/system/sapos-initramfs-a-medida.service \
  "$RAIZ/etc/systemd/system/multi-user.target.wants/sapos-initramfs-a-medida.service"

poner /etc/initramfs-tools/hooks/zz-sapos-sin-firmware-gsp 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): sin el firmware GSP de las NVIDIA nuevas (RTX: /nvidia, 103 MB sin
# comprimir), que nouveau arrastra por su lista de firmware, salvo que haya una NVIDIA que lo use (Turing en adelante:
# device id 0x1e00 o mayor). La 9400M de la MacBook5,1 (NVAC) y las NVIDIA de las Mac no usan nada de ahí.
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
for d in /sys/bus/pci/devices/*; do
  [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] || continue
  case "$(cat "$d/class" 2>/dev/null)" in 0x03*) ;; *) continue ;; esac
  id="$(cat "$d/device" 2>/dev/null)"
  [ -n "$id" ] && [ $((id)) -ge $((0x1e00)) ] && exit 0
done
rm -rf "${DESTDIR}/usr/lib/firmware/nvidia" "${DESTDIR}/lib/firmware/nvidia"
exit 0
EOF

poner /etc/initramfs-tools/scripts/init-top/00-sapos-nouveau-temprano 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): nouveau lo primero de todo, sin esperar a udev. El cursor que deja el
# firmware de la Mac dura hasta que nouveau reinicia la pantalla (~4.4 s con udev). Sin una NVIDIA no hace nada.
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
modprobe -q nouveau 2>/dev/null || true
exit 0
EOF

poner /etc/initramfs-tools/scripts/init-top/01-sapos-plymouth-temprano 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): Plymouth aquí, sin esperar el «udevadm settle» de todos los dispositivos (un
# disco lento tarda). udev solo para el DRM, y plymouthd ya. Si algo falla, no pasa nada: el de init-premount sigue.
PREREQ="00-sapos-nouveau-temprano"
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
for a in $(cat /proc/cmdline); do case "$a" in splash*) S=1 ;; nosplash*|plymouth.enable=0) S=0 ;; esac; done
[ "${S:-0}" = 1 ] || exit 0
[ -x /usr/sbin/plymouthd ] || exit 0
[ -w /sys/kernel/uevent_helper ] && echo > /sys/kernel/uevent_helper
/usr/lib/systemd/systemd-udevd --daemon --resolve-names=never 2>/dev/null || true
udevadm trigger --type=devices --action=add --subsystem-match=drm 2>/dev/null || true
udevadm settle --timeout=3 2>/dev/null || true
mkdir -m 0755 /run/plymouth 2>/dev/null || true
/usr/sbin/plymouthd --mode=boot --attach-to-session --pid-file=/run/plymouth/pid 2>/dev/null || true
/usr/bin/plymouth --show-splash 2>/dev/null || true
exit 0
EOF

poner /etc/initramfs-tools/scripts/init-premount/plymouth 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): el de Ubuntu (/usr/share/initramfs-tools/scripts/init-premount/plymouth),
# que este tapa, con una salida temprana si Plymouth ya arrancó en init-top.
OPTION=FRAMEBUFFER
PREREQ="udev"
prereqs() { echo "${PREREQ}"; }
case ${1} in prereqs) prereqs; exit 0 ;; esac
[ -e /run/plymouth/pid ] && exit 0
SPLASH="false"
for ARGUMENT in $(cat /proc/cmdline); do
	case "${ARGUMENT}" in splash*) SPLASH="true" ;; nosplash*|plymouth.enable=0) SPLASH="false" ;; esac
done
if [ "${SPLASH}" = "true" ]; then
	mkdir -m 0755 /run/plymouth
	/usr/sbin/plymouthd --mode=boot --attach-to-session --pid-file=/run/plymouth/pid
	/usr/bin/plymouth --show-splash
fi
EOF

poner /etc/lightdm/lightdm.conf.d/91-sapos-sin-parpadeo.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): sin negro entre Plymouth y el login, ni entre el login y la sesión.
# minimum-vt=1: X va en VT1, donde corre Plymouth. lightdm le dice a Plymouth que suelte la pantalla sin borrarla,
# X arranca sin fondo propio y se queda con la última imagen de Plymouth (la manzana y la barra, al píxel).
[LightDM]
minimum-vt=1

[Seat:*]
xserver-command=X -background none
display-setup-script=/usr/local/lib/mint-macos/pintar-arranque.sh
session-setup-script=/usr/local/lib/mint-macos/limpiar-raiz.sh
EOF

# Con lightdm en VT1, getty@tty1 no debe correr a la vez (lo mismo que hace GDM). Sin login gráfico (rescate), getty@tty1
# sigue igual. La consola de texto: Ctrl+Alt+F2 (logind la levanta al cambiar). Arranque, 12-11-2026: en 3 arranques de
# la MacBook5,1, VT1 todo el tiempo, la imagen de Plymouth intacta al arrancar X y Ctrl+Alt+F2 con «login:».
poner /etc/systemd/system/lightdm.service.d/90-sapos-consola-de-plymouth.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): lightdm usa VT1, la de Plymouth (minimum-vt=1); getty@tty1 no corre con él.
[Unit]
Conflicts=getty@tty1.service
After=getty@tty1.service
EOF

poner /usr/local/lib/mint-macos/pintar-arranque.sh 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): en el PRIMER X después de encender, el puntero en (10,10), arriba a la
# izquierda, como la Mac del arranque al login (video de José, 12-11-2026; nuestro Muffin no lo mueve al entrar,
# tema/muffin/0003). En los X que vienen después (cerrar sesión, cambiar de usuario) el puntero se queda donde estaba
# (José: «solo en boot»): la marca está en /run, que se vacía al apagar. La raíz no se pinta: con X en VT1 y
# -background none ya trae la última imagen de Plymouth al píxel, y el greeter funde desde ella (slick-greeter-mac).
# Antes se ponía aquí arranque-continuacion.png con «display -window root»: lightdm lo esperaba 1.5-4.9 s y podía pisar
# la raíz que deja el greeter. Ese PNG queda solo de respaldo del fundido. Nunca falla.
MARCA=/run/sapos-puntero-arranque
if [ ! -e "$MARCA" ]; then
  : > "$MARCA" 2>/dev/null
  timeout 2 /usr/bin/xdotool mousemove 10 10 >/dev/null 2>&1
fi
exit 0
EOF

poner /usr/local/lib/mint-macos/limpiar-raiz.sh 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): después de entrar (session-setup-script de lightdm, como root, antes de la
# sesión), la raíz de X con el fondo de pantalla del usuario, para que lo primero que se vea al entrar sea su fondo
# y no la imagen del arranque ni un negro (José, 12-11-2026). La ruta la deja primera-sesion.sh --sesion en
# ~/.cache/mint-macos/fondo-actual (la del fondo de la sesión anterior). Sin ella, o si no se puede, el gris de la Mac.
# La ruta la escribe el usuario y aquí se abre como root: solo un archivo de verdad (sin enlaces), JPEG o PNG, con el
# formato puesto a mano, para que ImageMagick no escoja otro lector. Nunca falla: lightdm sigue igual.
# Cada vez deja en el journal (sapos-limpiar-raiz) qué usuario, qué fondo y qué tamaño vio, y por qué cayó al gris.
export DISPLAY="${DISPLAY:-:0}"
export XAUTHORITY="${XAUTHORITY:-/var/run/lightdm/root/:0}"
GRIS="#3D3D3D"
log() { logger -t sapos-limpiar-raiz -- "$*" 2>/dev/null; }
# La raíz se pinta en un pixmap que queda vivo al salir (RetainPermanent) y se anuncia en _XROOTPMAP_ID y
# ESETROOT_PMAP_ID, como hacen Esetroot y feh. Sin esas propiedades, el compositor de xfwm4 pinta la raíz en negro desde
# que arranca hasta que xfdesktop pone el escritorio: 12 s de negro con el puntero en la MacBook5,1 (Mint-Macos,
# 15-11-2026). display y xsetroot no las ponen; quedan para cuando python3-xlib no puede. El pixmap anterior, si lo dejó
# este mismo guion (las dos propiedades iguales), se libera. Uso: raiz color '#RRGGBB' | raiz bgra ARCHIVO ANCHOxALTO.
RAIZ_PY='
import sys
from Xlib import display, X, Xatom
from Xlib.protocol import request
d = display.Display()
s = d.screen()
r = s.root
w, h = s.width_in_pixels, s.height_in_pixels
if s.root_depth != 24 or d.display.info.image_byte_order != X.LSBFirst:
    sys.exit("pantalla de %d bits" % s.root_depth)
pm = r.create_pixmap(w, h, 24)
gc = pm.create_gc()
if sys.argv[1] == "color":
    gc.change(foreground=int(sys.argv[2].lstrip("#"), 16))
    pm.fill_rectangle(gc, 0, 0, w, h)
else:
    datos = open(sys.argv[2], "rb").read()
    if sys.argv[3] != "%dx%d" % (w, h) or len(datos) != w * h * 4:
        sys.exit("la imagen no es del tamaño de la pantalla")
    filas = max(1, (d.display.info.max_request_length * 4 - 64) // (w * 4))
    for y in range(0, h, filas):
        n = min(filas, h - y)
        pm.put_image(gc, 0, y, w, n, X.ZPixmap, 24, 0, datos[y * w * 4:(y + n) * w * 4])
xr = d.intern_atom("_XROOTPMAP_ID")
es = d.intern_atom("ESETROOT_PMAP_ID")
a = r.get_full_property(xr, Xatom.PIXMAP)
b = r.get_full_property(es, Xatom.PIXMAP)
if a and b and a.value and b.value and a.value[0] == b.value[0]:
    request.KillClient(display=d.display, resource=b.value[0])
r.change_attributes(background_pixmap=pm)
r.clear_area(0, 0, w, h)
r.change_property(xr, Xatom.PIXMAP, 32, [pm.id])
r.change_property(es, Xatom.PIXMAP, 32, [pm.id])
d.set_close_down_mode(X.RetainPermanent)
d.sync()
d.close()
'
# Sale con el código de python; lo que dijo (la última línea, si falló) queda en E.
raiz() { E="$(timeout 8 python3 -c "$RAIZ_PY" "$@" 2>&1)"; r=$?; E="$(printf '%s\n' "$E" | tail -n 1)"; return $r; }
gris() {
  log "gris: $*"
  raiz color "$GRIS" && exit 0
  log "sin pixmap (${E:-código $r}): xsetroot"
  timeout 3 /usr/bin/xsetroot -solid "$GRIS" >/dev/null 2>&1; exit 0
}
# El usuario: lightdm pasa USER (y LOGNAME) al session-setup-script; si no, el que acaba de entrar según el greeter
# (slick-greeter-mac guarda last-user al iniciar la sesión).
U="${USER:-${LOGNAME:-}}"
[ "$U" = root ] && U=""
[ -n "$U" ] || U="$(sed -n 's/^last-user=//p' /var/lib/lightdm/.cache/slick-greeter-mac/state 2>/dev/null | head -n 1)"
case "$U" in *[!a-z0-9._-]*) U="" ;; esac
CASA=""
[ -n "$U" ] && CASA="$(getent passwd "$U" 2>/dev/null | cut -d: -f6)"
log "USER=${USER:-} LOGNAME=${LOGNAME:-} DISPLAY=$DISPLAY XAUTHORITY=$XAUTHORITY casa=${CASA:-}"
[ -n "$CASA" ] || gris "sin usuario"
FONDO="$(head -n 1 "$CASA/.cache/mint-macos/fondo-actual" 2>/dev/null)"
case "$FONDO" in
  /*.jpg|/*.JPG|/*.jpeg|/*.JPEG) FORMATO=jpeg ;;
  /*.png|/*.PNG) FORMATO=png ;;
  *) gris "sin fondo-actual o no es JPEG/PNG (${FONDO:-vacío})" ;;
esac
[ -f "$FONDO" ] && [ ! -L "$FONDO" ] || gris "$FONDO no es un archivo normal"
command -v display >/dev/null 2>&1 || gris "falta display (ImageMagick)"
# El tamaño de la pantalla: xdpyinfo, o xwininfo de la raíz si aquel no abre la pantalla.
TAM="$(xdpyinfo 2>/dev/null | awk '/dimensions:/ {print $2; exit}')"
[ -n "$TAM" ] || TAM="$(xwininfo -root 2>/dev/null | awk '/-geometry/ {sub(/[+-].*/, "", $2); print $2; exit}')"
[ -n "$TAM" ] || gris "no se pudo leer el tamaño de la pantalla (¿XAUTHORITY?)"
command -v convert >/dev/null 2>&1 || gris "falta convert (ImageMagick)"
# display no conoce -extent (por eso hasta el 12-11-2026 esto caía siempre al gris): convert recorta a la pantalla en un
# archivo de root y raiz lo pone en la raíz (display, si raiz no puede). display -window root sale con 1 aunque lo pinte, así que no se mira.
# jpeg:size: el JPEG se decodifica ya cerca del tamaño de la pantalla (la MacBook5,1 tarda menos).
# bgra: los bytes tal como los quiere una pantalla de 24 bits en x86, para el pixmap de raiz sin convertir nada más.
T="$(mktemp /run/sapos-raiz.XXXXXX.bgra 2>/dev/null)" || gris "sin archivo temporal"
if timeout 8 convert -define jpeg:size="$TAM" "$FORMATO:$FONDO" -resize "${TAM}^" -gravity center -extent "$TAM" \
     -depth 8 "bgra:$T" >/dev/null 2>&1; then
  if raiz bgra "$T" "$TAM"; then
    log "fondo $FONDO a $TAM"
  else
    timeout 5 display -window root -size "$TAM" -depth 8 "bgra:$T" >/dev/null 2>&1
    log "fondo $FONDO a $TAM, sin pixmap (${E:-código $r}): display"
  fi
  rm -f "$T"
  exit 0
fi
rm -f "$T"
gris "convert no pudo con $FONDO"
EOF

poner /etc/systemd/system/plymouth-quit.service.d/sapos-retain-splash.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): Plymouth deja su última imagen al irse, para que no haya negro hasta X.
[Service]
ExecStart=
ExecStart=-/usr/bin/plymouth quit --retain-splash
EOF

poner /etc/systemd/system/sapos-sin-wall.service 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh)
[Unit]
Description=sapOS: logind no escribe «The system will reboot now!» en la consola de texto
After=systemd-logind.service
Wants=systemd-logind.service
[Service]
Type=oneshot
ExecStart=/usr/bin/busctl set-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager EnableWallMessages b false
[Install]
WantedBy=multi-user.target
EOF
install -d "$RAIZ/etc/systemd/system/multi-user.target.wants"
ln -sfn /etc/systemd/system/sapos-sin-wall.service "$RAIZ/etc/systemd/system/multi-user.target.wants/sapos-sin-wall.service"

# Al apagar o reiniciar: entre que se cierra X y Plymouth pinta, la consola de texto queda a la vista (Arranque,
# 12-11-2026; José lo vio bien en la MacBook5,1: «muy profesional»).
poner /usr/local/lib/mint-macos/consola-en-negro.sh 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): al apagar o reiniciar, entre que se cierra X y Plymouth pinta su pantalla
# (~1.5 s en la MacBook5,1), queda la consola de texto a la vista, y Plymouth le pide a systemd sus mensajes. Aquí, justo
# antes de que pare lightdm, la paleta de la consola se pone toda en negro: el texto, de cualquier color, no se ve.
# A los 10 s, si la máquina sigue prendida (un «stop job» colgado), vuelve la paleta normal y se ve qué pasa. Plymouth
# pinta con DRM y no usa la paleta; al arrancar, el kernel la pone de nuevo. Nunca falla.
P=/run/sapos-paleta-negra
printf '%s\n%s\n%s\n' 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 >$P
setvtrgb $P >/dev/null 2>&1 || exit 0
( sleep 10; setvtrgb vga ) >/dev/null 2>&1 &
exit 0
EOF
poner /etc/systemd/system/sapos-apagado-sin-texto.service 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): sin texto de systemd en la pantalla al apagar (la paleta, en su ExecStop).
[Unit]
Description=sapOS: sin texto en la pantalla al apagar
DefaultDependencies=no
After=display-manager.service
Conflicts=shutdown.target
Before=shutdown.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
ExecStop=/usr/local/lib/mint-macos/consola-en-negro.sh
# El que devuelve la paleta a los 10 s sigue vivo después de este ExecStop.
KillMode=process
[Install]
WantedBy=multi-user.target
EOF
ln -sfn /etc/systemd/system/sapos-apagado-sin-texto.service \
  "$RAIZ/etc/systemd/system/multi-user.target.wants/sapos-apagado-sin-texto.service"

# El greeter no carga el audio (las sesiones de los usuarios sí): el login no suena y llega antes.
for u in pipewire.service pipewire.socket pipewire-pulse.service pipewire-pulse.socket wireplumber.service; do
  poner "/etc/systemd/user/$u.d/90-sapos-sin-greeter.conf" 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): el login no suena (como la Mac) y no carga el audio mientras sube.
[Unit]
ConditionUser=!lightdm
EOF
done

# Lo que no hace falta para llegar al login cede el disco y la CPU (TIEMPO-ARRANQUE.md de Arranque, 12-11-2026: en un
# disco mecánico lightdm pasó de 58,5 a 56,5 s). En un SSD no estorba. accounts-daemon no: el login lo usa.
for s in avahi-daemon blueman-mechanism bluetooth fwupd iio-sensor-proxy power-profiles-daemon udisks2; do
  poner "/etc/systemd/system/$s.service.d/90-sapos-ceder-disco.conf" 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): este servicio no hace falta para llegar al login; cede el disco y la CPU.
[Service]
IOSchedulingClass=idle
Nice=10
EOF
done

# /var/log/dmesg (informativo; dmesg.service de Ubuntu) sale del búfer del kernel, en memoria. El de Ubuntu lo saca con
# «journalctl --boot 0», que lee el journal entero para hallar este arranque: en la MacBook5,1 (journal de 440 MB, disco
# mecánico) 24 s leyendo a 30 MB/s, y NetworkManager parado detrás, y con él lightdm (Arranque, 12-11-2026: lightdm de
# 56 a 45 s y el greeter de 80 a 65 s). El formato es el mismo ([segundos] mensaje).
poner /etc/systemd/system/dmesg.service.d/90-sapos-sin-journal.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): del búfer del kernel, no de «journalctl --boot 0» (leía todo el journal del disco).
[Service]
ExecStart=
ExecStart=/bin/dmesg
EOF

# fwupd-refresh.timer (cada hora) con Persistent=true se pone al día en cuanto arranca una máquina que estuvo apagada, y
# levanta fwupd (15 s de disco y CPU en la MacBook5,1) justo mientras sube el login. Sigue cada hora con la máquina
# prendida; fwupd cede el disco (el bucle de arriba).
poner /etc/systemd/system/fwupd-refresh.timer.d/90-sapos-no-al-arrancar.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): no se pone al día al arrancar; sigue cada hora con la máquina prendida.
[Timer]
Persistent=false
EOF

# Los servicios que sobran según el hardware (e2scrub_reap y lvm2-monitor sin LVM, gpu-manager sin NVIDIA privativo ni
# híbridos, switcheroo-control con una sola GPU, ModemManager sin módem): los apaga afinar-servicios.sh una vez, en la
# máquina de verdad (en el chroot del instalador no se sabe qué hay). Anota los que apagó para poder volver atrás.
poner /usr/local/lib/mint-macos/afinar-servicios.sh 755 <<'EOF'
#!/bin/sh
# sapOS (tema/arranque/sapos-arranque.sh): apaga los servicios que sobran en ESTA máquina, cada uno solo con su
# condición (TIEMPO-ARRANQUE.md de Arranque, 12-11-2026: entre los cinco, ~1 s menos hasta el login en la MacBook5,1,
# con un disco mecánico). Los que apagó quedan en /var/lib/sapos/servicios-apagados.
#   afinar-servicios.sh             apaga lo que sobra
#   afinar-servicios.sh --deshacer  vuelve a encender lo que apagó
ANOTADOS=/var/lib/sapos/servicios-apagados
if [ "${1:-}" = --deshacer ]; then
  [ -f "$ANOTADOS" ] && xargs -r systemctl enable < "$ANOTADOS" && rm -f "$ANOTADOS"
  exit 0
fi
mkdir -p /var/lib/sapos
apagar() { # servicio motivo
  systemctl is-enabled -q "$1" 2>/dev/null || return 0
  systemctl disable -q "$1" 2>/dev/null && echo "$1" >> "$ANOTADOS" && echo "apagado $1: $2"
}
if ! command -v pvs >/dev/null 2>&1 || [ -z "$(pvs --noheadings 2>/dev/null)" ]; then
  apagar e2scrub_reap.service "sin LVM"
  apagar lvm2-monitor.service "sin LVM"
fi
GPUS=$(ls -d /sys/class/drm/card[0-9] /sys/class/drm/card[0-9][0-9] 2>/dev/null | wc -l)
if [ "$GPUS" -le 1 ] && ! modinfo nvidia >/dev/null 2>&1; then
  apagar gpu-manager.service "sin NVIDIA privativo ni gráficos híbridos"
fi
[ "$GPUS" -le 1 ] && apagar switcheroo-control.service "una sola GPU"
# Un módem: un dispositivo WWAN, o un puerto serie USB de módem (ttyACM). Si alguien enchufa uno después:
# «sudo systemctl enable --now ModemManager».
if [ -z "$(ls /sys/class/wwan 2>/dev/null)" ] && ! ls /dev/ttyACM* >/dev/null 2>&1; then
  apagar ModemManager.service "sin módem"
fi
exit 0
EOF
poner /etc/systemd/system/sapos-afinar-servicios.service 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): una vez, en el primer arranque de verdad.
[Unit]
Description=sapOS: apagar los servicios que sobran en esta máquina (una vez)
ConditionPathExists=!/var/lib/sapos/servicios-afinados
After=multi-user.target
[Service]
Type=oneshot
ExecStart=/usr/local/lib/mint-macos/afinar-servicios.sh
ExecStartPost=/bin/sh -c 'mkdir -p /var/lib/sapos && touch /var/lib/sapos/servicios-afinados'
[Install]
WantedBy=multi-user.target
EOF
ln -sfn /etc/systemd/system/sapos-afinar-servicios.service \
  "$RAIZ/etc/systemd/system/multi-user.target.wants/sapos-afinar-servicios.service"

poner /etc/sysctl.d/90-sapos-consola.conf 644 <<'EOF'
# sapOS (tema/arranque/sapos-arranque.sh): los errores del kernel no se pintan en la pantalla (como con loglevel=3 en
# el arranque). Mint los vuelve a prender con 10-console-messages.conf (4 4 1 7). Siguen en dmesg y en el journal.
# Para quitarlo: borrar este archivo.
kernel.printk = 3 4 1 3
EOF
echo "  el arranque de sapOS en ${RAIZ:-/}: línea del kernel, initramfs, Plymouth, lightdm, logind, apagado, audio del login y sysctl"
