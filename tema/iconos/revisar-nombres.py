#!/usr/bin/env python3
"""La regla de los íconos de las apps (José, 12-11-2026): los programas de Mint llevan su ícono original; solo
nuestras apps y los forks llevan ícono propio, con nombres únicos.

    revisar-nombres.py [carpeta de .desktop …]

Lee, sin importarlos (no hace falta PIL ni el disco de la Mac), los nombres a los que macos_apps.py
(EQUIVALENCIAS) y finder.py (APPS) les ponen un ícono de la Mac, y falla si:
  1. alguno no está en NUESTROS (la lista de abajo: los nombres que piden nuestros .desktop y los forks), o
  2. alguno es el Icon= de un .desktop que no es nuestro en las carpetas dadas (por omisión,
     /usr/share/applications y /usr/local/share/applications).
Lo llama construir.sh antes de armar el tema, y pruebas/casos/144. Las carpetas y documentos de Fynder (finder.py
ICONOS) y los logos que trae cada app (originales.py, son los suyos) no entran: no son íconos de app de la Mac.
"""
import ast
import os
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))

# Los nombres de ícono de lo nuestro y de los forks. Un nombre nuevo aquí tiene que ser único: sapos-*, mac-* o
# io.github.josemalena.*, nunca uno de freedesktop ni de un programa de Mint.
NUESTROS = {
    "io.github.josemalena.Fynder", "fynder",        # Fynder (fork de Nemo)
    "sapos-launchpad",                               # Launchpad (launchpad/)
    "mac-activity-monitor",                          # Activity Monitor (nativo, mac-actividad)
    "sapos-disk-utility",                            # Disk Utility (nativo, mac-disk-utility)
    "sapos-app-store",                               # App Store (nativo, mac-tienda)
    "sapos-system-preferences",                      # System Preferences (mac-settings)
}

# Un .desktop es nuestro si su archivo se llama así (los de Mint nunca).
PREFIJOS_NUESTROS = ("mac-", "mint-macos", "sapos", "fynder", "io.github.josemalena.", "spotlyte", "muelle",
                     "launchpad", "slick-greeter-mac")


def nombres(archivo, variable):
    """Los nombres de ícono del dict (sus listas de valores) o de la lista de tuplas (el 2.º elemento)."""
    with open(os.path.join(AQUI, archivo), encoding="utf-8") as f:
        arbol = ast.parse(f.read())
    for nodo in arbol.body:
        if isinstance(nodo, ast.Assign) and any(isinstance(t, ast.Name) and t.id == variable for t in nodo.targets):
            valores = []
            if isinstance(nodo.value, ast.Dict):
                for v in nodo.value.values:
                    valores += [e.value for e in v.elts]
            else:
                for tupla in nodo.value.elts:
                    valores += [e.value for e in tupla.elts[1].elts]
            return valores
    sys.exit(f"✗ no encontré {variable} en {archivo}")


def iconos_ajenos(carpetas):
    """{nombre de ícono: [.desktop que no son nuestros que lo piden]}"""
    ajenos = {}
    for carpeta in carpetas:
        if not os.path.isdir(carpeta):
            continue
        for nombre in sorted(os.listdir(carpeta)):
            if not nombre.endswith(".desktop") or nombre.startswith(PREFIJOS_NUESTROS):
                continue
            try:
                with open(os.path.join(carpeta, nombre), encoding="utf-8", errors="replace") as f:
                    for linea in f:
                        if linea.startswith("Icon="):
                            ajenos.setdefault(linea[5:].strip(), []).append(nombre)
            except OSError:
                pass
    return ajenos


def main():
    carpetas = sys.argv[1:] or ["/usr/share/applications", "/usr/local/share/applications"]
    puestos = sorted(set(nombres("macos_apps.py", "EQUIVALENCIAS") + nombres("finder.py", "APPS")))
    mal = 0
    for n in puestos:
        if n not in NUESTROS:
            print(f"✗ «{n}» lleva un ícono de la Mac y no es un nombre nuestro (NUESTROS en revisar-nombres.py)")
            mal += 1
    ajenos = iconos_ajenos(carpetas)
    for n in puestos:
        if n in ajenos:
            print(f"✗ «{n}» lo pide también {', '.join(ajenos[n][:3])}: un programa que no es nuestro saldría con el ícono de la Mac")
            mal += 1
    if mal:
        sys.exit(1)
    print(f"✓ {len(puestos)} nombres con ícono de la Mac, todos nuestros y ninguno de un .desktop ajeno")


if __name__ == "__main__":
    main()
