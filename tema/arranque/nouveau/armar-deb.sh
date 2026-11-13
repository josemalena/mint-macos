#!/bin/bash
# sapOS: arma nouveau-sapos-dkms_<versión>_all.deb, el nouveau de Linux con los parches de esta carpeta, por DKMS.
#
#   armar-deb.sh linux-7.0.14.tar.xz [CARPETA_DE_SALIDA]
#
# Los parches (José, 12-11-2026; probados en la MacBook5,1, 3 de 3 arranques sin parpadeo):
#   0001  nouveau aparta la parte de la VRAM donde está la imagen del firmware, en vez de escribirle encima mientras
#         la pantalla todavía la muestra (eso era la basura de colores al tomar la tarjeta).
#   0002  los dumb buffers (el de fbcon, el de Plymouth) nacen en negro: la VRAM no se limpia sola y aguanta un
#         reinicio, y la imagen de la sesión anterior salía distorsionada un instante.
#
# Lo que hace el paquete:
#   - El fuente queda en /usr/src/nouveau-sapos-<versión> y se compila con DKMS para cada kernel de la serie del
#     tarball (7.0 → BUILD_EXCLUSIVE_KERNEL ^7\.0\.) que tenga sus headers; va a /lib/modules/<kernel>/updates/dkms.
#   - Nunca rompe apt ni el arranque: si no compila (otra serie, un kernel que cambió por dentro), se anota en el
#     journal (sapos-nouveau) y queda el nouveau del kernel, con fbcon=nodefer de la línea del kernel: negro.
#     Por eso AUTOINSTALL="no": el hook de DKMS de Ubuntu hace fallar la instalación del kernel si un módulo no
#     compila; los nuestros (kernel/postinst.d y header_postinst.d) prueban y siguen.
#   - Con un kernel nuevo no se compila dentro de la actualización (en la MacBook5,1 son 17 min; Planner, 12-11-2026):
#     el hook lo anota en /var/lib/nouveau-sapos/pendientes y Software Update termina en su tiempo de siempre.
#     nouveau-sapos-compilar.service lo compila después, con prioridad idle, cuando apt terminó y con corriente
#     (ConditionACPower; si se desconecta a mitad, para). Si se apaga o se cierra la tapa a mitad, el kernel sigue
#     en la lista y lo retoma el .timer (3 min después de arrancar y cada 15). Mientras tanto ese kernel arranca con
#     el nouveau del kernel: negro, sin basura. En el chroot de la ISO (sin systemd) compila en el momento.
set -euo pipefail
AQUI=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
TAR=${1:?uso: armar-deb.sh linux-X.Y.Z.tar.xz [salida]}
SALIDA=${2:-$PWD}
LV=$(basename "$TAR" | sed -n 's/^linux-\([0-9][0-9.]*[0-9]\)\.tar\..*/\1/p')
[ -n "$LV" ] || { echo "no se sabe la versión de Linux de $TAR" >&2; exit 1; }
SERIE=$(echo "$LV" | cut -d. -f1,2)
REV=4                              # sube con cada cambio de los parches o del empaque
PV=$LV.$REV
N=nouveau-sapos
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

tar -xJf "$TAR" -C "$T" "linux-$LV/drivers/gpu/drm/nouveau"
( cd "$T/linux-$LV" && for p in "$AQUI"/0*.patch; do patch -p1 -s --no-backup-if-mismatch <"$p"; done )

R=$T/raiz; S=$R/usr/src/$N-$PV
mkdir -p "$S" "$R/DEBIAN" "$R/usr/lib/$N" "$R/etc/kernel/postinst.d" "$R/etc/kernel/header_postinst.d" \
	"$R/usr/share/doc/$N-dkms" "$R/usr/lib/systemd/system"
cp -a "$T/linux-$LV/drivers/gpu/drm/nouveau/." "$S/"
cp "$AQUI"/0*.patch "$R/usr/share/doc/$N-dkms/"

cat >"$S/dkms.conf" <<EOF
# sapOS: nouveau de Linux $LV con los parches de sapOS (/usr/share/doc/$N-dkms). Solo para la serie $SERIE.
PACKAGE_NAME="$N"
PACKAGE_VERSION="$PV"
BUILT_MODULE_NAME[0]="nouveau"
DEST_MODULE_LOCATION[0]="/updates/dkms"
STRIP[0]="yes"
MAKE[0]="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build CONFIG_DRM_NOUVEAU=m modules"
CLEAN="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build clean"
BUILD_EXCLUSIVE_KERNEL="^${SERIE//./\\.}\\."
AUTOINSTALL="no"
EOF

