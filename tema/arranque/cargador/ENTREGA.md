# Cargador EFI de sapOS: entrega a Mint-Macos

Arranque, 12-11-2026. Repo: `/media/jmalena/Data/mint-macos-arranque-efi/sapos-arranque` (git local, sin push).

## Dónde quedó (12-11-2026, noche) — para seguir mañana

**arranque-sesion:** el ① de Mint-Macos (af4a546, el login) está commiteado. Mi ② NO está commiteado: todo está
preparado y probado por partes en la MacBook, pero falta integrarlo en el árbol y ver el apagado con los ojos de José.

Lo que va en el ② (encima de af4a546):
1. `tema/arranque/cargador/`: el `.efi` de esta rama (driver-ext4) con su sha256; `driver/` (ext4_x64.efi,
   sha256, copyright-refind, FUENTE.md); `sistema/` con `sapos-arranque-hfs` y `-etiqueta` nuevos; ENTREGA.md.
   El `instalar.sh` de Mint-Macos tiene que instalar también ext4_x64.efi, -hfs y -etiqueta (avisarle), y copiar
   `.VolumeIcon.icns` de /usr/share/sapos-instalador a la HFS+ (pedido de Mint-Macos; falta en -hfs).
2. `sapos-arranque.sh`: Plymouth antes que nouveau (00-sapos-nouveau-temprano con PREREQ 01-…, y 01-… sin PREREQ);
   `consola-en-negro.sh` + `sapos-apagado-sin-texto.service` (en `../entrega/pendiente-2/`); `revisar-debs.sh`
   tiene que aceptar `sapos-apagado-sin-texto.service`.
3. `catalina.script` + `instalar.sh` (spinner al apagar, negro puro): parche en `../entrega/pendiente-2/apagado-spinner.patch`.
4. Una regla de udisks (UDISKS_IGNORE) para que la HFS+ «sapOS arranque» no salga en Fynder (lo acordado con Mint-Macos).

**Pendiente de ver (José):** reiniciar desde el menú → negro sin texto, spinner a los ~2 s. Plymouth ya parsea y corre
el script al arrancar y al apagar sin errores (plymouth.debug), y la paleta en negro está medida (+0.41 s, antes de que
pare lightdm; vuelve a los 10 s). El fundido del fondo a negro en la sesión es de Mint-Macos (bandeja-sesion.py).

**La MacBook5,1 quedó así:** sda3 HFS+ bendecida «Macintosh HD» (etiqueta del ext4 sda2 = «Macintosh HD»),
BootOrder 0080,0001 (0080 = la HFS+), el guardián activo (marca de predeterminado), /usr/local/lib/sapos con la versión
de esta rama (respaldo del paquete en /root/respaldo-esp-sapos/lib-paquete), ranuras en /boot/sapos, la ESP sin copias,
Plymouth temprano en el initramfs, el tema con el spinner y `sapos-apagado-sin-texto.service` activo. Sin servicios ni
archivos de prueba.

## La MacBook5,1 sin GRUB (12-11-2026, 18:36)

José autorizó quitar GRUB de la ESP para probar el arranque sin él: `\EFI\BOOT` y `\EFI\ubuntu` están en
`/root/respaldo-esp-sapos/esp-grub/` y la entrada 0000 «Ubuntu» se borró (su línea, en `Boot0000.txt` del mismo
respaldo). Los paquetes siguen instalados, pero retenidos para que una actualización no los vuelva a poner en la ESP:
`apt-mark hold grub-efi-amd64 grub-efi-amd64-signed shim-signed`.
- Volver a GRUB: `sudo apt-mark unhold grub-efi-amd64 grub-efi-amd64-signed shim-signed`, `sudo mv
  /root/respaldo-esp-sapos/esp-grub/{BOOT,ubuntu} /boot/efi/EFI/` y recrear la entrada:
  `sudo efibootmgr -C -d /dev/sda -p 1 -L Ubuntu -l '\EFI\ubuntu\shimx64.efi'` (o `sudo grub-install`).
- Arranca por la HFS+ (0080/0002) con el cargador sin GRUB (4 fallos → consola de rescate). En la ESP queda
  `\EFI\sapos` (el cargador viejo de la ESP, entrada 0001) de segunda.

## Qué hace

