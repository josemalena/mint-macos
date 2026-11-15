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

## 0002 — el escritorio no sale negro mientras carga

`0002-fondo-antes-del-map.patch` (sobre 0001) toca `src/xfce-desktop.c`: en el realize, antes del primer map, la ventana del
escritorio toma de fondo X el pixmap de la raíz (`_XROOTPMAP_ID`, lo deja el arranque de sapOS) o, si no hay, el gris #3D3D3D.
Probado en Xvfb: sin el parche el primer cuadro es negro; con él, el pixmap de la raíz. Ojo: si la imagen de fondo configurada no
existe, xfdesktop pinta después su color de fondo (azul muy oscuro, 21,34,51): eso es la configuración del fondo, no este parche.
Versión: 4.18.1-1build3+fynder2 (0001 + 0002).

Receta (en una carpeta de trabajo, fuera del repo; formato 3.0 quilt, el parche va en debian/patches):

    curl -O http://archive.ubuntu.com/ubuntu/pool/universe/x/xfdesktop4/xfdesktop4_4.18.1-1build3.dsc   # y el .orig.tar.bz2 y el .debian.tar.xz
    dpkg-source -x xfdesktop4_4.18.1-1build3.dsc && cd xfdesktop4-4.18.1
    mkdir -p debian/patches && cp <repo>/tema/xfdesktop/0001-clic-derecho-menu-de-fynder.patch debian/patches/
    printf "01-clic-derecho-menu-de-fynder.patch\n02-fondo-antes-del-map.patch\n" > debian/patches/series   # con los nombres que se copien
    dch -v 4.18.1-1build3+fynder1 -D noble "clic derecho: menú de Fynder"
    dpkg-buildpackage -us -uc -b      # dependencias: dpkg-checkbuilddeps (en la Mac mini faltaban libgarcon-1-dev,
                                      # libgarcon-gtk3-1-dev y libthunarx-3-dev)
    # instalar xfdesktop4 y xfdesktop4-data; apt-mark hold xfdesktop4 xfdesktop4-data
    # vale al reiniciar xfdesktop (xfdesktop --quit; lo levanta la sesión) o en el próximo inicio de sesión
