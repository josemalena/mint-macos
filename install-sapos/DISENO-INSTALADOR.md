# El instalador de sapOS: diseño

José, 11-11-2026: «Prepara el live image con cinnamon y xfce, el installer calamares con los pasos de apple
para instalar, disk utility, global menú, el Apple menú del installer, el visor del log del installer». Y
después: «Incluye todos los debs que necesita para correr y los drivers. Pero estos solo se instalan los
necesarios» y «De ahí en adelante solo actualizar el repo apt y el installer hasta lograr una versión estable
y usable».

La meta: la memoria «Install sapOS» deja de ser Ventoy. Es **nuestra ISO grabada tal cual en la memoria**.
Arranca directo a una sesión que se ve y se comporta como el instalador de macOS (Catalina), e instala sapOS
con Calamares, sin internet.

Cada cosa que dice «así es en macOS» lleva su fuente:
- **verificado**: con el archivo del disco de Catalina 10.15.8 (montado en solo lectura en
  `~/.local/share/mint-macos/montajes/disco-mac-sistema`) o con la página de Apple;
- **hipótesis**: lo que no tiene fuente y falta confirmar con una captura de José.

Las cadenas sacadas del disco están en `~/.local/share/mint-macos/referencias/instalador-catalina-20261111/`,
fuera del repo. Los nib exportados están en `~/.local/share/mint-macos/visor-nib/catalina-instalador*/`.

## 1. Lo que se ve, paso por paso

### 1.1 El arranque

| Paso | En la Mac | En sapOS |
|---|---|---|
| ⌥ al encender | El Startup Manager enseña los discos con su ícono y su nombre | La partición EFI de la ISO lleva `.VolumeIcon.icns`, que en la MacBook5,1 ya funciona (verificado el 10-11 con la USB de Ventoy). El nombre «Install sapOS» (`ETIQUETA_DISCO`): el firmware de 2008 solo lee `.disk_label` en la carpeta bendecida de un HFS+, al lado de `boot.efi`; en FAT pone «EFI Boot» (probado en la MacBook5,1; el hallazgo del 11-11 sobre OpenCore y grub-mkrescue). Por eso la ISO lleva una vista HFS+ bendecida (2.2). **Sin probar en la Mac.** |
| El cargador | Sin menú ni texto | GRUB propio, escondido, 2 s. Esc enseña el menú. Ver 2.2. |
| El video | — | `nomodeset` en la entrada por defecto: con la NVIDIA 9400M de la MacBook5,1 el Mint en vivo se queda en pantalla negra (10-11-2026). |

### 1.2 La sesión en vivo, como macOS Recovery

