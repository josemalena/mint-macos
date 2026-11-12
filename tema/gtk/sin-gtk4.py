#!/usr/bin/env python3
"""Quita del CSS de GTK 3 del tema base las propiedades que solo existen en GTK 4.

    sin-gtk4.py TEMA     reescribe TEMA/gtk-3.0/gtk.gresource (construir.sh, después de compilar Mojave)

Mojave-gtk-theme deja «-gtk-icon-size» en su gtk.css y gtk-dark.css de GTK 3 (línea 9224 en la versión fijada). GTK 3
no la conoce y cada programa avisa al arrancar: «'-gtk-icon-size' is not a valid property name» (José, en la MacBook,
11-11-2026). En GTK 4 se queda: ese CSS es otro (gtk-4.0). Se quitan solo las líneas de esas propiedades; lo demás no
se toca. Comprobado con el analizador de GTK 3 (Gtk.CssProvider, la señal parsing-error): era la única.
"""
import os
import re
import subprocess
import sys
import tempfile
import xml.sax.saxutils

SOLO_GTK4 = ("-gtk-icon-size",)
LINEA = re.compile(r"^\s*(%s)\s*:[^;{}]*;\s*$" % "|".join(re.escape(p) for p in SOLO_GTK4))


def main():
    archivo = os.path.join(sys.argv[1], "gtk-3.0", "gtk.gresource")
    rutas = subprocess.run(["gresource", "list", archivo], capture_output=True, text=True, check=True).stdout.split()
    quitadas = 0
    with tempfile.TemporaryDirectory() as tmp:
        for r in rutas:
            destino = os.path.join(tmp, r.lstrip("/"))
            os.makedirs(os.path.dirname(destino), exist_ok=True)
            datos = subprocess.run(["gresource", "extract", archivo, r], capture_output=True, check=True).stdout
            if r.endswith(".css"):
                lineas = datos.decode("utf-8").split("\n")
                limpias = [l for l in lineas if not LINEA.match(l)]
                quitadas += len(lineas) - len(limpias)
                datos = "\n".join(limpias).encode("utf-8")
            with open(destino, "wb") as f:
                f.write(datos)
        prefijo = os.path.commonpath(rutas)
        xml_ruta = os.path.join(tmp, "gtk.gresource.xml")
        with open(xml_ruta, "w") as f:
            f.write('<?xml version="1.0" encoding="UTF-8"?>\n<gresources>\n  <gresource prefix="%s">\n' % prefijo)
            for r in rutas:
                f.write("    <file>%s</file>\n" % xml.sax.saxutils.escape(os.path.relpath(r, prefijo)))
            f.write("  </gresource>\n</gresources>\n")
        nuevo = archivo + ".nuevo"
        subprocess.run(["glib-compile-resources", "--sourcedir=" + os.path.join(tmp, prefijo.lstrip("/")),
                        "--target=" + nuevo, xml_ruta], check=True)
        os.replace(nuevo, archivo)
    print("  sin propiedades de GTK 4 en el CSS de GTK 3: %d líneas quitadas" % quitadas)


if __name__ == "__main__":
    main()
