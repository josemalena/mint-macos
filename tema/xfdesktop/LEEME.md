# Parche de xfdesktop: el clic derecho en el fondo abre el menú del Finder

`0001-clic-derecho-menu-de-fynder.patch` toca `src/xfce-desktop.c`, `src/xfce-desktop.h` y `src/xfdesktop-icon-view.c` de
xfdesktop 4.18.1 (el paquete xfdesktop4 4.18.1-1build3 de Ubuntu noble, el de Mint 22 «zena»). José autorizó «xfdesktop con
parches» el 12-11-2026.

- El clic derecho (o ⇧+clic) sobre el **fondo** del escritorio, con íconos o sin ellos, ya no arma el menú de xfdesktop
  enseguida: le pregunta a `org.xfce.Thunar` por D-Bus si tiene la acción `fynder-menu-escritorio` (org.gtk.Actions.Describe),
  de forma asíncrona, con un tope de 150 ms y sin autoarranque.
- Si contesta (es Fynder, fynder-thunar): `Activate("fynder-menu-escritorio")` y Fynder abre en el puntero el menú del Finder de
  Monterey (New Folder, Get Info, Change Desktop Background…, Clean Up).
- Si no contesta a tiempo, no está o es el Thunar del sistema: el menú de siempre. El escritorio nunca se queda esperando.
- El clic derecho sobre un **ícono** sigue con el menú de xfdesktop (parte 9 de fynder-thunar).

0003 reemplaza la pregunta por D-Bus de 0001 (ver abajo): con 0001 sola, el menú no salía con el botón apretado.

## 0002 — el escritorio no sale negro mientras carga

`0002-fondo-antes-del-map.patch` (sobre 0001) toca `src/xfce-desktop.c`: en el realize, antes del primer map, la ventana del
escritorio toma de fondo X el pixmap de la raíz (`_XROOTPMAP_ID`, lo deja el arranque de sapOS) o, si no hay, el gris #3D3D3D.
Probado en Xvfb: sin el parche el primer cuadro es negro; con él, el pixmap de la raíz. Ojo: si la imagen de fondo configurada no
existe, xfdesktop pinta después su color de fondo (azul muy oscuro, 21,34,51): eso es la configuración del fondo, no este parche.
Versión: 4.18.1-1build3+fynder2 (0001 + 0002).

## 0003 — el menú de Fynder lo abre xfdesktop; el disco con su etiqueta

`0003-menu-de-fynder-y-nombre-del-disco.patch` (sobre 0002) toca `src/xfce-desktop.c` y `src/xfdesktop-special-file-icon.c`.
Necesita fynder-thunar -11 o posterior.

- Fynder publica el menú del fondo del escritorio como GMenuModel en `org.xfce.Thunar`, `/org/xfce/Thunar/menus/escritorio`,
  con las acciones `app.fynder-escritorio-*`. xfdesktop vigila el nombre en el bus, carga el modelo y las acciones apenas
  aparece Fynder, y en el clic arma el menú en su propio proceso y lo abre con el evento real, como su menú de siempre: apretar,
  arrastrar y soltar sobre un ítem lo escoge, como en la Mac. Lo que hace cada ítem corre en Fynder.
- Si al llegar el clic el modelo no está cargado (Fynder caído, arrancando, o el Thunar del sistema, que no lo publica): el
  menú de xfdesktop, sin esperas. Si Fynder se cae o se reinicia, se suelta y se carga otra vez.
- El ícono del sistema de archivos se llama como la etiqueta de `/` (`/dev/disk/by-label`, con los `\xHH` de udev), o
  «Macintosh HD» si no tiene. Fynder hace lo mismo en el lateral, la ruta y Get Info.
- Probado en Xvfb (15-11): Fynder caído, Fynder que aparece después, clic corto, apretar-arrastrar-soltar sobre New Folder,
  Fynder que se cae y vuelve, y Escape, clic afuera o soltar fuera del menú sin que quede agarre del puntero ni popup.