# compilar KERNEL [initramfs]: lo instala para ese kernel si se puede; nunca falla.
cat >"$R/usr/lib/$N/compilar" <<EOF
#!/bin/sh
# sapOS ($N): compila nouveau con los parches para un kernel. Si no se puede, queda el nouveau del kernel.
N=$N; PV=$PV
k=\${1:?uso: compilar KERNEL [initramfs]}
di() { echo "sapos-nouveau: \$*" >&2; logger -t sapos-nouveau -- "\$*" 2>/dev/null || true; }
case "\$k" in ${SERIE}.*) ;; *) exit 0 ;; esac
[ -e "/lib/modules/\$k/build/Makefile" ] || { di "\$k sin headers: por ahora, el nouveau del kernel"; exit 0; }
[ -d "/usr/src/\$N-\$PV" ] || exit 0
[ -n "\$(dkms status -m \$N -v \$PV 2>/dev/null)" ] || dkms add -m \$N -v \$PV >/dev/null 2>&1 || true
if ls "/lib/modules/\$k/updates/dkms/nouveau.ko"* >/dev/null 2>&1; then
	case "\$(dkms status -m \$N -v \$PV -k "\$k" 2>/dev/null)" in *installed*) exit 0 ;; esac
fi
if nice -n 10 dkms install -m \$N -v \$PV -k "\$k" >/var/log/\$N-\$k.log 2>&1; then
	di "nouveau con los parches de sapOS listo para \$k"
else
	di "no compiló para \$k (detalle: /var/log/\$N-\$k.log): queda el nouveau del kernel"
	dkms remove -m \$N -v \$PV -k "\$k" >/dev/null 2>&1 || true
	rm -f "/lib/modules/\$k/updates/dkms/nouveau.ko"*
	depmod "\$k" 2>/dev/null || true
	exit 0
fi
if [ "\${2:-}" = initramfs ] && [ -e "/boot/initrd.img-\$k" ]; then
	update-initramfs -u -k "\$k" >/dev/null 2>&1 || di "update-initramfs falló para \$k"
fi
exit 0
EOF
chmod 755 "$R/usr/lib/$N/compilar"

# anotar KERNEL [initramfs]: lo que llaman los hooks del kernel y el postinst.
cat >"$R/usr/lib/$N/anotar" <<EOF
#!/bin/sh
# sapOS ($N): con systemd corriendo, el kernel queda pendiente y se compila en segundo plano
# ($N-compilar.service); en un chroot (la ISO) o sin systemd, se compila ya.
k=\${1:?uso: anotar KERNEL [initramfs]}
case "\$k" in ${SERIE}.*) ;; *) exit 0 ;; esac
if systemd-detect-virt -q --chroot 2>/dev/null || [ ! -d /run/systemd/system ]; then
	exec /usr/lib/$N/compilar "\$k" \${2:-}
fi
mkdir -p /var/lib/$N
grep -qxF "\$k" /var/lib/$N/pendientes 2>/dev/null || echo "\$k" >>/var/lib/$N/pendientes
systemctl start --no-block $N-compilar.service 2>/dev/null || true
exit 0
EOF

cat >"$R/usr/lib/$N/pendientes" <<EOF
#!/bin/sh
# sapOS ($N-compilar.service): compila los kernels pendientes, de a uno. Espera a que apt termine; sin corriente no
# empieza, y si se desconecta a mitad, para y el kernel queda pendiente.
L=/var/lib/$N/pendientes
di() { logger -t sapos-nouveau -- "\$*" 2>/dev/null || true; }
corriente() { command -v systemd-ac-power >/dev/null 2>&1 || return 0; systemd-ac-power; }
while pgrep -x dpkg >/dev/null || pgrep -x apt-get >/dev/null || pgrep -x apt >/dev/null; do sleep 30; done
for k in \$(cat \$L 2>/dev/null); do
	corriente || { di "sin corriente: \$k queda pendiente"; exit 0; }
	setsid /usr/lib/$N/compilar "\$k" initramfs &
	p=\$!
	while kill -0 \$p 2>/dev/null; do
		sleep 20
		if ! corriente; then
			kill -TERM -- -\$p 2>/dev/null; wait \$p 2>/dev/null
			di "se desconectó la corriente: \$k queda pendiente"; exit 0
		fi
	done
	wait \$p 2>/dev/null
	grep -vxF "\$k" \$L >\$L.nuevo || true; mv \$L.nuevo \$L
done
[ -s \$L ] || rm -f \$L
exit 0
EOF
chmod 755 "$R/usr/lib/$N/anotar" "$R/usr/lib/$N/pendientes"

