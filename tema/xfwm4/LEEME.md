# xfwm4 de sapOS: primera prueba (28-12-2026)

Parche para xfwm4 4.18.0, el de Mint 22.3. Agrega niveles de ventana y hojas pegadas a su madre.
No se ha probado en una Mac y no lo instala ningún script del repo. Contrato: las mismas marcas que lee `tema/muffin/0002`.

## Qué hace

- Niveles: la propiedad `_SAPOS_NIVEL` (CARDINAL de 32 bits con signo) lleva el número de macOS. Orden: escritorio, normal 0, flotante 3, Dock 20, barra 24. Las ventanas en pantalla completa van encima.
- Sin la propiedad, el nivel sale del tipo de ventana. La barra tiene que ponerse el 24; si no, queda en el 20 con el Dock.
- Hojas: `WM_TRANSIENT_FOR` más `WM_WINDOW_ROLE` igual a `mint-macos-hoja` o `sheet`. Hasta Catalina cuelgan del título; desde Big Sur van centradas en su madre. La versión se lee de `mint-macos/macos.json`.
- La hoja se mueve con su madre, aunque haya una hoja sobre otra.
- Con hoja o `mint-macos-alerta` abierta, el contenido de la madre no recibe clics y su botón de cerrar no responde.

## Qué falta

- La animación de la hoja, y dibujar apagado el botón de cerrar.
- El nivel 8 y 0 de los paneles modales.
- El servicio `org.mintmacos.Gestor1`, Mission Control, Spaces y genio.
- Que darling-cocotron ponga el nivel y el rol de hoja.

## Archivos

- `0001-niveles-y-hojas.patch`: el parche, contra el código fuente de Ubuntu 4.18.0-1build3.
- `compilar.sh [CARPETA]`: baja el código, aplica el parche y compila con dos hilos y prioridad baja. No instala.
- `probar.sh RUTA/xfwm4 [colgada|centrada]`: 22 comprobaciones en Xvfb.
- `pruebas/`: `contrato.py` (14) y `casos.py` (8).

## Cómo se usa

    sudo apt-get build-dep xfwm4        # necesita los repositorios de código fuente activos
    sudo apt-get install xdotool xvfb x11-utils
    bash compilar.sh ~/sapos-xfwm4
    bash probar.sh ~/sapos-xfwm4/xfwm4-4.18.0/src/xfwm4 colgada
    bash probar.sh ~/sapos-xfwm4/xfwm4-4.18.0/src/xfwm4 centrada

Para verlo en una sesión abierta, sin instalarlo:

    ~/sapos-xfwm4/xfwm4-4.18.0/src/xfwm4 --replace &

Para volver al del sistema:

    /usr/bin/xfwm4 --replace &

## Resultado en el contenedor

| | Pasan | Memoria (PSS, seis ventanas) |
|---|---|---|
| xfwm4 de Ubuntu 4.18 | 9 de 22 | 50.8 a 50.9 MiB |
| xfwm4 de sapOS | 22 de 22, en los dos perfiles | 50.5 a 50.9 MiB |

El arrastre se midió por la posición de las ventanas en 12 pasos, no cuadro por cuadro.
`sapos.c` y `sapos.h` llevan la licencia de xfwm4: GPL versión 2 o posterior, compatible con la GPL-3.0-or-later de sapOS.
