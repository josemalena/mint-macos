"""El catálogo de etiquetas del Finder, leído una sola vez para todos (desde-mac.sh y migrar/migrar_etiquetas_lista.py).

Está en Library/SyncedPreferences/com.apple.finder.plist, values/FinderTagDict/value/FinderTags: una lista de
{n: nombre, l: color 0-7 (sin l es 0), v: si se ve en el lateral (sin v es que sí)}.
"""
import os
import plistlib

RUTA = "Library/SyncedPreferences/com.apple.finder.plist"


def ruta_plist(carpeta_usuario):
    return os.path.join(carpeta_usuario, RUTA)


def leer(carpeta_usuario):
    """[(nombre, color, visible)] en el orden del Finder. FileNotFoundError si la Mac no tiene el plist."""
    with open(ruta_plist(carpeta_usuario), "rb") as f:
        datos = plistlib.load(f)
    return [(t["n"], int(t.get("l", 0)), t.get("v", True) is not False)
            for t in datos["values"]["FinderTagDict"]["value"]["FinderTags"] if t.get("n")]
