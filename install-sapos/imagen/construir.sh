#!/usr/bin/env bash
# install-sapos/imagen/construir.sh — la ISO de sapOS: la oficial de Linux Mint 22.3 Cinnamon con Xfce, sapOS y su
# instalador (Calamares con los pasos de la Mac), los pools para instalar sin internet y un arranque propio. Se graba
# tal cual en la memoria «Install sapOS», sin Ventoy (install-sapos/DISENO-INSTALADOR.md, 2).
#
#   sudo ISO=…/linuxmint-22.3-cinnamon-64bit.iso ./install-sapos/imagen/construir.sh [personal|publica]
#   ISO=… SOLO_ARRANQUE=1 ./install-sapos/imagen/construir.sh publica
#        sin tocar el sistema de la ISO (y sin root): solo el arranque (grub.cfg, la vista HFS+ bendecida con el
#        nombre del disco, el ícono), para probar en la Mac antes de armar todo
#
# Entrada (todo lo que decide el resultado):
#   ISO + ISO_SHA256        la oficial; se para si el sha256 no coincide
#   el commit del repo      HEAD, que tiene que estar limpio (FORZAR=1 lo salta, y queda anotado)
#   DEBS                    opcional: una carpeta con los .deb de armar-debs.sh, para probar antes de publicar. Sin ella
#                           todo sale del repo de la casa (apt.koralis.internal), que queda puesto en el sistema. Si
#                           trae nuestro Muffin (muffin, libmuffin0, muffin-common y gir1.2-meta-muffin-0.0,
#                           6.6.3+zena+semaforosN, de tema/muffin), en-chroot.sh lo instala con hold
#                           Igual con nuestro xfwm4 (4.18.0-1build3+sapos2, tema/xfwm4) y nuestro xfdesktop4 y
#                           xfdesktop4-data (4.18.1-1build3+fynder3, tema/xfdesktop)
#   MINT_MACOS_RECURSOS     solo «personal»: lo de Apple ya convertido (themes/, icons/, fondos/, mint-macos/) y, en
#                           instalador/, los dibujos de la memoria (logo.png, manzana.png, fondo.jpg, disco.png para el
#                           ícono del disco, iconos/, ayuda.url), y en b43-firmware/ el firmware de b43 ya extraído
#                           (el /lib/firmware/b43 de la MacBook5,1). Vive en Data y NUNCA va al repo
#   DARLING_PREFIJO         solo «personal», opcional: un Darling con CMAKE_INSTALL_PREFIX=/opt/darling
#   ETIQUETA_DISCO          el nombre en el Startup Manager (⌥ al encender); por omisión «Install sapOS»
#   LOGO_SAPOS              el logo de sapOS (PNG): el ícono del disco, el logo de Calamares y, en la pública, el del
#                           menú de la barra. Por omisión Data/mint-macos-paquetes/icono-arranque/icono-disco.png. Es
#                           un recurso, no va al repo
#   SIN_SHIM=1              /EFI/boot/bootx64.efi pasa a ser GRUB y no shim (si la MacBook5,1 no arranca el shim)
# Salida, en TRABAJO (Data): sapos-<perfil>-<versión de Mint>-<commit>.iso, su .sha256 y medidas.txt (disco y tiempo
# por paso).
#
# El arranque en la Mac (José, 11-11-2026; el hallazgo de OpenCore y grub-mkrescue): el firmware de 2008 lee el
# .VolumeIcon.icns en cualquier sistema de archivos, pero el .disk_label solo en la carpeta bendecida de un HFS+, al
# lado de boot.efi. La ISO lleva una vista HFS+ (xorriso -hfsplus on, en el mapa APM que ya trae la de Mint) con
# /System/Library/CoreServices/boot.efi (el GRUB de la ISO), .disk_label y .disk_label_2x (etiqueta-disco.py),
# SystemVersion.plist y /mach_kernel vacío, como grub-mkrescue; bendecida con bendecir-hfs.py (las palabras 0, 1 y 5
# del finderInfo). /EFI/boot/bootx64.efi se queda para las PC.
#
# «publica» no lleva nada de Apple extraído de la Mac ni Darling, ni la letra de la Mac en la etiqueta del disco. Su
# logo es el de sapOS (LOGO_SAPOS), el mismo de la personal: decisión de José del 11-11-2026, sabiendo que el dibujo
# usa la silueta de la manzana de Apple y el logo de Linux Mint, que son marcas de otros (riesgo conocido y aceptado).
set -euo pipefail

