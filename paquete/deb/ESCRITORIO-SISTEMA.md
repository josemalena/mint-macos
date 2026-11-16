# El escritorio de sapOS en modo sistema (mint-macos-escritorio)

Objetivo, en palabras de José (11-11-2026): «solo actualizar el repo apt y el installer hasta lograr una versión estable
y usable». Para eso, un sapOS instalado desde la ISO tiene que darle a **cada usuario, también a los que se creen
después**, el escritorio completo de mint-macos **sin copias en el home**, y `apt upgrade` tiene que actualizarlo todo.

`paquete/deb/armar-debs.sh` arma `mint-macos-escritorio` corriendo, sobre una raíz falsa, cada `instalar*.sh` que carga
`lib/destino.sh`, con `MINT_MACOS_DESTINO=sistema`. Cada uno tiene su bloque `if es_sistema; then … exit 0; fi` arriba: el
modo usuario, el que usan las máquinas de José, no cambia.

## Los mecanismos

| Qué | Dónde | Por qué así |
|---|---|---|
| Los valores por defecto de los esquemas fijos | `/usr/share/glib-2.0/schemas/zz_mint-macos.gschema.override` (`ajuste`) | Valen para todos los usuarios, y lo que el usuario cambie gana. **«zz_»**: glib aplica los override por orden de nombre y el último gana. Con el «90_» de antes ganaba `mint-artwork.gschema.override`, que pone el tema, los íconos y los botones de Mint. |
| Lo mismo para los esquemas de Fynder y Muelle | `/usr/local/share/glib-2.0/schemas/zz_mint-macos.gschema.override` | Un override solo vale en la carpeta donde está su esquema. |
| Las rutas que un override no alcanza (esquemas reubicables) | La base de dconf de sistema `/etc/dconf/db/mint-macos.d/50-mint-macos` (`ajuste_ruta`, `ajuste_ruta_lista`, `cargar_dconf`) y el perfil `/etc/dconf/profile/user` (`user-db:user`, `system-db:mint-macos`) | Es para el Dock (`/org/mintmacos/muelle/docks/dock1/`) y los atajos propios (`custom-keybindings/customN`). Mint no trae el perfil `user`, y si otro paquete lo pone, se le agrega la línea. El `dconf update` lo hace `escritorio.postinst`. |
| Lo que arranca al entrar | `/etc/xdg/autostart` | |
| Esconder el autoarranque de otro paquete, solo en una sesión | `/etc/xdg/xdg-cinnamon/autostart` (y `xdg-xfce`) | `XDG_CONFIG_DIRS=/etc/xdg/xdg-cinnamon:/etc/xdg`, medido en la sesión de José. Tapa el archivo de `/etc/xdg/autostart` sin tocarlo. |
| Las unidades de usuario | `/usr/local/lib/systemd/user`, habilitadas con `systemctl --global` | |
| Las unidades de sistema | `/usr/local/lib/systemd/system` | `/Applications`. |
| Los programas, los applets, las extensiones, los temas | `/usr/local/bin`, `/usr/local/lib/mint-macos`, `/usr/share/cinnamon/{applets,extensions}`, `/usr/share/themes`, `/usr/share/icons` | Cinnamon busca applets y extensiones solo en `/usr/share/cinnamon` y en el home. |
| Activar un residente o la versión en Vala para todos | `/usr/local/share/mint-macos/activo/<nombre>` (`marcar_activo`) | Los lanzadores aceptan el marcador del usuario o este. |
| Lo que el programa solo lee del home | `escritorio/primera-sesion.sh` (ver abajo) | Es el último recurso. `/etc/skel` no se usa: no llega a los usuarios que ya existen ni se actualiza. |

Los lanzadores (`mac-*-lanzar`, `captura.sh`, `forcekill.py`, el applet del menú Apple, `mac-launchpad`, `mac-settings`,
`mint-macos-polkit`) buscan primero el binario del home y después el de `/usr/local/bin`. En un sapOS no hay copias en el
home: usan el de apt.

### Lo que va en el home (`escritorio/primera-sesion.sh`)

Solo tres cosas, y cada una porque el programa no lee otro lugar:

