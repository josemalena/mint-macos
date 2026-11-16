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

## 0003 — el efecto «Genie» al minimizar y al restaurar (y «Scale» como opción)

`0003-genie-al-minimizar.patch` (sobre 0001 y 0002) toca `src/compositor.c`, `src/compositor.h` y `src/client.c`. Es el
«Minimize windows using: Genie effect» del Dock de macOS (José, 16-11-2026: «es scale no genie, el genie es que quiero»):
al minimizar, la ventana se hace embudo con los lados en curva y se escurre dentro de su ícono en el Dock; al restaurar,
sale del ícono al revés. «Scale» (solo se achica) queda como opción, igual que en macOS. Lo aprobó Planner, con la regla de
José de que no se queda si no anda fluido en la MacBook5,1.

Cómo: al minimizar (`clientWithdrawSingle` con iconify, nunca con Show Desktop), `compositorMinimizar` copia la imagen de
la ventana a un pixmap propio, y el compositor la pinta encima de todo en tiras horizontales de ~2 px con XRender
(transformación por tira, filtro bilineal). Cada fila baja hacia el ícono con su propio retraso (las de abajo primero) y
su ancho depende de la altura a la que va en pantalla: cerca del Dock, el del ícono. El destino es `_NET_WM_ICON_GEOMETRY`,
que pone Muelle (plank-reloaded, `WindowControl.vala`, por libwnck). La imagen se guarda mientras la ventana está
minimizada; al restaurar (`clientShowSingle` con deiconify), `compositorRestaurar` la anima al revés y la ventana de verdad
no se pinta hasta que termina. Sin ese rectángulo no hay efecto. Se libera al destruirse la ventana.

- `SAPOS_MINIMIZAR_MS`: la duración en ms; **500 si no está**. **`SAPOS_MINIMIZAR_MS=0` lo apaga.** Hasta +sapos4 venía
  apagado y solo prueba-b lo prendía en su `.xsessionrc`. Desde +sapos5 viene prendido para todas las cuentas: José lo
  aprobó de vista en la MacBook el 16-11-2026.
- `SAPOS_MINIMIZAR_EFECTO=scale`: el Scale en vez del Genie.
- `SAPOS_MINIMIZAR_LOG=1`: imprime en stderr, por cada efecto, cuántos cuadros salieron, el intervalo más largo entre dos,
  cuántas veces el cuadro tuvo que esperar a la GPU y con qué se sincroniza (glx, present o xrender).

Medidas (16-11-2026): un cuadro escalado de 1280×800 cuesta 4–9 ms con nouveau en la MacBook (medidor con lectura de
vuelta de la GPU). En Xvfb en la MacBook, grabando a la vez con ffmpeg: Genie de 500 ms, 24–28 cuadros, intervalo máximo
29–53 ms; Scale de 250 ms sin grabar, 15 cuadros, 17 ms.

Con nouveau en una sesión de verdad (prueba-b, 16-11-2026 a las 14:10, sin VNC, +sapos3; Fynder, Firefox en ventana y
Firefox maximizado, 3 veces cada uno): al minimizar, 14–20 cuadros e intervalo máximo de 36–82 ms; al restaurar, 12–18 y
44–124 ms (el peor, Firefox maximizado). José lo aprobó de vista («Bien, así se queda»). Como pintar cuesta 4–9 ms, los
saltos parecen del bucle y no de la GPU (las «esperas» del registro lo dirán). En +sapos4, el temporizador del efecto va con prioridad alta y pinta el cuadro
ahí mismo (`repair_screen`), sin esperar la vuelta del repintado normal. Además, lo que dibuja la ventana mientras sale del
Dock ya no causa repintados (`repair_win` con `sapos_oculta`). Al terminar, `damage_win` la pinta entera.

Con +sapos4 (c41, a las 14:21, sin VNC, las mismas 9 pruebas): al minimizar, 16–28 cuadros e intervalo máximo de 27–60 ms;
al restaurar, 15–24 cuadros y 43–79 ms. El registro dice «glx», con 10–20 esperas por animación: lo que queda lo frena el
camino GLX del compositor con nouveau. José: «Mejor, así se queda». Si en el uso diario se notan saltos, la prueba pendiente
es `vblank_mode=xpresent` (solo en prueba-b primero). Hay que mirar el primer cuadro sin negro (0001/0002 se probaron con
glx), el CPU de Xorg y xfwm4 en reposo y moviendo ventanas, y el tearing.

Versión: 4.18.0-1build3+sapos5 (0001 + 0002 + 0003), los tres en `debian/patches/series`, en orden.