PERFIL="${1:-personal}"
case "$PERFIL" in personal|publica) ;; *) echo "✗ perfil: personal o publica"; exit 2 ;; esac
AQUI="$(cd "$(dirname "$0")" && pwd)"; REPO="$(cd "$AQUI/../.." && pwd)"
ISO="${ISO:?falta ISO=…/linuxmint-22.3-cinnamon-64bit.iso}"
# El de los mirrors el 08-01-2026 (lecrabeinfo.net, a confirmar con sha256sum.txt de linuxmint.com).
ISO_SHA256="${ISO_SHA256:-a081ab202cfda17f6924128dbd2de8b63518ac0531bcfe3f1a1b88097c459bd4}"
SOLO_ARRANQUE="${SOLO_ARRANQUE:-0}"
TRABAJO="${TRABAJO:-/media/jmalena/Data/mint-macos-imagen}"
MINT_MACOS_RECURSOS="${MINT_MACOS_RECURSOS:-/media/jmalena/Data/mint-macos-referencias/imagen-recursos}"
DARLING_PREFIJO="${DARLING_PREFIJO:-/media/jmalena/Data/darling-opt}"
ETIQUETA_DISCO="${ETIQUETA_DISCO:-Install sapOS}"
USUARIO="${SUDO_USER:-$(id -un)}"
MED="$TRABAJO/medidas.txt"

paso() { printf '\n▸ %s\n' "$*"; PASO="$*"; T0=$(date +%s); }
fin_paso() { printf '%-30s %6s s  %s en %s\n' "$PASO" $(( $(date +%s) - T0 )) "$(du -sh "$TRABAJO" 2>/dev/null | cut -f1)" "$TRABAJO" >> "$MED"; }
como() { if [ "$(id -u)" = 0 ]; then sudo -u "$USUARIO" -H "$@"; else "$@"; fi; }
if [ "$SOLO_ARRANQUE" != 1 ]; then
  [ "$(id -u)" = 0 ] || { echo "✗ corre con sudo: unsquashfs, chroot y mksquashfs necesitan root (o SOLO_ARRANQUE=1)"; exit 1; }
  [ -n "${SUDO_USER:-}" ] || { echo "✗ córrelo con sudo desde tu usuario: git y los dibujos no se hacen como root"; exit 1; }
  for h in unsquashfs mksquashfs; do command -v $h >/dev/null || { echo "✗ falta $h (squashfs-tools)"; exit 1; }; done
fi
for h in xorriso mcopy dpkg-scanpackages apt-ftparchive python3; do
  command -v $h >/dev/null || { echo "✗ falta $h (xorriso, mtools, dpkg-dev, apt-utils, python3)"; exit 1; }
done
python3 -c 'import PIL' 2>/dev/null || { echo "✗ falta python3-pil (el ícono y el nombre del disco)"; exit 1; }

# ---- la entrada ------------------------------------------------------------------------
COMMIT="$(como git -C "$REPO" rev-parse --short=12 HEAD)"
if [ -n "$(como git -C "$REPO" status --porcelain)" ]; then
  [ "${FORZAR:-0}" = 1 ] || { echo "✗ el repo tiene cambios sin commit: la imagen no se podría repetir (FORZAR=1 para seguir)"; exit 1; }
  COMMIT="$COMMIT-sucio"
fi
mkdir -p "$TRABAJO"; : > "$MED"
echo "entrada: ISO=$ISO perfil=$PERFIL commit=$COMMIT solo-arranque=$SOLO_ARRANQUE debs=${DEBS:-repo} sin-shim=${SIN_SHIM:-0}" >> "$MED"

paso "sha256 de la ISO"
S="$(sha256sum "$ISO" | cut -d' ' -f1)"
[ "$S" = "$ISO_SHA256" ] || { echo "✗ la ISO no es la esperada: $S (se esperaba $ISO_SHA256)"; exit 1; }
fin_paso

if [ "$PERFIL" = personal ]; then
  [ -d "$MINT_MACOS_RECURSOS" ] || { echo "✗ no está MINT_MACOS_RECURSOS=$MINT_MACOS_RECURSOS (lo de la Mac, armado en local)"; exit 1; }
