# Disk Utility (`mac-disk-utility`): el diseño

La pide el instalador de sapOS (Erase y Partition antes de instalar) y reemplaza a Discos de GNOME en
`/Applications/Utilities`. Es la Disk Utility de Catalina 10.15.8 sobre udisks2.

## De dónde sale cada cosa

**Verificado** (fuente al lado):

- **Los menús** File, Edit, Images, View, Window y Help, con sus atajos. Fuente: `MainMenu.nib` de Disk Utility 10.15.8,
  exportado en `~/.local/share/mint-macos/visor-nib/catalina/Disk Utility.app/json/MainMenu.json`.
  Un ⌘E sale dos veces en el nib (Eject y «Use Selection for Find»): se queda en Eject.
- **Las medidas** del panel de la derecha, de Erase, de First Aid, de la hoja de progreso, de Partition y de Info. Fuente:
  los nib `SUVolumeWorkspaceViewController`, `SUDeviceWorkspaceViewController`, `SUEraseSheetController`,
  `SUFirstAidSheet`, `SUBaseProgressSheet`, `SUPartitionSheetController` y `SUInfoWindowController`. Cada archivo .vala
  dice en su cabecera cuáles usa.
- **Los textos.** Fuente: `en.lproj/Localizable.strings` de Disk Utility 10.15.8, convertido a
  `~/.local/share/mint-macos/referencias/disk-utility-catalina/Localizable-en.json`. Por ejemplo:
  - «Erase “%@”?» y «Erasing “%@” will permanently erase all data stored on it. You can’t undo this action.»;
  - «Run First Aid on “%@”?»;
  - «Partition device “%@”?» y las listas «This partition will be added/removed»;
  - «Disks with Master Boot Record partition maps can’t be partitioned.»;
  - «This operation can’t be performed, because you can’t unmount the startup volume.»;
  - Internal, External y Disk Images;
  - los nombres de formato y de esquema.
- **Los glifos de la barra** (First Aid, Partition, Erase, Restore, Mount, Info y la barra lateral). Fuente: los PNG de la
  misma exportación. Son arte de Apple: `recursos.sh` los copia a `~/.local/share/mint-macos/disk-utility` y nunca van al
  repo. Sin ellos se usan los íconos simbólicos del tema.
- **Los íconos de los discos** salen de los nombres del tema:
  - `drive-harddisk` para el interno;
  - `drive-harddisk-usb` para el externo;
  - `drive-removable-media` para el removible y para la imagen de disco;
  - `media-optical` para el óptico.

  El tema de mint-macos les pone los .icns de la Mac (`tema/iconos/finder.py`).

**Hipótesis.** La ventana principal de Disk Utility no tiene nib: se arma en código. Hace falta **una captura de Catalina**
de la ventana con un volumen elegido, otra con un disco y otra con View abierto. Lo que se hizo de memoria:

- **La barra.** A la izquierda, la barra lateral y View. A la derecha, Volume (+ −), First Aid, Partition, Erase, Restore,
  Mount/Unmount e Info, cada uno con su nombre debajo. Los nombres sí están en Localizable.strings.
- **La barra lateral.** Las secciones Internal / External / Disk Images y, con «Show Only Volumes», los volúmenes sueltos.
  Un disco sin volúmenes se ve igual. Los volúmenes sin montar van en gris, y los externos montados llevan ⏏.
- **El nombre del disco:** el modelo seguido de « Media», por ejemplo «WDC WDS500G2B0A-00SM50 Media».
- **La descripción:** «USB External Physical Volume • ExFAT». Las dos mitades son de Localizable; el «•» que las une, no.
- **El orden de la tabla de datos.**
  - Volumen: Mount Point / Type, Capacity / Owners, Available / Connection, Used / Device.
  - Disco: Location / Capacity, Connection / Child count, Partition Map / Type, S.M.A.R.T. status / Device.
- **La barra de uso.**
  - Los colores: azul para lo usado y vacío para lo libre; en el disco, un color por partición.
  - Lo que se enseña de un volumen sin montar: una sola franja gris, «Not Mounted».
- **Los textos nuestros**, que no tienen clave en Localizable:
  - «Partition process is complete/has failed. Click Done to continue.» (hecho como el de Erase);
  - las líneas de «Show Details»;
  - las del modo de prueba.

  En la hoja de Partition se quitó «Drag the resize control or» del texto de la Mac, porque esta versión no tiene esa
  agarradera.

## El formato de Linux: «Linux Extended (Journaled)»

ext4 no existe en la Mac. Se escogió «Linux Extended (Journaled)» por tres razones:

- es el mismo patrón de «Mac OS Extended (Journaled)»;
- dice la verdad: ext significa *extended* y ext4 tiene diario;
- quien viene de la Mac reconoce el formato de su sistema.

ext2 se enseña como «Linux Extended», y ext3 igual que ext4. Erase y Partition ofrecen, en este orden:

1. Linux Extended (Journaled);
2. ExFAT;
3. MS-DOS (FAT).

APFS y Mac OS Extended **solo se leen**, con fsapfs y hfsplus: no se crean. NTFS se enseña, pero no se crea.

Al formatear:

- **ext4** se hace con `take-ownership`, para que la raíz del disco sea del usuario que lo borró, como en un disco de la Mac;
- **MS-DOS (FAT)** lleva el nombre en mayúsculas y de 11 caracteres como máximo;
- **ExFAT** admite 15 caracteres y **ext4**, 16 bytes.

