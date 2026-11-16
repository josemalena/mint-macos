# Parches de xfwm4: que no se vea negro al prender el compositor

`0001-overlay-con-el-fondo-de-la-raiz.patch` toca `src/compositor.c` de xfwm4 4.18.0 (el paquete xfwm4 4.18.0-1build3
de Ubuntu noble, el de Mint 22 «zena»). Lo aprobó Planner el 15-11-2026, a propuesta de José («crear un fork de xfwm4 para
que no cargue en negro»).

Al entrar a la sesión Xfce, la pantalla se quedaba negra 7–14 s en la MacBook5,1 (nouveau, 2 núcleos). xfwm4, al prender
el compositor, mapea el overlay de Composite y crea encima su `root_overlay`, que es donde dibuja. Ese `root_overlay` se
creaba sin fondo (valuemask 0), así que se veía negro hasta que llegaba el primer cuadro del compositor. En la MacBook ese
cuadro tarda: xfwm4 espera la confirmación de la GPU (GL sync o Present, `repair_screen`) mientras la sesión arranca.
Ni volver a poner `_XROOTPMAP_ID` ni `vblank_mode=xpresent` ni quitar autoarranques lo quitaron del todo (de ~10 a ~7 s).

Con el parche, el `root_overlay` se crea con fondo X: el pixmap de `_XROOTPMAP_ID`, si existe y es de la profundidad de la
pantalla (lo deja `limpiar-raiz` del arranque de sapOS, `tema/arranque/sapos-arranque.sh`), o si no el gris #3D3D3D. El
servidor X lo pinta solo al mapear, sin esperar a xfwm4 ni a la GPU, y el primer cuadro del compositor lo tapa. Es lo mismo
que hace `tema/xfdesktop/0002` con la ventana del escritorio, y lo que hace macOS: nunca se ve una capa vacía.

El pixmap se valida con `XGetGeometry` dentro de una trampa de errores; si no sirve, va el gris.

Versión con 0001 sola: 4.18.0-1build3+sapos1. Va en hold (`apt-mark hold xfwm4`), como xfdesktop4.

Receta (en una carpeta de trabajo, fuera del repo; formato 3.0 quilt):

    curl -O http://archive.ubuntu.com/ubuntu/pool/universe/x/xfwm4/xfwm4_4.18.0-1build3.dsc   # y el .orig.tar.bz2 y el .debian.tar.xz
    dpkg-source -x xfwm4_4.18.0-1build3.dsc && cd xfwm4-4.18.0
    mkdir -p debian/patches && cp <repo>/tema/xfwm4/0001-overlay-con-el-fondo-de-la-raiz.patch debian/patches/sapos-01-overlay-con-el-fondo-de-la-raiz.patch
    echo sapos-01-overlay-con-el-fondo-de-la-raiz.patch >> debian/patches/series
    dch -v 4.18.0-1build3+sapos1 -D noble "sapOS: el root_overlay del compositor nace con el fondo de la raíz"
    dpkg-buildpackage -us -uc -b      # dependencias: dpkg-checkbuilddeps (en la Mac mini faltaba libxpresent-dev; sin sudo
                                      # sirve extraerlo con apt-get download + dpkg -x y pasar PKG_CONFIG_PATH, CPPFLAGS y
                                      # LDFLAGS, con -d)
    # instalar xfwm4; apt-mark hold xfwm4
    # vale en el próximo inicio de sesión (o xfwm4 --replace)

## 0002 — el primer cuadro, en el momento

`0002-primer-cuadro-al-prender-el-compositor.patch` (sobre 0001) toca `src/compositor.c`. Con 0001 sola, el negro siguió
(~7 s, entrada de las 23:05 del 15-11-2026): el fondo del `root_overlay` no alcanza, porque GLX y Present tapan la ventana
con su propio búfer. La causa real es el orden de arranque de xfwm4 (`main.c`, `initialize`): `initSettings` →
`init_compositor_screen` (aquí el overlay ya tapa la pantalla) → `clientFrameAll` → `sessionStart`, que al entrar se queda
esperando a xfce4-session mientras arranca todo lo demás (el muestreo de /proc daba xfwm4 dormido, en S, casi sin CPU) → y
solo entonces el bucle principal, que es donde el compositor pinta. `compositorManageScreen` no pinta nada al terminar: ni
siquiera llama a `damage_screen`.

Con el parche, al final de `compositorManageScreen` se llama a `damage_screen` + `repair_screen`: la pantalla entera (la raíz,
con el pixmap de `limpiar-raiz`) se pinta una vez antes de seguir con el arranque. Probado en Xvfb con un build de
diagnóstico (registro con hora en stderr): `compositorManageScreen` listo, `damage_screen` y el primer `paint_all` de
1280×800 en el mismo milisegundo, con `root_tile` sacado del pixmap de la raíz.

Versión: 4.18.0-1build3+sapos2 (0001 + 0002). En la receta de arriba, los dos parches en `debian/patches/series`, en orden.

Prueba en Xvfb (MacBook, 15-11-2026): el xfwm4 parcheado arranca, toma el compositor y pinta la raíz igual que el original.
Xvfb no reproduce el negro (allí el original tampoco lo enseña), así que lo que el parche arregla se mide en la MacBook, con
la grabación de la entrada a la sesión.