fi

ISOD="$TRABAJO/iso"; ARBOL="$TRABAJO/arbol"; RAIZ="$TRABAJO/raiz"; DIBUJOS="$TRABAJO/instalador-recursos"
rm -rf -- "${ISOD:?}" "${ARBOL:?}" "${DIBUJOS:?}"; mkdir -p "$ISOD" "$ARBOL" "$DIBUJOS"
sacar() { xorriso -osirrox on -indev "$ISO" -extract "$1" "$2" >/dev/null 2>&1; }

# ---- los dibujos de la memoria (no van al repo) ------------------------------------------------------------------
paso "los dibujos de la memoria"
I="$MINT_MACOS_RECURSOS/instalador"
if [ "$PERFIL" = personal ] && [ -d "$I" ]; then
  for f in logo.png manzana.png fondo.jpg disco.png ayuda.url; do [ -f "$I/$f" ] && cp "$I/$f" "$DIBUJOS/"; done
  [ -d "$I/iconos" ] && cp -a "$I/iconos" "$DIBUJOS/"
fi
# El logo de sapOS, en las dos (José, 11-11-2026): el ícono del disco, el de Calamares y, en la pública, el del menú
# de la barra (la personal trae la manzana de la Mac en manzana.png). Lo que la personal ya trae de MINT_MACOS_RECURSOS
# no se pisa.
LOGO_SAPOS="${LOGO_SAPOS:-$REPO/tema/logo/logo-sapos.png}"   # en el repo desde el 12-11-2026 (tema/CREDITOS.md)
if [ -f "$LOGO_SAPOS" ]; then
  for f in logo.png disco.png manzana.png; do [ -f "$DIBUJOS/$f" ] || cp "$LOGO_SAPOS" "$DIBUJOS/$f"; done
else
  echo "  ⚠ no está el logo de sapOS ($LOGO_SAPOS): la memoria sale con el ícono genérico del tema"
fi
# Sin logo: un ícono del tema del sistema, tomado al armar. Íconos no se inventan.
for c in /usr/share/icons/Mint-Y/apps/256/system-software-install.png /usr/share/icons/hicolor/256x256/apps/system-software-install.png \
         /usr/share/icons/Adwaita/256x256/legacy/system-software-install.png; do
  [ -f "$DIBUJOS/logo.png" ] && break
  [ -f "$c" ] && cp "$c" "$DIBUJOS/logo.png"
done
[ -f "$DIBUJOS/disco.png" ] || { [ -f "$DIBUJOS/logo.png" ] && cp "$DIBUJOS/logo.png" "$DIBUJOS/disco.png"; }
if [ -f "$DIBUJOS/disco.png" ]; then
  bash "$REPO/install-sapos/icono-disco.sh" --solo-icns "$DIBUJOS/disco.png" "$DIBUJOS/VolumeIcon.icns" >/dev/null
fi
ls "$DIBUJOS" | sed 's/^/  /'
fin_paso

