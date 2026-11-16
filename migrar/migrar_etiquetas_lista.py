#!/usr/bin/env python3
"""La lista de etiquetas del Finder (nombre, color, si se ve en el lateral) de la Mac a Fynder, en xfconf.

La llama migrar-datos.sh con la carpeta del usuario de la Mac (montada en solo lectura):

    migrar_etiquetas_lista.py CARPETA_USUARIO_MAC [--simular]

Lee el catálogo con etiquetas/catalogo.py (Library/SyncedPreferences/com.apple.finder.plist: nombre, color 0-7 y si
se ve en el lateral) y escribe en el canal thunar de xfconf (lo que lee Fynder):

    /fynder-etiquetas/lista    string[] de «Nombre\\nColor», en el orden de FinderTags
    /fynder-etiquetas/ocultas  string[] con los nombres que tienen v = False

No pisa una lista que ya exista (la de Linux manda). Sin sesión de dbus o sin xfconf-query lo dice y deja el comando
a mano. Con --simular solo cuenta y muestra lo que haría. Sale con 0 salvo que el plist no se pueda leer (1).
"""
import os
import shlex
import subprocess
import sys

LISTA = "/fynder-etiquetas/lista"
OCULTAS = "/fynder-etiquetas/ocultas"


sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "etiquetas"))
import catalogo  # la lectura del plist es una sola, la de etiquetas/catalogo.py (la usa también desde-mac.sh)


def argumentos(prop, valores):
    a = ["xfconf-query", "-c", "thunar", "-p", prop, "-n"]
    for v in valores:
        a += ["-t", "string", "-s", v]
    return a


def existe(prop):
    r = subprocess.run(["xfconf-query", "-c", "thunar", "-p", prop], capture_output=True, text=True)
    return r.returncode == 0 and r.stdout.strip() != ""


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    simular = "--simular" in sys.argv[1:]
    if len(args) != 1:
        print(__doc__.split("\n\n")[1].strip(), file=sys.stderr)
        return 2
    try:
        etiquetas = catalogo.leer(args[0])
    except FileNotFoundError:
        print("  la Mac no tiene la lista de etiquetas del Finder (SyncedPreferences/com.apple.finder.plist): nada que importar")
        return 0
    except Exception as e:
        print("  ✗ no pude leer la lista de etiquetas de la Mac: %s" % e)
        return 1
    lista, ocultas = [], []
    for nombre, color, visible in etiquetas:
        lista.append("%s\n%d" % (nombre, color))
        if not visible:
            ocultas.append(nombre)
    print("  lista de etiquetas del Finder: %d (%d escondidas del lateral)" % (len(lista), len(ocultas)))
    if not lista:
        return 0
    if subprocess.run(["which", "xfconf-query"], capture_output=True).returncode != 0:
        print("  ✗ falta xfconf-query (paquete xfconf): la lista no se importa")
        return 0
    if existe(LISTA):
        print("  ya hay una lista de etiquetas en Fynder (%s): no se pisa" % LISTA)
        return 0
    if simular:
        print("  se importaría a xfconf (canal thunar): %s (%d) y %s (%d)" % (LISTA, len(lista), OCULTAS, len(ocultas)))
        return 0
    pasos = [argumentos(LISTA, lista)] + ([argumentos(OCULTAS, ocultas)] if ocultas and not existe(OCULTAS) else [])
    for a in pasos:
        r = subprocess.run(a, capture_output=True, text=True)
        if r.returncode != 0:
            print("  ✗ xfconf-query falló (%s): sin sesión de escritorio no hay dbus. A mano, ya dentro de la sesión:" % r.stderr.strip()[:80])
            print("    " + " ".join(shlex.quote(x) for x in a))
            return 0
    print("  importadas a xfconf (thunar): %s y %s" % (LISTA, OCULTAS if ocultas else "(sin ocultas)"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
