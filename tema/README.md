# Constanza

Tema oscuro para Linux Mint (Cinnamon) con la apariencia del Finder de macOS
Catalina/Mojave: ventanas, panel, bordes con semáforos, dock, íconos y
fuentes. Reemplazó al viejo `catalina.sh`, que instalaba Mojave-Dark (se quitó el 13-10-2026).

```bash
./instalar.sh              # construye y activa (respalda lo actual)
./instalar.sh --construir  # solo construye, sin tocar la sesión
./instalar.sh --deshacer   # vuelve al último respaldo
```

| Carpeta | Qué hace | Dónde instala |
|---|---|---|
| `gtk/` | Compila Mojave-gtk-theme fijado y le agrega `_constanza.scss` | `~/.themes/Constanza-Oscuro`, Plank |
| `iconos/` | Los íconos de la Mac (disco) y los logos de cada app, sobre Adwaita, gnome y hicolor; `CONSTANZA_DESTINO` lo arma aparte para comparar | `~/.local/share/icons/Constanza` |
| `fuentes/` | Copia San Francisco (sistema, Compact y SF Mono) del disco de la Mac | `~/.local/share/fonts/san-francisco` |
| `fondo/` | Saca el fondo de Catalina del disco de la Mac: el cuadro 7 (atardecer) de `Catalina.heic`; `CUADRO=1` da la noche, el «oscuro» de Apple. Sin disco de Mac, el fondo no se toca | `~/.local/share/backgrounds/constanza/catalina.jpg` |
| `manzana/` | La manzana del menú Apple: el carácter U+F8FF de SFNS.ttf, en SVG blanco y PNG a 1x/2x (13×16 px), para `applemenu@macos`. Necesita antes las fuentes de `fuentes/` | `~/.local/share/constanza/manzana/apple-menu.svg` |
| `comun.sh` | Busca y monta en solo lectura el volumen de sistema de la Mac | — |

## Con disco de Mac y sin él

Si el disco de una Mac está conectado (APFS, se lee con `fsapfsmount`, ver
`../apfs/`), el instalador saca de ahí:

- **Íconos del Finder:** carpetas, documento genérico, ejecutable, fuentes,
  discos (interno, externo, extraíble, CD/DVD/BD), red, servidor, papelera y
  la Mac mini, a color; y los glifos del lateral pintados de gris.
- **San Francisco:** la de interfaz, títulos y documentos, y **SF Mono** para
  kitty (los glifos de Nerd Font del prompt siguen saliendo de MesloLGS NF).

Sin disco: los logos de las apps, Adwaita e Inter. Nada de Apple se guarda en el repo
(ver `CREDITOS.md` y el `.gitignore`).

## Los íconos de las apps: los de Mint con el suyo

Regla de José (12-11-2026): **los programas de Mint llevan su ícono original**; solo nuestras apps y los forks
(Fynder, Launchpad, Activity Monitor, Disk Utility, App Store, System Preferences) llevan el ícono de la Mac, y
siempre con un nombre único: `sapos-*`, `mac-*` o `io.github.josemalena.*`. Nunca un nombre de freedesktop
(`preferences-system`, `utilities-terminal`…) ni el de un programa de Mint (`mintinstall`, `cinnamon-settings`, los
`cs-*`): el tema lo cambia para todo el sistema, y así un programa de Mint salía con el ícono de System Preferences.

- `iconos/macos_apps.py` (EQUIVALENCIAS) y `iconos/finder.py` (APPS) solo ponen nombres de la lista NUESTROS de
  `iconos/revisar-nombres.py`.
- `revisar-nombres.py` falla si un nombre no es nuestro o si algún `.desktop` que no es nuestro lo pide; lo corre
  `iconos/construir.sh` antes de armar el tema, y `pruebas/casos/144`.
- Sin disco de Mac, cada nombre nuestro lleva el ícono de Mint-Y del programa parecido (la lista RESPALDOS de
  `construir.sh`), para que nunca quede sin ícono.
- Una app nueva nuestra: su `.desktop` con `Icon=sapos-<app>`, el nombre en NUESTROS y en EQUIVALENCIAS o APPS, y
  su respaldo de Mint-Y.

## Requisitos

`sassc` y `glib-compile-resources` (`libglib2.0-dev-bin`) para compilar el
tema base; `python3-pil` e ImageMagick para los íconos; `fsapfsmount` para el
disco de la Mac.

## Based on

Constanza is based on [Mojave-gtk-theme](https://github.com/vinceliuice/Mojave-gtk-theme) © Vince Liuice (GPL-3.0): the GTK 2/3/4 theme, the Cinnamon
panel, the window borders and the Plank dock theme are built from it at install time, and its cursors from
[McMojave-circle](https://github.com/vinceliuice/McMojave-circle) © Vince Liuice (GPL-3.0). What Constanza adds (`gtk/_constanza*.scss|css` and the scripts)
is released under the same license, GPL-3.0. Design based on macOS Catalina; Interface design © Apple Inc. macOS and Catalina are trademarks of Apple Inc.
Independent project, not affiliated with or endorsed by Apple. Code © 2026 Jose Alberto de la Cruz Malena (GPL-3.0-or-later). The full list is in `CREDITOS.md`.