# ---- el sistema (squashfs): Xfce, sapOS, el instalador y el pool ---------------------------------------------------
POOL="$TRABAJO/pool-sapos"
if [ "$SOLO_ARRANQUE" != 1 ]; then
  desmontar() { for m in run dev/pts dev sys proc; do mountpoint -q "$RAIZ/$m" && umount -l "$RAIZ/$m"; done; true; }
  trap desmontar EXIT
  paso "sacar el squashfs"
  rm -rf -- "${RAIZ:?}"
  sacar /casper/filesystem.squashfs "$ISOD/filesystem.squashfs"
  unsquashfs -q -d "$RAIZ" "$ISOD/filesystem.squashfs"
  fin_paso

  paso "copiar al chroot"
  DENTRO="$RAIZ/tmp/mint-macos"; rm -rf -- "${DENTRO:?}"; mkdir -p "$DENTRO"
  como git -C "$REPO" archive HEAD | tar -x -C "$DENTRO"
  cp -a "$DIBUJOS" "$DENTRO/instalador-recursos"
  if [ -n "${DEBS:-}" ]; then
    ls "$DEBS"/*.deb >/dev/null 2>&1 || { echo "✗ DEBS=$DEBS no tiene .deb"; exit 1; }
    mkdir -p "$DENTRO/debs-locales"; cp "$DEBS"/*.deb "$DENTRO/debs-locales/"
    (cd "$DENTRO/debs-locales" && dpkg-scanpackages --multiversion . /dev/null > Packages 2>/dev/null)
  fi
  if [ "$PERFIL" = personal ]; then
    cp -a "$MINT_MACOS_RECURSOS" "$DENTRO/recursos-apple"
    if [ -x "$DARLING_PREFIJO/bin/darling" ]; then
      mkdir -p "$RAIZ/opt"; cp -a "$DARLING_PREFIJO" "$RAIZ/opt/darling"
      chown root:root "$RAIZ/opt/darling/bin/darling"; chmod 4755 "$RAIZ/opt/darling/bin/darling"
    fi
  fi
  fin_paso

  paso "en el chroot"
  mount --bind /proc "$RAIZ/proc"; mount --bind /sys "$RAIZ/sys"; mount --bind /dev "$RAIZ/dev"
  mount --bind /dev/pts "$RAIZ/dev/pts"; mount -t tmpfs tmpfs "$RAIZ/run"
  cp --remove-destination /etc/resolv.conf "$RAIZ/etc/resolv.conf"
  en_raiz() { chroot "$RAIZ" env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C.UTF-8 PERFIL="$PERFIL" "$@"; }
  en_raiz bash /tmp/mint-macos/install-sapos/imagen/en-chroot.sh
  en_raiz bash /tmp/mint-macos/install-sapos/imagen/instalador-calamares.sh "$PERFIL"
  rm -rf -- "${POOL:?}"; mkdir -p "$RAIZ/tmp/pool-sapos"
  en_raiz bash /tmp/mint-macos/install-sapos/imagen/armar-pool.sh /tmp/pool-sapos
  mv "$RAIZ/tmp/pool-sapos" "$POOL"
  # Solo la personal: el firmware de b43 ya extraído (de la MacBook de José), para que el Wi-Fi con b43 funcione sin
  # internet al instalar. Es de Broadcom y no se puede repartir: la pública no lo lleva y lo baja firmware-b43-installer.
  if [ "$PERFIL" = personal ] && [ -d "$MINT_MACOS_RECURSOS/b43-firmware" ]; then
    cp -a "$MINT_MACOS_RECURSOS/b43-firmware" "$POOL/b43-firmware"
  fi
  en_raiz apt-get clean
  desmontar
  # resolv.conf vuelve a ser el enlace de systemd-resolved, el mismo que trae Mint 22.3. El «cp --remove-destination»
  # de arriba lo cambió por un archivo, y dejarlo vacío lo copiaba así al disco instalado: sin DNS (MacBook5,1,
  # 11-11-2026).
  rm -rf -- "${DENTRO:?}"; ln -sfn /run/systemd/resolve/stub-resolv.conf "$RAIZ/etc/resolv.conf"
  [ "$(readlink "$RAIZ/etc/resolv.conf")" = /run/systemd/resolve/stub-resolv.conf ] \
    || { echo "✗ /etc/resolv.conf de la imagen no quedó como el enlace de systemd-resolved"; exit 1; }
  fin_paso

  # Candado: ni rclone.conf ni llaveros ni claves de nadie entran en la imagen, tampoco en la personal. Ni nada en el
  # home de nadie: en sapOS todo es de un .deb (José, 11-11-2026).
  SECRETOS="$(find "$RAIZ" \( -name rclone.conf -o -path '*/keyrings/*.keyring' -o -name '*.keyring' -o -path '*/.ssh/id_*' \) -not -path "$RAIZ/proc/*" 2>/dev/null | head -5)"
  [ -z "$SECRETOS" ] || { echo "✗ hay secretos en la raíz de la imagen; no se empaca:"; echo "$SECRETOS" | sed "s|$RAIZ||; s/^/    /"; exit 1; }
  EN_HOME="$(find "$RAIZ/home" "$RAIZ/root" -path '*/.local/bin/*' -o -path '*/.local/lib/mint-macos/*' 2>/dev/null | head -3)"
  [ -z "$EN_HOME" ] || { echo "✗ hay programas en un home de la imagen (todo va en un .deb):"; echo "$EN_HOME" | sed "s|$RAIZ||; s/^/    /"; exit 1; }

  paso "mksquashfs"
  chroot "$RAIZ" dpkg-query -W --showformat='${Package} ${Version}\n' > "$ISOD/filesystem.manifest"
  du -sx --block-size=1 "$RAIZ" | cut -f1 > "$ISOD/filesystem.size"
  nice -n 10 mksquashfs "$RAIZ" "$ISOD/filesystem.squashfs.nuevo" -comp xz -b 1M -noappend -quiet
  fin_paso

  paso "el índice del pool de sapOS"
  CODENAME="$(. "$RAIZ/etc/os-release" && echo "$UBUNTU_CODENAME")"
  mkdir -p "$POOL/dists/$CODENAME/main/binary-amd64"
  (cd "$POOL" && dpkg-scanpackages --multiversion pool /dev/null > "dists/$CODENAME/main/binary-amd64/Packages" 2>/dev/null \
     && gzip -9nkf "dists/$CODENAME/main/binary-amd64/Packages" \
     && apt-ftparchive -o APT::FTPArchive::Release::Origin=sapOS -o APT::FTPArchive::Release::Label=sapOS \
          -o APT::FTPArchive::Release::Suite="$CODENAME" -o APT::FTPArchive::Release::Codename="$CODENAME" \
          -o APT::FTPArchive::Release::Architectures=amd64 -o APT::FTPArchive::Release::Components=main \
          release "dists/$CODENAME" > "dists/$CODENAME/Release")
  echo "  $(grep -c '^Package:' "$POOL/dists/$CODENAME/main/binary-amd64/Packages") paquetes, $(du -sh "$POOL" | cut -f1)"
  fin_paso