## Cómo está hecho

- **Vala y GTK3**, como el resto de `nativo/`. Hablan con **udisks2 por D-Bus directo**, con GDBus y sin libudisks2, así
  que no hace falta `libudisks2-dev`. No lleva ayudante en Rust: udisks ya hace todo lo de esta versión y su polkit pide la
  clave con mac-polkit, como la Mac:
  - `Block.Format`;
  - `PartitionTable.CreatePartitionAndFormat`;
  - `Partition.Delete`;
  - `Filesystem.Mount`, `Unmount`, `Check` y `Repair`;
  - `Drive.Eject` y `PowerOff`;
  - `Loop.Delete`;
  - `Manager.CanCheck` y `CanRepair`.
- **Los archivos:**

  | Archivo | Qué tiene |
  |---|---|
  | `du_motor.vala` | El modelo (Unidad, Volumen) y las órdenes |
  | `du_guardas.vala` | Lo que no se toca |
  | `du_formatos.vala` | Nombres y tipos |
  | `du_detalle.vala` | El panel de la derecha |
  | `du_hojas.vala` | Erase, First Aid, el progreso, los avisos e Info |
  | `du_particion.vala` | Partition y su pastel |
  | `du_menus.vala` | Los menús |
  | `du_ventana.vala` | La ventana |
  | `du_main.vala` | El arranque y las órdenes de prueba |

- **Erase de un disco entero:**
  1. tabla nueva (GUID Partition Map o Master Boot Record);
  2. una sola partición desde 1 MiB, que deja 1 MiB libre al final para la copia de la tabla GUID.

  No crea la partición EFI de 200 MB que pone la Mac: el instalador hace la suya.
- **First Aid:**
  1. desmonta;
  2. revisa (`Check`);
  3. si hace falta y el formato se puede reparar, repara (`Repair`);
  4. vuelve a montar si estaba montado.

## Las guardas (en el motor, no solo en los botones)

1. **El disco del sistema no se borra ni se particiona.** Es el que tiene montado `/`, `/boot`, `/boot/efi` o `/home`, el de
   la memoria del sistema en vivo (`/cdrom`, `/run/live/medium`, `/isodevice`) y el de una swap activa en una partición.
   - Se lee de `/proc/self/mountinfo` y se sigue por sysfs hasta el disco entero: partición → disco, y los «slaves» de LVM,
     LUKS o md. Vale también con el sistema cifrado.
   - Los botones salen en gris y, además, `revisar()` se niega en el motor. El volumen de arranque no se desmonta: lo dice el
     texto de la Mac.
2. **El modo de prueba** se activa con `MINT_MACOS_DU_SOLO_LOOP=1` o con `--solo-loop`.
   - La lista solo trae dispositivos loop y el motor se niega a tocar otra cosa.
   - A udisks se le pasa `auth.no_user_interaction`: si hiciera falta la clave, la orden falla en vez de abrir el diálogo.
   - `--hacer` (las órdenes sin ventana) solo funciona en este modo o contra un bus de prueba.

## Las pruebas

| Prueba | Qué hace |
|---|---|
| `pruebas/correr.sh BINARIO` | 30 comprobaciones contra `udisks-falso.py`, un udisks2 de mentira en un bus propio: las guardas, Erase (volumen y disco), Partition, First Aid con reparación, Mount y Unmount, Eject y la tabla MBR. Es el caso 143 |
| `pruebas/loop-real.sh BINARIO` | Contra el udisks de verdad, con un loop de 64 MB armado ahí mismo y siempre en modo loop. Solo hace lo que **no deja un sistema de archivos**: la tabla GUID y la MBR, una partición vacía, borrarla y soltar el loop |
| `pruebas/capturas.sh BINARIO CARPETA` | Las capturas en Xvfb contra el udisks falso, con un bus de sesión propio (`bus-de-prueba.conf`, sin servicios que se activen solos) |

**Por qué no se prueba con un loop de verdad nada que cree un sistema de archivos.** gvfs automonta los loop que armó el
mismo usuario (`gvfsudisks2volume.c`: «Also automount loop devices set up by the user himself»). Con `automount-open`, que
es como lo tiene José, csd-automount monta el volumen y abre una ventana de Fynder en la pantalla.

## Lo que falta (después de esta versión)

- **Partition:**
  - achicar o agrandar una partición que ya existe (`Filesystem.Resize` + `Partition.Resize`, con la agarradera del pastel);
  - partir en dos una partición con datos (lo que hace + en la Mac);
  - Rename en la hoja.
- **Restore**, y File ▸ New Image / Open Disk Image… (`Manager.LoopSetup` con el descriptor del archivo) y el menú Images.
- **File ▸ Rename** y el nombre editable en el panel (`Filesystem.SetLabel`), Enable Journaling, Change Password… y RAID.
- **Security Options…** (borrado de varias pasadas): udisks solo tiene `erase=zero`.
- **Volúmenes cifrados (LUKS):** se ven como «Encrypted (LUKS)». Falta abrirlos (Mount con clave) y enseñar el volumen de
  adentro.
- **Info:** la tabla completa de la Mac (las claves `kSKEI*` de Localizable).
- **La ayuda (?)**, Show Toolbar y Customize Toolbar….
- **Partition en discos MBR:** la Mac no lo hace y aquí tampoco (se le dice al usuario con el texto de la Mac). Hay que
  borrar como GUID primero.