Entre el firmware y Linux, en lugar de GRUB:
1. Apaga el cursor de la consola del firmware de Apple (el «guion» de los primeros segundos) y pinta negro y la manzana.
2. Lee el teclado (protocolo AppleKeyMapAggregator, el que usa boot.efi; el EFI 1.1 no da Shift solo por la consola):
   - **Shift** sostenida: consola de rescate (`cmdline-rescate.txt`, rescue.target). No cuenta intentos.
   - **G** sostenida, sin ⌘ ni ⌥: GRUB.
   - **Con ⌘ apretada no hace nada** y arranca normal. ⌘R, ⌘⌥R y ⌘⌥⇧R son del firmware de Apple donde existen
     (Internet Recovery, 2011 en adelante; ahí el firmware las atrapa antes). ⌘⌥⇧R lleva Shift: por eso ⌘ manda.
   - Esc (rescate) queda de respaldo, sin documentar.
   - Decisión de José (12-11-2026): G y Shift son las únicas teclas de sapOS. ⌥ es del Startup Manager de Apple.
3. Cuenta intentos en la variable EFI `SaposIntentos` (GUID 5a9b5a5f-0a0a-4b1b-9d6a-53a705f0a001): 0–1 kernel normal;
   2–3 kernel anterior; 4 o más, GRUB. `sapos-arranque-ok.service` la pone en 0 al llegar a graphical.target, **solo
   si el arranque vino por el cargador** (si vino por GRUB tras 4 fallos, se queda: no se reintenta el kernel que
   falló). La pone en 0 también `sapos-arranque-sincronizar` cuando entra un kernel nuevo. Con 4 o más, el guardián
   del orden no pone el cargador primero.
4. Arranca el kernel directo (EFISTUB) con `\EFI\sapos\vmlinuz` + `cmdline.txt`. Si no hay línea de comandos o algo
   falla, carga `siguiente.txt` (el shim de la distribución). El firmware tiene además GRUB detrás en BootOrder.

## Piezas (`sistema/`)

| Archivo | Va en | Qué hace |
|---|---|---|
| `target/x86_64-unknown-uefi/release/sapos-arranque.efi` | lib de sapOS | el cargador (30 KB; `cargo build --release --target x86_64-unknown-uefi`) |
| `sapos-arranque-instalar` | lib | `estado`, `probar` (BootNext), `predeterminar` (primero en BootOrder), `quitar` |
| `sapos-arranque-sincronizar` | lib + enlaces `zz-sapos-arranque` en `/etc/kernel/postinst.d`, `postrm.d`, `/etc/initramfs/post-update.d` | copia los dos kernels más nuevos y escribe las tres líneas desde la config de GRUB |
| `sapos-arranque-imagenes` | lib | `manzana.raw` y `arranque-continuacion.png` desde el tema de Plymouth de la máquina |
| `sapos-arranque-ok` + `.service` | lib + systemd | contador en 0 y guardián del orden |
| `sapos-arranque-orden` | lib + `/etc/apt/apt.conf.d/90-sapos-arranque` (DPkg::Post-Invoke) | si GRUB/shim o un reset de NVRAM movió el cargador, lo vuelve a poner primero |

El instalador escribe los enlaces, la unidad y el hook de apt con la ruta de lib donde esté (`$SAPOS_LIB` o su carpeta).
En la MacBook están en `/usr/local/lib/sapos/`; en el paquete, donde Mint-Macos decida (p. ej. `/usr/lib/sapos/`).

**Nada de Apple va al repo ni al .deb**: `manzana.raw` y la imagen de continuación se generan en la máquina.

## En la ISO de sapOS (12-11-2026)

- **El vivo** arranca con GRUB, como siempre. El cargador no se usa en el vivo.
- **El paquete** (mint-macos-escritorio, modo sistema) lleva en `/usr/local/lib/sapos/`: `sapos-arranque.efi` (artefacto
  con su sha256; el fuente queda en este repo), `sapos-arranque-instalar`, `-sincronizar`, `-imagenes`, `-ok`,
  `-ok.service` y `-orden`. No lleva nada en /etc, en la ESP ni en la NVRAM: eso lo escribe `instalar` en la máquina,
  y `quitar` lo borra.
- **postinst del paquete:** `sapos-arranque-instalar actualizar` (si ya está en la ESP, copia el .efi nuevo y los
  kernels; si no, no hace nada; nunca toca la NVRAM).
- **Calamares**, después del módulo de GRUB (GRUB queda instalado y primero en BootOrder), en el chroot con efivarfs:
  `SAPOS_MODELO=<identificador del vivo> sapos-arranque-instalar instalador`. El modelo sale de
  `/run/mint-macos/equipo.json` del vivo, porque en el chroot no está. Si el modelo no está en la tabla, si hay Secure Boot,
  si es una T2 o si algo falla, sale con 0 sin tocar nada, y se queda GRUB.