fi

# ---- el arranque: grub.cfg, la EFI y la vista HFS+ ------------------------------------------------------------------
paso "el arranque"
sacar /boot/grub/grub.cfg "$ISOD/grub.cfg.mint"
UUID="$(sed -n 's/.*uuid=\([0-9a-f-]*\).*/\1/p' "$ISOD/grub.cfg.mint" | head -1)"
[ -n "$UUID" ] || { echo "✗ no encuentro el uuid de casper en el grub.cfg de la ISO"; exit 1; }
sed "s/@UUID@/$UUID/g" "$AQUI/grub.cfg" > "$ISOD/grub.cfg"
sacar /EFI/boot/grubx64.efi "$ISOD/grubx64.efi"
sacar /boot/grub/efi.img "$ISOD/efi.img"; chmod u+w "$ISOD/efi.img" "$ISOD/grubx64.efi"
# La EFI (FAT): el ícono en la raíz; con SIN_SHIM, GRUB como bootx64.efi.
[ -f "$DIBUJOS/VolumeIcon.icns" ] && mcopy -o -i "$ISOD/efi.img" "$DIBUJOS/VolumeIcon.icns" ::/.VolumeIcon.icns
[ "${SIN_SHIM:-0}" = 1 ] && mcopy -o -i "$ISOD/efi.img" "$ISOD/grubx64.efi" ::/EFI/boot/bootx64.efi
# La vista HFS+: lo que la Mac de 2008 lee para el nombre (ver arriba).
CS="$ARBOL/System/Library/CoreServices"; mkdir -p "$CS"
cp "$ISOD/grubx64.efi" "$CS/boot.efi"
if [ "$PERFIL" = personal ]; then ETIQUETA_HOME="/home/$USUARIO"; else ETIQUETA_HOME=/nonexistent; fi
ETIQUETA_HOME="$ETIQUETA_HOME" python3 -I "$REPO/install-sapos/etiqueta-disco.py" "$ETIQUETA_DISCO" "$CS"
printf '%s' "$ETIQUETA_DISCO" > "$CS/.disk_label.contentDetails"
cat > "$CS/SystemVersion.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>ProductBuildVersion</key>
	<string></string>
	<key>ProductName</key>
	<string>sapOS</string>
	<key>ProductVersion</key>
	<string></string>
</dict>
</plist>
PLIST
: > "$ARBOL/mach_kernel"
[ -f "$DIBUJOS/VolumeIcon.icns" ] && cp "$DIBUJOS/VolumeIcon.icns" "$ARBOL/.VolumeIcon.icns"
fin_paso

