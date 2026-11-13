# Créditos de Constanza

Constanza es un tema para Linux Mint (Cinnamon) con la apariencia del Finder
oscuro de macOS. Se arma sobre trabajo de otros, que se descarga y se compila
en cada instalación en vez de copiarse a este repo:

| Pieza | Autor | Licencia | Cómo se usa |
|---|---|---|---|
| [Mojave-gtk-theme](https://github.com/vinceliuice/Mojave-gtk-theme) (commit `eff1025`) | Vince Liuice | GPL-3.0 | Base del tema GTK 2/3/4, del panel de Cinnamon, de los bordes de ventana (metacity-1) y del dock de Plank. Se clona y se compila con su instalador; su `COPYING` viaja dentro del tema instalado. |
| [McMojave-circle](https://github.com/vinceliuice/McMojave-circle) | Vince Liuice | GPL-3.0 | Solo el tema de cursores (`McMojave-cursors`), base de los cursores de Catalina. Los íconos ya no salen de aquí. |

Desde el 14-10-2026 el tema de íconos Constanza ya no hereda de Os-Catalina, McMojave ni WhiteSur:
lo que no sale del disco de la Mac ni del logo de cada app cae a Adwaita, gnome y hicolor.
Cinco glifos de la barra de Fynder que ningún tema de Linux trae (columnas, galería, etiquetas, conectar y
ruta) son copias de simbólicos de Adwaita (GNOME, CC BY-SA 3.0 o LGPL-3.0) con el nombre que pide Fynder
(`SIMBOLICOS` en `iconos/construir.sh`).

Lo propio de Constanza (`gtk/_constanza.scss` y los guiones) va con la misma
licencia, GPL-3.0.

## El logo de sapOS

`logo/logo-sapos.png` (512 px, de `mint-macos-paquetes/icono-arranque/icono-disco.png`) es la silueta de la manzana
mordida, en verde, con el «lm» de Linux Mint adentro. La silueta es una marca de Apple y el «lm», una de Linux Mint.
José decidió el 12-11-2026, sabiéndolo, que va en el repo y en mint-macos-escritorio, para las dos ISO (la pública y
la personal). Es la única excepción a «nada de Apple en el repo»; la manzana de Apple de verdad (la del menú, sacada de
la fuente de la Mac) sigue fuera.

## Lo de Apple no está aquí

Los íconos del Finder (CoreTypes.bundle, las extensiones de almacenamiento) y
las fuentes San Francisco son de Apple. Este repo **no** los contiene: los
guiones los leen del disco de una Mac conectado a esta misma computadora y los
convierten en local, para uso personal. Sin ese disco, Constanza se queda con
los logos de las apps, Adwaita e Inter.