- 0004 (16-11): los nombres como el escritorio de Monterey, pintados por xfdesktop y no por el tema (José: «lo que se
  pueda hacer nativo y sin tema, se hace nativo»). Sin escoger: blanco seminegrita con sombra suave, sin fondo (el nombre
  del disco gris casi no se veía sobre el fondo claro). Escogido: píldora #1067DE (oscuro #0E5CCD) con texto blanco; sin el
  foco, #D0D0D0 con #666666. El ícono escogido no se tiñe: cuadro redondeado negro al 30 % detrás, 2 px más ancho por
  lado. Medidas de Mint-Macos en la iMac (escritorio-monterey-20261116). Probado en Xvfb sobre el rosado de la captura:
  sin escoger y escogido sin foco; la píldora azul (con foco) queda para prueba-b. Sin escoger, el nombre ocupa hasta dos
  líneas y, si no cabe, se corta por el medio y queda el final con la extensión («Un nombre d…l corte.txt»), como la Mac
  (+fynder5, pedido por José vía Planner el 16-11).

  La sombra (+fynder6, c43: «Macintosh HD» casi no se veía sobre lo claro): negra, 2 px abajo, difuminada con tres
  pasadas de caja de radio 4 y reforzada ×1.1, ajustada al perfil medido en escr-claro-sin (0.18 … 0.02 en 7 px debajo de
  las letras); el de xfdesktop da 0.18, 0.15, 0.11, 0.08, 0.06, 0.04, 0.02.

Versión: 4.18.1-1build3+fynder6 (0001 + 0002 + 0003 + 0004).

Receta (en una carpeta de trabajo, fuera del repo; formato 3.0 quilt, el parche va en debian/patches):

    curl -O http://archive.ubuntu.com/ubuntu/pool/universe/x/xfdesktop4/xfdesktop4_4.18.1-1build3.dsc   # y el .orig.tar.bz2 y el .debian.tar.xz
    dpkg-source -x xfdesktop4_4.18.1-1build3.dsc && cd xfdesktop4-4.18.1
    mkdir -p debian/patches && for f in <repo>/tema/xfdesktop/000*.patch; do cp "$f" debian/patches/"${f##*/00}"; done
    printf "01-clic-derecho-menu-de-fynder.patch\n02-fondo-antes-del-map.patch\n03-menu-de-fynder-y-nombre-del-disco.patch\n04-nombres-como-monterey.patch\n" > debian/patches/series   # con los nombres que se copien
    dch -v 4.18.1-1build3+fynder1 -D noble "clic derecho: menú de Fynder"
    dpkg-buildpackage -us -uc -b      # dependencias: dpkg-checkbuilddeps (en la Mac mini faltaban libgarcon-1-dev,
                                      # libgarcon-gtk3-1-dev y libthunarx-3-dev)
    # instalar xfdesktop4 y xfdesktop4-data; apt-mark hold xfdesktop4 xfdesktop4-data
    # vale al reiniciar xfdesktop (xfdesktop --quit; lo levanta la sesión) o en el próximo inicio de sesión

## 0005 — los íconos a la derecha y «Macintosh HD» arriba

`0005-escritorio-a-la-derecha.patch` (sobre 0004) toca `src/xfdesktop-icon-view.c` y `src/xfdesktop-file-icon-manager.c`.
Versión: 4.18.1-1build3+fynder7 (0001 a 0005). José, 17-11-2026: en la Mac los íconos van a la derecha, empezando arriba, y el
disco duro siempre arriba del todo, salvo que el usuario los mueva.

- Dónde salía la posición: sin archivo de posiciones (`~/.config/xfce4/desktop/icons.screenN-WxH.rc`), cada ícono toma el primer
  lugar libre según `gravity` (`/desktop-icons/gravity`, por defecto 0: arriba a la izquierda, bajando) y en el orden en que se
  agregan (discos, Trash, el sistema de archivos, Home y los archivos de ~/Desktop).
- Ahora `gravity` vale 2 por defecto (arriba a la derecha, bajando y luego hacia la izquierda), en el código y no en un xml:
  una cuenta nueva lo tiene sin más, y si /desktop-icons/gravity existe en xfconf se respeta (el diálogo de ajustes sigue
  escribiéndolo; sin valor, su combo enseña la primera opción aunque se use la 2).
- «Macintosh HD» (el sistema de archivos) se agrega primero, así que toma el primer lugar libre; con «Arrange» y «Sort» también va
  primero. Sus posiciones guardadas valen igual que las de cualquier ícono.
- Probado en Xvfb (17-11): cuenta sin posiciones guardadas (columnas desde la derecha, «Macintosh HD» arriba del todo) y cuenta con
  íconos movidos (nota.txt a la fila 4, columna 1; Carpeta-uno a la fila 2, columna 3; «Macintosh HD» en su lugar): se respetan.
  Ojo: una posición guardada fuera de la cuadrícula (fila 9 en una pantalla de 7) se descarta y el ícono toma el primer lugar libre,
  como en xfdesktop de siempre; si es la de otro ícono, lo desplaza.