- **Primer arranque:** BootNext manda al cargador una sola vez. Si llega a graphical.target, `sapos-arranque-ok` lo deja
  predeterminado (marca + `sapos-arranque-orden`). Si el firmware no pudo con él, ese arranque fue por GRUB y se queda
  GRUB para siempre (hasta un `predeterminar` a mano).
- **Fondo negro del firmware:** `instalar` escribe la variable de Apple DefaultBackgroundColor=00000000 si no existe
  (el firmware de la MacBook5,1 pasa de gris a negro antes del cargador; medido con SaposPantalla). Marca
  `/var/lib/sapos/fondo-negro`; `quitar` la borra solo si la puso sapOS; `orden` la repone tras un reset de NVRAM.
- **Contador:** cada arranque por el cargador suma 1 en NVRAM, y `sapos-arranque-ok` lo vuelve a 0 al llegar a la sesión.
  Con 2 o 3, el cargador usa el kernel anterior. Con 4 o más manda a GRUB, `orden` ya no lo pone primero y `estado`
  avisa «APARTADO POR FALLOS». Un kernel nuevo lo pone en 0.

## Arranque HFS+ (el camino principal en las Mac; José, 12-11-2026, en esta ISO)

Como macOS: una partición HFS+ bendecida con nuestro cargador como `System/Library/CoreServices/boot.efi`. El firmware
la reconoce como disco de arranque de Apple: sale en el menú de ⌥ con el nombre del disco (`.disk_label`, el de la
etiqueta del ext4, «Macintosh HD» por omisión) y Ctrl+clic la deja predeterminada (probado en la MacBook5,1: la 0080
del firmware apunta a ella y arranca por nuestro cargador, no por GRUB).

- **La partición:** la crea Disk Utility al preparar el disco (tipo Apple HFS `48465300-0000-11AA-AA11-00306543ECAC`,
  HFS+ sin journal, ~512 MiB, junto a la ESP y al ext4). El instalador no formatea: `sapos-arranque-instalar` la busca
  en el disco de `/boot` y la llena con `sapos-arranque-hfs preparar`.
- **Qué lleva:** boot.efi, `.disk_label` y `.disk_label_2x` (en CoreServices), `EFI/sapos/manzana.raw` y
  `EFI/sapos/ext4/` (el driver y `raiz.txt`). Casi no cambia: Linux solo escribe ahí al instalar, al cambiar el
  nombre del disco o al actualizar el cargador. La bendición (finderInfo 0 y 5 = CoreServices, 1 = boot.efi) se
  revisa y se repone después de cada escritura.
- **Las ranuras** (normal, anterior, rescate) van en `/boot/sapos/` del ext4: el cargador las lee con el driver.
- **Entradas:** la de la HFS+ va primero; la de la ESP (el mismo cargador, también sin copias) de segunda; GRUB de
  respaldo en `\EFI\BOOT` y `\EFI\ubuntu`. `sapos-arranque-orden` considera nuestras todas las entradas a la HFS+
  y respeta la primera si ya es nuestra.
- **El nombre:** una regla de udev (`90-sapos-arranque-etiqueta.rules`) rehace `.disk_label` cuando cambia la
  etiqueta de un ext4 (Fynder lo renombra por udisks); `sapos-arranque-ok` lo revisa en cada arranque.
- **Tiempos (MacBook5,1):** firmware → cargador 14.7–15.4 s, igual que desde la ESP; cargador → kernel 1.13 s.

## Modo ext4 (las ranuras en /boot/sapos)

El cargador lee el kernel y el initrd directo de `/boot` (ext2/3/4 en una partición GPT) con un driver EFI de ext4, sin
copias en la ESP. Probado en QEMU/OVMF y en la MacBook5,1 (12-11-2026: arranque completo, cargador → kernel 1.01 s
contra 0.81 s desde FAT).

**El driver:** `driver/ext4_x64.efi`, el de rEFInd 0.13.2.
- **De dónde sale:** el paquete de Ubuntu `refind` 0.13.2-1 (noble), archivo
  `/usr/share/refind/refind/drivers_x64/ext4_x64.efi`, sha256 en `driver/ext4_x64.efi.sha256`
  (97c9ae9f4e77d30ec7429546c8ae6ef8481cd039bfdb435020b32b12cad69806). Se saca sin instalar rEFInd:
  `apt-get download refind && dpkg-deb -x refind_*.deb x`.