| Paso | Qué | Cuándo |
|---|---|---|
| `--keyd` | `~/.config/keyd/app.conf` | Antes de arrancar `keyd-application-mapper`, que es su autoarranque. Se actualiza si el usuario no lo cambió (se guarda la suma de lo que se puso). |
| `--dock` | Los lanzadores del Dock en el orden de la Mac (`tema/plank/configurar.sh` con `PLANK_SOLO_LANZADORES=1`) | Antes de arrancar Muelle, y solo si la carpeta no existe. Si Muelle la encuentra vacía, la llena con sus genéricos (`ItemFactory.make_default_items`). Los ajustes del Dock salen de la base de sistema. |
| `--sesion` | El formato del reloj de la barra | Cinnamon crea el `.json` de cada applet en el home al cargarlo. Se hace una vez por versión del paso. |

## El inventario de los `instalar*.sh`

| Instalador | En el home (modo usuario) | En el sistema (modo sistema, este trabajo) | dconf / gsettings |
|---|---|---|---|
| `instalar.sh` (el de arriba) | Llama a los demás. Fynder (`mimeapps.list`, `nemo-autostart.desktop`) y el autoarranque del Dock | Llama a `install.sh` y a `cinnamon/barra.sh` en modo sistema. `/etc/xdg/mimeapps.list`. `nemo-autostart.desktop` en `/usr/local/share/applications`, que va antes que `/usr/share` en `XDG_DATA_DIRS`. El Dock y `primera-sesion` en `/etc/xdg/autostart`. | Los ajustes del Dock (`icon-size` 56, `zoom` 170, `position`, `alignment`, `hide-mode`, `lock-items`, `monitor`), en la base de sistema |
| `install.sh` (no se llama `instalar`: lo llama `instalar.sh`) | Applets, keyd `app.conf` y su autoarranque, kitty, zsh, VS Code, Ulauncher, y llama al menú global, a capturas y a `/Applications` | Applets en `/usr/share/cinnamon/applets`; los atajos de `cinnamon/keybindings.dconf`, con `/usr/local/bin`; keyd por `primera-sesion --keyd`. kitty, zsh, VS Code y Ulauncher son de cada usuario: no van. | `/org/cinnamon/desktop/keybindings/` completo (`custom0`…`custom7`, `media-keys`, `wm`) |
| `cinnamon/barra.sh` | `org.cinnamon` y el `.json` del reloj | Lo mismo en el override; el reloj, por `primera-sesion --sesion` | `panels-enabled`, `panels-height`, `enabled-applets`, `antialiasing` |
| `extensions/instalar.sh` + `magiclamp.sh` | `~/.local/share/cinnamon/extensions` | `/usr/share/cinnamon/extensions` (Magic Lamp bajada y verificada por su árbol, con los parches). Sus ajustes son los de la extensión (verificado: 0, 350, 20 y 20). | `enabled-extensions` |
| `tema/instalar.sh` | `~/.themes`, `~/.local/share/icons`, las fuentes y el fondo de la Mac, kitty | Constanza (16 variantes y el tema del Dock) en `/usr/share/themes` y `/usr/local/share/plank/themes`, y los íconos en `/usr/share/icons`, **sin nada de la Mac** (`MINT_MACOS_SIN_MAC=1`): Inter, los semáforos de Mojave, Adwaita y el cursor de Mint | `gtk-theme`, `icon-theme`, `font-name`, `theme`, `button-layout`, `titlebar-font` (Cinnamon y GNOME); `theme` del Dock |
| `menu-global/instalar.sh` | `.xsessionrc`, `environment.d`, la unidad, el servicio de D-Bus, `user.js` de Firefox y Thunderbird | La unidad para todos, el servicio de D-Bus en `/usr/local/share/dbus-1`, `/etc/X11/Xsession.d/95mint-macos-menu-global`, `/usr/local/lib/environment.d`, y las preferencias de sistema de Firefox y Thunderbird | `org.appmenu.gtk-module blacklist`; `global-menu` de Fynder |
| `nativo/instalar.sh` | Los binarios (compila), los lanzadores, los `.desktop` | Los binarios vienen en `mint-macos-nativo`. Aquí van `emojis.py`, `mac-emojis`, los `.desktop` (App Store, Activity Monitor, Disk Utility), los marcadores de sistema (ventanas, preferencias, Launchpad y capturas, como los tiene José) y el residente `mac-ventanas` al entrar | — |
| `launchpad/instalar.sh` | `mac-launchpad`, el `.py`, el residente, el lanzador y el atajo | Lo mismo en `/usr/local` y `/etc/xdg/autostart`; ⌥⌘L como `custom8` | `custom8` y `custom-list` (va después de `instalar.sh` en el orden de `armar-debs.sh`) |
| `settings/instalar.sh` | System Preferences en Python, `mac-settings`, el residente y el lanzador | Lo mismo en `/usr/local`, sin los íconos de la Mac | — |
| `polkit/instalar.sh` | El agente y su supervisor, y `--activar` | Lo mismo para todos, activo en Cinnamon como lo tiene José (`enable-polkit-agent=false`; el de GNOME escondido en `xdg-cinnamon`). Si se cae tres veces, el supervisor devuelve el de Cinnamon. | `enable-polkit-agent` |
| `avisos/instalar.sh` | `avisos.service` y `mintreport` escondido | `avisos.service` para todos; `mintreport` escondido en `xdg-cinnamon` | — |
| `aplicaciones/instalar.sh` | Las unidades de usuario que arman `/Applications` (del usuario) y las AppImages | `/Applications` de root, creada por tmpfiles.d y armada por `mint-macos-aplicaciones.{service,path}` de sistema, con la configuración en un HOME propio (`/usr/local/share/mint-macos/aplicaciones`). **Las AppImages no.** | — |
| `perfiles/instalar.sh` | Genera los perfiles (con textos de Apple), `mint-macos-version` y su autoarranque | Solo el comando y el autoarranque. Los perfiles no van en un `.deb`. | — |
| `login/instalar.sh` (root) | `slick-greeter-mac.conf` con la SF, el fondo de la Mac y WhiteSur; activación | La configuración con el fondo de Mint, Constanza e Inter; la carpeta de fondos por tmpfiles; `login-mac-revertir`; activa (`LOGIN_ACTIVAR=0` la deja sin activar). El escritorio depende del greeter. | — |
| `escritorio/instalar-xfce.sh` (nuevo) | — | xfconf por defecto en `/etc/xdg/xdg-xfce`: Constanza, xfwm4 con los semáforos a la izquierda, y la sesión sin `xfce4-panel`. La barra es `mac-barra-instalador --escritorio`. **Hipótesis**: que xfconf lea `xdg-xfce` falta probarlo en una sesión de Xfce. | — |
| `escritorio/instalar-terminal.sh` (nuevo) | — | Una sola «Terminal»: `xfce4-terminal.desktop` con `Name=Terminal` en `/usr/local/share/applications` (tapa al de `/usr/share`), así sale en Ulauncher y en `/Applications/Utilities`; `TerminalEmulator=xfce4-terminal` en `/etc/xdg/xdg-xfce/xfce4/helpers.rc` (el ⌃⌥T de Xfce). `gnome-terminal` queda oculta por su propio `OnlyShowIn=GNOME;Unity;`. | `org.cinnamon.desktop.default-applications.terminal` `exec`, `exec-arg` (el ⌃⌥T de Cinnamon) |
| `escritorio/instalar-raton.sh` (nuevo) | — | «Scroll direction: Natural» por defecto: `NaturalScrolling` de libinput para ratón y trackpad en `/usr/share/X11/xorg.conf.d/41-mint-macos-natural.conf` (vale en el login, Xfce y Cinnamon). **Hipótesis** hasta probarlo en la ISO arrancada. | `natural-scroll` de `org.cinnamon.desktop.peripherals.mouse` y `.touchpad` (lo aplica csd-mouse y lo lee la casilla de System Preferences). **Pendiente:** en Xfce nadie aplica esa clave: la casilla sale marcada, pero cambiarla no surte efecto hasta que el panel cambie también el dispositivo |
| `tema/arranque/instalar-sistema.sh` (nuevo) | — (en una máquina a mano lo pone `silencio.sh`) | El arranque de sapOS de `sapos-arranque.sh`, lo que dejaron andando Infra y Arranque en la MacBook5,1: el drop-in de GRUB `95-sapos-video.cfg` (la salida y el modo de `/sys/class/drm` al correr update-grub; sin KMS, la tabla de modelos por `equipo.json`; si no, solo `gfxpayload=keep`), el initramfs (`MODULES=dep` fuera de un chroot, el hook sin el firmware GSP, nouveau y Plymouth en `init-top`), lightdm sin negro (`91-sapos-sin-parpadeo.conf`), Plymouth con `--retain-splash`, `sapos-sin-wall.service`, `sapos-initramfs-a-medida.service` (una vez, en el primer arranque), `90-sapos-consola.conf`, el disco en idle para siete servicios que no llevan al login (`90-sapos-ceder-disco.conf`, fwupd incluido), `/var/log/dmesg` del búfer del kernel y no de todo el journal (`dmesg.service.d/90-sapos-sin-journal.conf`), fwupd-refresh.timer sin ponerse al día al arrancar (`90-sapos-no-al-arrancar.conf`), lightdm en VT1 con la última imagen de Plymouth (`minimum-vt=1` y `lightdm.service.d/90-sapos-consola-de-plymouth.conf`; la consola en Ctrl+Alt+F2) y `sapos-afinar-servicios.service` (una vez: apaga e2scrub_reap y lvm2-monitor sin LVM, gpu-manager sin NVIDIA privativo ni híbridos, switcheroo-control con una sola GPU y ModemManager sin módem; los anota en `/var/lib/sapos/servicios-apagados`; `afinar-servicios.sh --deshacer` los vuelve a encender). El initramfs lo rehace el trigger `update-initramfs` (`escritorio.triggers`). **Hipótesis hasta la VM y la MacBook**: que el chroot de Calamares deje «most» y el servicio lo achique en el primer arranque. | — |
| `gestos/instalar.sh` (nuevo) | `~/.local/lib/mint-macos/gestos.sh` y su autoarranque | `gestos.sh` en `/usr/local/lib/mint-macos` y `mint-macos-gestos.desktop` en `/etc/xdg/sapos-xfce/autostart` (solo Xfce); el `touchegg.desktop` del paquete tapado con `Hidden=true`. `gestos.sh` escribe `touchegg.conf` desde `~/.config/mint-macos/gestos.conf`, arranca el cliente y lo termina cuando se va su `xfce4-session`. | — |
| `escritorio/instalar-sonidos.sh` (nuevo) | — | Sin los sonidos de Mint: login, logout, USB, notificación, cambio de escritorio y mosaico | `org.cinnamon.sounds` `*-enabled` |
| `capturas`, `apariencia`, `appleid`, `calendario`, `monitor`, `tienda` | — | Ya estaban en modo sistema (`fa938d6` y antes) | — |
| `icloud/instalar.sh` | — | Ya estaba. **Cambio:** las nubes ya no quedan habilitadas para todos (`nube.sh plantilla`); se habilitan al conectar la cuenta (`nube.sh activar`). `NUBE_PARA_TODOS=1` deja lo de antes. | — |
| `ayudante/instalar.sh` | — | **Fuera del paquete**: el residente `mac-ventanas` lo reemplazó y en sapOS va activo | — |
| `apfs/instalar-fsapfs.sh` | — | Es `mint-macos-fsapfs` | — |
| `fynder/instalar-fynder.sh` | Compila Fynder en `~/.local` | Es `mint-macos-fynder`: no hace falta | — |
| `fynder/instalar-iconos-nube.sh` | Los íconos de Google Drive y OneDrive (marcas) | **No va**: son marcas de Google y Microsoft | — |
| `tema/arranque/instalar.sh` (root) | Plymouth con la manzana de la SF | **No va**: la manzana es de Apple. El arranque sin texto (`tema/arranque/silencio.sh`) falta pasarlo a modo sistema. | — |
| `settings/*-root.sh` | — | Son `mint-macos-servicios` | — |
| `herramientas/visor-nib/instalar.sh` | — | Herramienta de desarrollo: no va | — |
| `install-sapos/instalar-todo.sh`, `paquete/instalar-aqui.sh` | El instalador por memoria | Quedan para las máquinas instaladas a mano; con la ISO no se usan | — |

## Cómo se prueba sin root

- `armar-debs.sh --prueba` y `revisar-debs.sh`.
- `apt-get -s` con los `.deb`.
- Los `.deb` desempacados en una raíz falsa, revisando que ningún archivo vaya a `/home`.
- La base de dconf: `dconf compile` del keyfile.
- La prueba de efecto: un perfil `user-db:user` + `file-db:<la base compilada>` con `DCONF_PROFILE=`, y los esquemas con
  el override compilados en una carpeta aparte (`GSETTINGS_SCHEMA_DIR=`). Así `gsettings get` muestra lo que vería un
  usuario nuevo.