macOS Recovery (Intel) arranca a una ventana de utilidades: Restore from Time Machine, Reinstall macOS y Disk
Utility, entre otras (verificado: «How to start up from macOS Recovery»,
https://support.apple.com/en-us/102518, y «Use macOS Recovery on an Intel-based Mac»,
https://support.apple.com/guide/mac-help/mchl338cf9a8/mac). Las páginas de hoy no confirman la cuarta opción
de Catalina («Get Help Online»), así que queda como **hipótesis**.

En sapOS, la sesión `sapos-instalador` trae:
- **la barra de menús del instalador** (`mac-barra-instalador`, Vala);
- **la ventana «sapOS Utilities»** (`mac-utilidades-sapos`, Vala) sobre el fondo. Ofrece:
  - **Install sapOS**: abre Calamares;
  - **Disk Utility**: abre `mac-disk-utility`, que hace el otro agente;
  - **Get Help Online**: si hay navegador y red. **Hipótesis**: falta la URL de ayuda, y la decide José.

Restore from Time Machine **no va**: sapOS no tiene Time Machine.

La barra de menús del instalador:

| Menú | Ítems | Fuente |
|---|---|---|
|  (Apple) | Startup Disk…, —, Restart, Shut Down | Lo pidió José («el Apple menú del installer», reducido como en Recovery). El orden es **hipótesis**: falta captura del menú Apple de Recovery. |
| La app del frente | El menú de la app. Calamares no publica menús, así que va uno fijo: **About Install sapOS**, —, **Quit Install sapOS** ⌘Q | El menú del Installer.app de 10.15.8 (MainMenu.nib, verificado): About Installer, Services, Hide Installer ⌘H, Hide Others ⌥⌘H, Show All, Quit Installer ⌘Q. Hide y Services se quitan porque en la sesión del instalador no hay a dónde esconder. |
| Edit | Cut ⌘X, Copy ⌘C, Paste ⌘V, Select All ⌘A | Installer.app, MainMenu.nib (verificado) |
| Utilities | Startup Disk, Disk Utility, Terminal | `Installer.app/Contents/Resources/InstallerMenuAdditions.plist` de 10.15.8 (verificado). Trae Startup Disk, Reset Password, Disk Utility, Terminal, System Profiler y Network Utility. En sapOS van los que existen: Reset Password, System Profiler y Network Utility no tienen equivalente todavía. |
| Window | Minimize ⌘M, Zoom ⌃⌥⌘Z, —, **Installer Log ⌘L**, —, Bring All to Front | Installer.app, MainMenu.nib (verificado, con las mismas teclas) |

Si la app del frente **sí** publica menús, la barra pinta los suyos con el mismo servicio de siempre,
`org.mintmacos.Menu1` (`nativo/menu`). Eso cubre Disk Utility, la Terminal y cualquier app de GTK con
appmenu-gtk-module. La barra es un programa de Vala y no un applet de Cinnamon, así que **funciona igual en la
sesión de Cinnamon, en la de Xfce y en la del instalador**. Es la base del menú global de Xfce, que todavía no
existe ([[mint-macos-migracion-a-xfce]]).

### 1.3 Los pasos de «Install sapOS» (Calamares), como el Installer de la Mac

La ventana del Installer.app de 10.15.8 (PageUI.nib, verificado) mide 620×416:
- a la izquierda, la lista de pasos (IAListView): 152×352 en x=20, y=58;
- arriba, el título de la página;
- la caja de contenido: 418×331 en x=182, y=36;
- abajo a la derecha, **Go Back** (91 px) y **Continue** (95 px).

Calamares 3.3 no deja una ventana de menos de 800×520 (`utils/Gui.h`). Además, la barra lateral solo pasa de
100 px si la ventana mide 1024 o más (`CalamaresWindow.cpp`). Por eso la ventana es de **1024×560**: las mismas
piezas en el mismo lugar, más grandes.

Los nombres de los pasos son los `InstallerSectionTitle` de los plugins del Installer.app (verificados):
Introduction, Read Me, License, Destination Select, Installation Type, Installation y Summary.

| Paso (lista de la izquierda) | Lo que enseña (cadenas verificadas del Installer.app) | Módulo de Calamares 3.3.5 | Cómo |
|---|---|---|---|
| **Introduction** | «Welcome to the sapOS Installer» / «You will be guided through the steps necessary to install this software.» Debajo, el idioma y lo que falte (disco, memoria, corriente) | `welcomeq` | QML propio (`branding/sapos/welcomeq.qml`) con la `config` del módulo: idiomas y requisitos |
| **License** | «Software License Agreement», el texto, y **Print…** y **Save…** a la izquierda. Al dar **Continue** baja la hoja: «To continue installing the software you must agree to the terms of the software license agreement.» / «Click Agree to continue or click Disagree to cancel the installation and quit the Installer.» con **Read License**, **Disagree** y **Agree** | `notesqml@licencia` | QML propio. La hoja es un `Popup` de QML dentro de la página. En este paso la barra de abajo esconde su Continue y la página trae el suyo. Agree llama `ViewManager.next()` y Disagree, `ViewManager.quit()` |
| **Destination Select** | «Select a Destination» / «Select the disk where you want to install the sapOS software.» | `partition` (widgets) | Por ahora, el módulo de siempre: «borrar el disco entero», sin partición manual, GPT, con la EFI de 300 MiB, ext4 y un archivo de intercambio. Con la hoja de estilo, para que se parezca. Lo demás va por Disk Utility. Ver la decisión 6.2 |
| *(Create a Computer Account)* | Full name, Account name, Password y Verify | `usersq` | QML propio. Ver la decisión 6.1: en la Mac esto lo hace el Setup Assistant del primer arranque |
| **Installation Type** | «Standard Install on “<disco>”» / «This will take <tamaño> of space on your computer.» / «Click Install to perform a standard installation of this software on the disk “<disco>”.» y el botón **Install** | `summaryq` | QML propio. El botón Install es el «next» de Calamares con `prompt-install: false`: la confirmación es el mismo botón, como en la Mac |
| **Installation** | «Installing sapOS», la barra, y «Install time remaining: About N minutes» / «Less than a minute» | la fase `exec` + `show.qml` | La presentación (API 2) calcula el tiempo con lo que el disco destino lleva escrito (`/proc/diskstats`) contra `filesystem.size` de la ISO. Es la parte larga (unpackfs). **Hipótesis por medir** en la MacBook |
| **Summary** | «The installation was completed successfully.» / «The software was installed.» y **Restart**. Si falla: «The installation failed.» y el detalle | `finishedq` | QML propio. Restart reinicia; Window ▸ Installer Log queda a mano |

No hay **Read Me**: sapOS no tiene notas que leer antes de instalar. Si José quiere notas de la versión, es un
`notesqml@leeme` más.

### 1.4 Installer Log

Es el visor de Window ▸ Installer Log (⌘L). Cadenas verificadas en
`IASUtilities.framework/Resources/en.lproj/LogWindowExtras.strings` (10.15.8):
- el título de la ventana: **Installer Log**;
- en la barra, **Detail Level**, con **Show Errors Only**, **Show Errors and Progress** y **Show All Logs**;
- el buscador **Filter**;
- el botón **Save**;
- el ítem **Print Log…**;
- el archivo que se guarda: «Installer Log <fecha>.txt»;
- si no se puede guardar: «Couldn’t Save» / «You do not have permission to save the file at that location.»

La ventana del nib (`LogWindow.nib`, verificado) mide 630×167 y es una tabla con las columnas **Line** y
**Message**.

`mac-registro-instalador` (Vala) sigue en vivo el `session.log` de Calamares. Calamares escribe en
`$XDG_CACHE_HOME/calamares/session.log`: verificado en `libcalamares/utils/Dirs.cpp`, `appLogDir()` con
`QStandardPaths::CacheLocation`. El lanzador lo corre con `XDG_CACHE_HOME=/run/sapos-instalador`, que el
usuario en vivo puede leer.

Cada línea trae «AAAA-MM-DD - HH:MM:SS [nivel]: …», con el nivel 1 para error, 2 para aviso, 6 para debug y 8
para verbose (`Logger.h`). Los filtros:
- **Errors Only**: el nivel 1;
- **Errors and Progress**: los niveles 1 y 2, y las líneas `Starting job` (`JobQueue.cpp`) y las de nuestros
  guiones (`sapos:`);
- **All Logs**: todo.

Al terminar, el registro va al disco instalado, en `/var/log/sapos-instalacion.log`.

## 2. La imagen

### 2.1 De qué sale

- **La base es la ISO oficial de Linux Mint 22.3 Cinnamon.** `construir.sh` le cambia el squashfs y conserva
  su arranque BIOS/EFI («replay»). El `pool/` de la ISO de Mint se queda: ya trae bcmwl-kernel-source,
  broadcom-sta-dkms, dkms, gcc-13, make y libc6-dev (verificado en la lista de la ISO, 721 .deb).
- **Al squashfs, que es a la vez la sesión en vivo y el sistema que se instala**, se le agrega:
  - **Xfce** (`xfce4`, `xfce4-goodies`, sin `xfce4-screensaver`). Así la pantalla de inicio deja escoger
    Cinnamon o Xfce, y el sistema instalado conserva las dos. En la MacBook5,1, Xfce es la liviana.
  - **sapOS** (`sapos` y sus `mint-macos-*`), del repo de apt de la casa (`apt.koralis.internal`, ver 3).
    `DEBS=carpeta` permite probar con unos .deb locales.
  - **El instalador** (`sapos-instalador`: la configuración de Calamares, la sesión del instalador y los
    guiones), con `calamares`.
  - **El repo de apt configurado** (`paquete/apt-cliente.sh`): el sistema instalado sale apuntando a
    `apt.koralis.internal`.
- **Se quita** Ubiquity (`ubiquity*`) de la imagen: su lugar lo ocupa Calamares.
- **El pool de sapOS** (`/sapos` en la ISO) trae lo que no está en el de Mint:
  - mbpfan;
  - los .deb de sapOS mismos, para reinstalar sin red;
  - lo que pida `drivers-mac.sh`.

  Lo arma `armar-pool.sh` dentro del chroot, con `apt-get --download-only`. Así baja **solo lo que le falta al
  sistema instalado**, con sus dependencias.

### 2.2 El arranque de la ISO

Es un `grub.cfg` propio (`imagen/grub.cfg`): escondido, 2 s, y Esc lo enseña. Las entradas:
1. **Install sapOS**: `nomodeset`, `sapos.sesion=instalador`. Es la de por defecto.
2. **Install sapOS (compatibility mode)**: lo de Mint, `noapic noacpi nosplash irqpoll nomodeset`.
3. **Try sapOS (Cinnamon)** y **Try sapOS (Xfce)**: el escritorio de sapOS en vivo, para probar el equipo.

La EFI de la ISO (`efi.img`, que xorriso pone como partición EFI) lleva `.VolumeIcon.icns`, puesto con `mcopy`
y sin root.

La vista HFS+ es lo mismo que hace grub-mkrescue: `xorriso -hfsplus on`, en el mapa APM que ya trae la ISO de Mint.
Lleva:
- `/System/Library/CoreServices/boot.efi` (el GRUB de la ISO; su prefijo `/boot/grub` cae en el `grub.cfg` de la
  ISO, que la vista HFS+ también tiene);
- `.disk_label` y `.disk_label_2x` (creador `chrp`, tipo `tbxj`);
- `SystemVersion.plist`;
- `/mach_kernel` vacío;
- `/.VolumeIcon.icns`.

Hay dos bendiciones: «p» en la carpeta e «i» en `boot.efi`. La palabra 5 del finderInfo la completa
`bendecir-hfs.py`, porque xorriso no deja dos bendiciones en el mismo objeto. Probado sin root
(`SOLO_ARRANQUE=1`, 11-11):
- el finderInfo sale [carpeta, boot.efi, 0, 0, 0, carpeta];
- la EFI va con `.VolumeIcon.icns` como partición 2.

Falta verlo en la MacBook5,1. Puede que el Startup Manager enseñe dos discos: el HFS+ con el nombre y la EFI de la GPT
como «EFI Boot».

**Riesgo sin probar:** la MacBook5,1 arrancó la ISO de Mint solo por el GRUB de Ventoy, en modo GRUB2. Nadie ha
probado si su firmware arranca el `shim` que trae la ISO de Mint en `/EFI/boot/bootx64.efi`. `construir.sh`
tiene `SIN_SHIM=1`, que pone `grubx64.efi` como `bootx64.efi`. Es lo primero que hay que probar en la MacBook.

### 2.3 Qué sesión arranca

`sapos-vivo.service` corre solo en vivo (`ConditionKernelCommandLine=boot=casper`). Lee `sapos.sesion=` y
escribe la sesión del inicio automático en `/etc/lightdm/lightdm.conf.d/` del overlay. Esa capa no pasa al
disco instalado: unpackfs copia el squashfs, no el overlay.

## 3. Los paquetes: el repo de apt manda

De aquí en adelante se itera así (José, 11-11):
1. **se publican los .deb nuevos** en `apt.koralis.internal` (`paquete/publicar-apt.sh`);
2. **se rearma la ISO** (`construir.sh`), que los toma del repo.

Nada se copia a mano a la memoria.

| Paquete | Qué trae | Quién lo arma |
|---|---|---|
| `mint-macos-fynder`, `-muelle`, `-greeter`, `-keyd`, `-fsapfs`, `-nativo`, `-servicios` | Los programas, en `/usr/local` y `/usr/libexec/mint-macos` | `paquete/deb/armar-debs.sh` (ya existe) |
| **`mint-macos-escritorio`** (nuevo) | La configuración de todo el escritorio en modo sistema: los .desktop, el autoarranque en `/etc/xdg/autostart`, las unidades de usuario en `/usr/local/lib/systemd/user`, los applets en `/usr/share/cinnamon`, los temas y los íconos, los valores por defecto (`zz_mint-macos.gschema.override`, después del de Mint) y `/etc/skel` | `armar-debs.sh`, que corre cada `instalar.sh` que carga `lib/destino.sh` con `MINT_MACOS_DESTINO=sistema` sobre una raíz falsa |
| **`sapos-instalador`** (nuevo, solo en vivo) | `/etc/calamares`, la marca `sapos`, la sesión del instalador, `sapos-vivo.service` y los guiones de la instalación | `armar-debs.sh` |
| `sapos` | El metapaquete: depende de todos, menos `sapos-instalador` | `armar-debs.sh` |

**Nada en el home.** En un sapOS instalado desde la ISO no hay copias en `~/.local/bin` ni en
`~/.local/lib/mint-macos`: todo vive en `/usr/local` (o `/usr`) y es de un .deb. Por eso
`apt upgrade` actualiza todo.

`mint-macos-escritorio` ya se arma (11-11-2026): corre los 8 `instalar.sh` que cargan `lib/destino.sh` (todos
menos `apfs`, que es `mint-macos-fsapfs`) sobre una raíz falsa con los binarios del paquete, y se queda con lo que no
trae otro `.deb`:
- el autoarranque del ayudante;
- `mac-captura` y `mac-emojis`;
- lo de iCloud con el `rclone` oficial;
- las unidades de usuario habilitadas para todos.

Los otros 22 `instalar*.sh` todavía son solo de usuario. Están en 7.

## 4. Lo que se instala en cada máquina (los drivers)

`drivers-mac.sh` corre en la instalación, después de copiar el sistema:
- **qué equipo es** lo saca de `/run/mint-macos/equipo.json`, de la sesión en vivo. Lo escribe
  `mint-macos-equipo`, la regla del 18-10: nadie más lee `/sys/class/dmi` ni `lspci`;
- **la tarjeta de red** sale del campo nuevo `red` de ese archivo (`rust/equipo/src/red.rs`).

Instala desde el pool de la ISO (`/cdrom`, montada en el destino como `/media/cdrom`), sin internet:

| Si… | Instala | Por qué |
|---|---|---|
| hay un Broadcom `14e4:43xx` | `bcmwl-kernel-source` (con dkms, headers y gcc, del pool de Mint) | La misma regla de `instalar-todo.sh`, probada en la MacBook5,1 (BCM4322) |
| `tipo` es `mac` | `mbpfan` habilitado, y `applesmc` y `coretemp` en `/etc/modules-load.d/sapos-mac.conf` | El abanico se regula con la temperatura |
| `tipo` es `mac` y el teclado es `us` | los acentos con ⌥ (`macbook/acentos-option.sh`, sobre keyd) | Lo mismo que el paso 5 de `instalar-todo.sh` |

Lo que hace en cada caso queda en el registro con el prefijo `sapos:`.

Los equipos de prueba:
- **MacBook5,1** (2008): BCM4322 y NVIDIA 9400M (nouveau);
- **Mac mini Late 2012**: BCM4331 y HD 4000;
- **iMac Intel**: Broadcom o Atheros (ath9k, que viene en el kernel).

**Fuera de alcance**, anotado:
- la FaceTime HD de PCIe (facetimehd), que no está en los repos de Ubuntu;
- el firmware del Bluetooth BCM20702, que no está en linux-firmware.

## 5. El final de la instalación (en el destino)

Después de copiar el sistema, en este orden:
1. `machineid`, `fstab`, `locale`, `keyboard`, `users`, `displaymanager` (lightdm, con la sesión que se
   escogió) y `hwclock`;
2. **drivers** (4);
3. `initramfs` y `grubcfg`, con `quiet splash`. Lo de `tema/arranque/silencio.sh` ya viene en la imagen;
4. `bootloader`: `grub-efi-amd64` con `installEFIFallback: true`. Las Mac viejas arrancan
   `/EFI/BOOT/BOOTX64.EFI`; el NVRAM de una de 2008 no es de fiar;
5. **el disco en el Startup Manager**: `icono-disco.sh` en la EFI del destino, con el nombre «sapOS»;
6. **quitar lo del vivo**: `calamares`, `sapos-instalador`, `casper` y lo de
   `casper/filesystem.manifest-remove` de Mint que esté instalado;
7. **el registro** a `/var/log/sapos-instalacion.log`.

## 6. Decisiones

### 6.1 La cuenta del usuario: en Calamares (recomendado), no en un Setup Assistant

En la Mac, el instalador no crea la cuenta. La crea el **Setup Assistant** en el primer arranque, con
`Setup Assistant.app`, verificado en CoreServices de 10.15.8.

**Recomiendo crearla en Calamares (`usersq`) por ahora**, con la cara de «Create a Computer Account». La razón:
- sapOS no tiene Setup Assistant;
- hacerlo bien es otro proyecto: una sesión antes del login, un ayudante de root que cree la cuenta, el modo
  OEM de Calamares y el país, el teclado y la red otra vez;
- `usersq` es probado y deja la máquina usable en la primera vuelta.

El Setup Assistant puede venir después sin tocar lo demás. Calamares tiene `oemid` y el modo OEM para eso.

### 6.2 El disco: el módulo `partition` de siempre (recomendado) antes que una pantalla propia

La pantalla de Calamares no se parece a «Select a Destination»: es una lista de discos, y no los íconos en
fila. Para que se parezca hace falta una página QML propia y un módulo de Python que particione y llene
`partitions` en `GlobalStorage`, igual que `FillGlobalStorageJob`.

Eso no se puede probar sin una máquina virtual, y en esta Mac mini no hay qemu ni sudo.

**Recomiendo** dejar `partition` (borrar el disco entero) para la primera ISO. La pantalla propia viene cuando
haya dónde probarla.

### 6.3 Lo que falta saber de José

- **Las capturas del instalador de Catalina**: abrir cualquier .pkg en su Mac y capturar cada paso, y de
  Recovery (⌘R), la ventana de utilidades y los menús. Con eso, lo «hipótesis» de arriba pasa a verificado.
- **La URL de «Get Help Online».**
- **El logo de sapOS: decidido (José, 11-11-2026).** Las dos ISO usan el mismo, la manzana verde con el logo de Mint
  (`icono-arranque/icono-disco.png` en Data, `LOGO_SAPOS` de construir.sh; es un recurso y no va al repo): el ícono del
  disco, el logo de Calamares y, en la pública, el del menú de la barra. José lo decidió sabiendo que el dibujo usa la
  silueta de la manzana de Apple y el logo de Linux Mint, que son marcas de otros: riesgo conocido y aceptado. Sin el
  archivo, la memoria sale con un ícono del tema del sistema. Íconos no se inventan.

## 6b. El arranque del sistema instalado: el rescate y un límite

- **El rescate.** GRUB va escondido y en 0 s (silencio.sh y `sapos-arranque.sh`): su menú no se alcanza con Shift o
  Esc en el EFI de la MacBook5,1 (ni se dibuja el modo gráfico de GRUB; Arranque, 12-11-2026). El camino de rescate es
  el del cargador de Arranque, probado en la MacBook: **Shift sostenida al encender = consola de rescate; G = el menú
  de GRUB**. Si eso no sirve, la memoria «Install sapOS». La entrada «sapOS (rescate: initramfs completo)» de
  `/etc/grub.d/40_custom` es un respaldo de Infra, no un camino de usuario.
- **Límite conocido: un guion fijo de ~4 s al principio.** Es el cursor de la consola del firmware de Apple
  (EFI 1.1, Boot ROM MB51.007D.B03, la última de la MacBook5,1), antes de que cargue nada de Linux; lo confirmó
  rEFInd. Es el piso con este firmware.

## 7. Lo que falta pasar a modo sistema

**Este es el hueco grande para que sea «estable y usable».** Mientras estos instaladores no carguen `lib/destino.sh`,
el sistema instalado desde la ISO trae todos los programas de sapOS (de los `.deb`) pero **no su escritorio**: ni el
tema, ni los applets de Cinnamon (menú Apple, menú global), ni el Dock configurado, ni la pantalla de inicio de sapOS
activada. Cada uno que pase entra solo en `mint-macos-escritorio` (`armar-debs.sh` los encuentra por `lib/destino.sh`).

Para que el sistema instalado quede usable sin nada en el home, cada uno de estos tiene que cargar
`lib/destino.sh` y entrar en `mint-macos-escritorio`. Los de root (`*-root.sh`) ya instalan en el sistema; solo
falta que se puedan correr sobre una raíz falsa. El estado al día está en la tabla de `install-sapos/LEEME.md`.

`aplicaciones`, `avisos`, `extensions`, `fynder/instalar-fynder.sh`, `fynder/instalar-iconos-nube.sh`,
`herramientas/visor-nib`, `instalar.sh`, `launchpad`, `login`, `menu-global`, `nativo`, `perfiles`,
`polkit`, `settings` (y sus `-root`), `tema/arranque` y `tema`.

## 8. Cómo se prueba

- **Sin root, aquí:**
  - las páginas QML en Xvfb con `qmlscene` y unos módulos `io.calamares.*` de mentira (`pruebas/qml/`);
  - los programas de Vala en Xvfb;
  - `bash -n` y `shellcheck`;
  - `drivers-mac.sh --simular` con un `equipo.json` de muestra;
  - `armar-debs.sh --prueba`.
- **Con Infra (sudo):** `construir.sh` arma la ISO en `/media/jmalena/Data/mint-macos-imagen`.
- **En la MacBook5,1:**
  - grabar con `dd` y arrancar con ⌥;
  - instalar;
  - revisar el Wi-Fi, el abanico, `apt update` contra la casa y que no haya nada en `~/.local/bin`.