# ---- rearmar la ISO ---------------------------------------------------------------------------------------------
paso "rearmar la ISO"
if [ "$SOLO_ARRANQUE" = 1 ]; then VER=22.3; else VER="$(. "$RAIZ/etc/linuxmint/info" 2>/dev/null; echo "${RELEASE:-22.3}")"; fi
SALIDA="$TRABAJO/sapos-$PERFIL-$VER-$COMMIT$([ "$SOLO_ARRANQUE" = 1 ] && echo -arranque || true).iso"
rm -f "$SALIDA"
MAPAS=(-map "$ISOD/grub.cfg" /boot/grub/grub.cfg -map "$ISOD/efi.img" /boot/grub/efi.img -map "$ARBOL/System" /System
       -map "$ARBOL/mach_kernel" /mach_kernel)
[ -f "$ARBOL/.VolumeIcon.icns" ] && MAPAS+=(-map "$ARBOL/.VolumeIcon.icns" /.VolumeIcon.icns)
[ "${SIN_SHIM:-0}" = 1 ] && MAPAS+=(-map "$ISOD/grubx64.efi" /EFI/boot/bootx64.efi)
if [ "$SOLO_ARRANQUE" != 1 ]; then
  MAPAS+=(-map "$ISOD/filesystem.squashfs.nuevo" /casper/filesystem.squashfs
          -map "$ISOD/filesystem.manifest" /casper/filesystem.manifest
          -map "$ISOD/filesystem.size" /casper/filesystem.size
          -map "$POOL" /sapos)
fi
# -hfsplus on antes de -indev (man xorriso). «replay»: el arranque BIOS/EFI de la ISO de Mint (MBR, GPT, APM de 2048).
# Replay toma la EFI como partición agregada copiada de la ISO original: la nuestra (con el ícono, y GRUB si SIN_SHIM)
# se vuelve a poner como partición 2 y como imagen EFI de El Torito. Con -hfsplus, el APM es el del HFS+ y replay ya
# no pone la entrada de la EFI que traía la de Mint («Cannot make proposal to produce APM of loaded image», un SORRY
# que no es falla: por eso -return_with FAILURE). La bendición: «p» en la carpeta e «i» en boot.efi; la palabra 5 la
# completa bendecir-hfs.py. Probado sin root con SOLO_ARRANQUE=1 (11-11-2026): la EFI con .VolumeIcon.icns en la
# partición 2, el APM con Apple_HFS y el finderInfo [carpeta, boot.efi, 0, 0, 0, carpeta].
xorriso -abort_on FAILURE -return_with FAILURE 32 -hfsplus on -indev "$ISO" -outdev "$SALIDA" -volid "sapOS" \
  "${MAPAS[@]}" \
  -find /System/Library/CoreServices/.disk_label -exec set_hfs_crtp chrp tbxj -- \
  -find /System/Library/CoreServices/.disk_label_2x -exec set_hfs_crtp chrp tbxj -- \
  -find /System/Library/CoreServices/boot.efi -exec set_hfs_bless i -- \
  -find /System/Library/CoreServices -maxdepth 0 -exec set_hfs_bless p -- \
  -boot_image any replay \
  -append_partition 2 0xef "$ISOD/efi.img" \
  -boot_image any efi_path=--interval:appended_partition_2:all:: \
  -boot_image any apm_block_size=2048
python3 -I "$AQUI/bendecir-hfs.py" "$SALIDA"
xorriso -indev "$SALIDA" -report_system_area plain 2>/dev/null | grep -E '^(System area summary|APM partition (name|type))' | sed 's/^/  /'
( cd "$TRABAJO" && sha256sum "$(basename "$SALIDA")" > "$(basename "$SALIDA").sha256" )
fin_paso
echo "salida: $SALIDA ($(du -h "$SALIDA" | cut -f1))" | tee -a "$MED"
[ "$PERFIL" = personal ] && echo "OJO: la imagen personal lleva contenido de Apple: no se publica ni se sube a ningún lado." | tee -a "$MED"
[ "$(id -u)" = 0 ] && chown -R "$USUARIO" "$MED" "$SALIDA" "$SALIDA.sha256"
echo "Para la memoria: sudo dd if=$SALIDA of=/dev/sdX bs=4M status=progress conv=fsync (sdX: la memoria entera, sin número)"
