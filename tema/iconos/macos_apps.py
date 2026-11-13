#!/usr/bin/env python3
"""Íconos de apps de macOS para sus equivalentes de Linux, sacados del disco
de la Mac (los .icns de cada .app y de cada panel de System Preferences).

    macos_apps.py <raíz del volumen de sistema de la Mac> <carpeta destino>

Los que vienen dentro de un Assets.car (Internet Accounts, Appearance) se
leen con car.py, que necesita liblzfse.

Escribe <nombre-de-ícono-de-Linux>.png (256 px) en la carpeta destino, que es
escalables/apps de Constanza. Nada de esto va al repo: se genera aquí.
Lo que no esté en el disco se salta con un aviso.
"""
import os
import plistlib
import sys

from PIL import Image

APPS = "System/Applications"
UTIL = "System/Applications/Utilities"
CORE = "System/Library/CoreServices/Applications"
PANES = "System/Library/PreferencePanes"

# Origen en la Mac → nombres de ícono de NUESTRAS apps. Regla de José (12-11-2026): los programas de Mint llevan su
# ícono original (antes Terminal, Preview, Rhythmbox, Timeshift, mintinstall y los cs-* de Cinnamon salían con el de
# la Mac); solo lo nuestro y los forks llevan ícono propio, con nombres únicos. revisar-nombres.py lo comprueba.
EQUIVALENCIAS = {
    f"{UTIL}/Activity Monitor.app": ["mac-activity-monitor"],      # mac-actividad (Vala)
    f"{UTIL}/Disk Utility.app": ["sapos-disk-utility"],            # mac-disk-utility (Vala)
    f"{APPS}/App Store.app": ["sapos-app-store"],                  # mac-tienda
    f"{APPS}/System Preferences.app": ["sapos-system-preferences"],  # mac-settings
}


def icns_de(bundle):
    """El .icns del ícono de un .app o .prefPane, según su Info.plist."""
    with open(os.path.join(bundle, "Contents", "Info.plist"), "rb") as f:
        info = plistlib.load(f)
    recursos = os.path.join(bundle, "Contents", "Resources")
    # CFBundleIconFile primero: en los paneles, NSPrefPaneIconFile suele ser
    # un PNG o TIFF chico de la rejilla de System Preferences.
    for clave in ("CFBundleIconFile", "NSPrefPaneIconFile"):
        nombre = info.get(clave) or ""
        for n in (nombre, nombre + ".icns"):
            if n.endswith(".icns") and os.path.isfile(os.path.join(recursos, n)):
                return os.path.join(recursos, n)
    # Desde Catalina algunos paneles lo traen dentro de Assets.car.
    car = os.path.join(recursos, "Assets.car")
    nombre = (info.get("CFBundleIconFile") or "").removesuffix(".icns")
    if nombre and os.path.isfile(car):
        return (car, nombre)
    if os.path.isfile(os.path.join(recursos, "AppIcon.icns")):
        return os.path.join(recursos, "AppIcon.icns")
    # Algunos no lo declaran: el único .icns que traigan.
    icns = sorted(x for x in os.listdir(recursos) if x.endswith(".icns"))
    return os.path.join(recursos, icns[0]) if len(icns) == 1 else None


def png_256(icns, destino):
    if isinstance(icns, tuple):  # (Assets.car, nombre del ícono)
        import car
        img = car.mayor(*icns)
        if img is None:
            raise RuntimeError(f"no se pudo abrir {icns[1]} en {icns[0]}")
        img.resize((256, 256), Image.LANCZOS).save(destino)
        return
    img = Image.open(icns)
    # El tamaño más grande que traiga el .icns, y de ahí a 256 px.
    mayor = max(img.info.get("sizes", [img.size]))
    if hasattr(img, "size") and mayor != img.size:
        img.size = mayor
        img.load()
    img.convert("RGBA").resize((256, 256), Image.LANCZOS).save(destino)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    mac, carpeta = sys.argv[1], sys.argv[2]
    os.makedirs(carpeta, exist_ok=True)
    hechos = 0
    for origen, nombres in EQUIVALENCIAS.items():
        bundle = os.path.join(mac, origen)
        icns = icns_de(bundle) if os.path.isdir(bundle) else None
        if not icns:
            print(f"  ⚠ sin ícono en la Mac: {origen}")
            continue
        primero = os.path.join(carpeta, nombres[0] + ".png")
        if isinstance(icns, tuple):
            try:  # antes de borrar nada: sin liblzfse se queda el de antes
                import car
                car.mayor(*icns)
            except Exception as e:
                print(f"  ⚠ {origen}: {e}")
                continue
        for n in nombres:
            for viejo in (n + ".svg", n + ".png"):
                p = os.path.join(carpeta, viejo)
                if os.path.lexists(p):
                    os.remove(p)
        png_256(icns, primero)
        for n in nombres[1:]:
            os.symlink(nombres[0] + ".png", os.path.join(carpeta, n + ".png"))
        hechos += len(nombres)
    print(f"  {hechos} íconos de apps de macOS")


if __name__ == "__main__":
    main()
