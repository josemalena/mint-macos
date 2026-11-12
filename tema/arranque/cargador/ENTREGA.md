# Cargador EFI de sapOS: entrega a Mint-Macos

Arranque, 12-11-2026. Repo: `/media/jmalena/Data/mint-macos-arranque-efi/sapos-arranque` (git local, sin push).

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