- **Licencia:** GPL. `fsw_ext4.c`, `fsw_ext4.h` y `fsw_ext4_disk.h` son GPL-2+; el núcleo fsw (`fsw_core`, `fsw_efi`,
  `fsw_lib`) es BSD-3-clause; el armado y `crc32c.c` son GPL-3+. El binario se reparte como GPL-3+, con el
  `copyright` del paquete al lado (`driver/copyright-refind`).
- **El fuente:** `apt-get source refind` (Ubuntu) o https://www.rodsbooks.com/refind (versión 0.13.2). Para armarlo:
  en la carpeta del fuente, con gnu-efi instalado, `make gnuefi` y `make fs_gnuefi` (los drivers quedan en
  `drivers_x64/`).
- **Al integrarlo (pendiente, Planner 12-11-2026):** con GPL-3 el fuente tiene que seguir disponible mientras se
  reparta el binario, y el servidor de Ubuntu no depende de nosotros. Publicar el fuente de refind 0.13.2-1
  (`.dsc`, `.orig.tar` y `.debian.tar` de `apt-get source --download-only refind`) en apt.koralis.internal, o como
  paquete fuente de sapOS, y poner esa referencia al lado del driver.
- **Solo lee:** los drivers fsw de rEFInd no escriben en el sistema de archivos.

**Configuración:** `raiz.txt` (en el volumen del cargador) con el PARTUUID de la partición de `/boot` y la carpeta de
las ranuras (`\boot\sapos`); `sapos-arranque-sincronizar` escribe en `/boot/sapos/` `normal.txt`, `anterior.txt` y
`rescate.txt`, con la ruta del kernel (primera línea) y su línea de comandos con `initrd=\boot\initrd.img-…`
(segunda). Si el driver falla, el cargador sigue con las copias (si quedan) y después GRUB.

## Cuándo se instala

Solo con las tres: arrancó por EFI, sin Secure Boot (el cargador no está firmado), y el modelo de
`/run/mint-macos/equipo.json` en la tabla `MODELOS` de `sapos-arranque-instalar` (hoy: **MacBook5,1**, el único probado).
Si no, no toca nada y sale con 0. `--forzar` salta solo la tabla. Nunca en una Mac con T2, ni con `--forzar`: ahí
Linux no debe escribir variables EFI, y el contador las escribe. Un modelo entra a la tabla después de probar en él
el arranque normal, Shift, G y el conteo de intentos.

No escribe `efi-boot-device` (el disco de arranque de Apple): el firmware de la MacBook5,1 hace caso a BootOrder, y
apuntarlo al cargador no cambió el tiempo. Ojo: en una Mac que todavía tenga macOS como disco de arranque, el firmware
puede preferir macOS; ahí se elige con ⌥ o desde macOS.

## Probado en la MacBook5,1 (12-11-2026)

Arranque normal, Shift → rescate, G → GRUB, ⌘R → normal (el cargador ve ⌘ y R y no hace nada), contador 2 → kernel
anterior (6.14), contador vuelve a 0 con el servicio, gancho a mano y en carpeta falsa (kernel nuevo, quitado, initrd
regenerado, falla de copia → GRUB), guardián del orden con un efibootmgr falso. Como arranque normal (BootOrder
0001,0000,0080) desde las 02:10.

## Riesgos conocidos

- **El rescate con Shift da consola de root sin clave** (`systemd.setenv=SYSTEMD_SULOGIN_FORCE=1`), igual que el
  recovery de GRUB en Mint. José: «así por ahora»; la protección vendría con el cifrado del disco.
- El cargador no está firmado: con Secure Boot no se instala (las Mac Intel viejas no lo tienen).
- ESP chica: si no caben dos generaciones, se suelta la anterior (queda sin ranura anterior; lo dice el registro).

## Límites conocidos (no se bajan desde Linux)

- Firmware de la MacBook5,1 hasta el cargador: **15.6 s** desde el encendido (medido por el cargador; variable
  volátil `SaposTiempo`). No cambia con efi-boot-device ni sin el receptor USB que falla. Falta el cronómetro de José
  (sonido → manzana) para saber si es POST o búsqueda de disco.
- El guion de ~4 s del principio (el cursor del firmware, Boot ROM MB51.007D.B03, la última).
- Cargador → kernel leído: 1 s.

## Vuelta atrás

`sudo sapos-arranque-instalar quitar` (borra la entrada, los enlaces, la unidad, el hook de apt y `\EFI\sapos`).
A mano: `sudo efibootmgr -B -b <n> && sudo rm -r /boot/efi/EFI/sapos`.