cat >"$R/usr/lib/systemd/system/$N-compilar.service" <<EOF
[Unit]
Description=sapOS: nouveau con los parches para un kernel nuevo, en segundo plano
ConditionFileNotEmpty=/var/lib/$N/pendientes
ConditionACPower=true

[Service]
Type=oneshot
ExecStart=/usr/lib/$N/pendientes
Nice=19
CPUSchedulingPolicy=idle
IOSchedulingClass=idle
TimeoutStartSec=infinity
EOF
cat >"$R/usr/lib/systemd/system/$N-compilar.timer" <<EOF
[Unit]
Description=sapOS: retomar la compilación de nouveau si quedó pendiente

[Timer]
OnBootSec=3min
OnUnitInactiveSec=15min

[Install]
WantedBy=timers.target
EOF

# Kernel nuevo: postinst.d corre antes que initramfs-tools (orden alfabético), así que el initrd ya lo lleva.
# Headers que llegan después del kernel: header_postinst.d, y ahí sí hay que rehacer el initrd.
printf '#!/bin/sh\n# sapOS (%s): antes de initramfs-tools.\nexec /usr/lib/%s/anotar "$1"\n' "$N" "$N" \
	>"$R/etc/kernel/postinst.d/dkms-$N"
printf '#!/bin/sh\n# sapOS (%s)\nexec /usr/lib/%s/anotar "$1" initramfs\n' "$N" "$N" \
	>"$R/etc/kernel/header_postinst.d/$N"
chmod 755 "$R/etc/kernel/postinst.d/dkms-$N" "$R/etc/kernel/header_postinst.d/$N"

cat >"$R/DEBIAN/control" <<EOF
Package: $N-dkms
Version: $PV
Architecture: all
Maintainer: sapOS <sapos@koralis.com.do>
Depends: dkms, make, gcc
Recommends: linux-headers-generic-hwe-24.04
Section: kernel
Priority: optional
Description: nouveau sin parpadeo al arrancar (sapOS)
 El driver nouveau de Linux $LV con dos parches de sapOS: conserva la imagen del
 firmware en la VRAM al tomar la tarjeta y limpia los buffers nuevos, para que la
 pantalla pase a negro y a Plymouth sin basura. Se compila por DKMS para la serie
 $SERIE; con otro kernel queda el nouveau del kernel.
EOF
cat >"$R/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
[ "\$1" = configure ] || exit 0
dkms add -m $N -v $PV >/dev/null 2>&1 || true
systemctl enable $N-compilar.timer >/dev/null 2>&1 || true
[ -d /run/systemd/system ] && systemctl start $N-compilar.timer >/dev/null 2>&1 || true
for d in /lib/modules/*/; do /usr/lib/$N/anotar "\$(basename "\$d")" initramfs; done
exit 0
EOF
cat >"$R/DEBIAN/prerm" <<EOF
#!/bin/sh
set -e
systemctl disable --now $N-compilar.timer >/dev/null 2>&1 || true
systemctl stop $N-compilar.service >/dev/null 2>&1 || true
rm -rf /var/lib/$N
k=\$(dkms status -m $N -v $PV 2>/dev/null | sed -n 's/^[^,]*, \([^,]*\), .*installed.*/\1/p')
dkms remove -m $N -v $PV --all >/dev/null 2>&1 || true
for x in \$k; do depmod "\$x" 2>/dev/null || true; [ -e "/boot/initrd.img-\$x" ] && update-initramfs -u -k "\$x" >/dev/null 2>&1 || true; done
exit 0
EOF
chmod 755 "$R/DEBIAN/postinst" "$R/DEBIAN/prerm"
cat >"$R/usr/share/doc/$N-dkms/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: nouveau (Linux $LV, drivers/gpu/drm/nouveau)
Source: https://cdn.kernel.org/pub/linux/kernel/v${LV%%.*}.x/linux-$LV.tar.xz

Files: *
Copyright: los autores de nouveau (ver los encabezados de cada archivo en /usr/src/$N-$PV)
License: MIT y GPL-2, según el encabezado de cada archivo
 El fuente completo, ya con los parches, es /usr/src/$N-$PV; los parches están en
 esta carpeta. La GPL-2 está en /usr/share/common-licenses/GPL-2.
EOF

chmod -R u=rwX,go=rX "$R"
mkdir -p "$SALIDA"
dpkg-deb --root-owner-group -Zxz --build "$R" "$SALIDA/${N}-dkms_${PV}_all.deb" >/dev/null
echo "$SALIDA/${N}-dkms_${PV}_all.deb"
