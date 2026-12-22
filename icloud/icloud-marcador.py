#!/usr/bin/env python3
"""Los marcadores que viven en iCloud Drive (~/.config/gtk-3.0/bookmarks: el lateral del selector de
archivos y el de Fynder) salen solo si iCloud contesta. Con la sesión vencida o el montaje caído,
cada mirada a esas carpetas espera por Apple y el selector se congela (21-12-2026).

  icloud-marcador REMOTO CARPETA    lo corren rclone-icloud-marcador.path (apenas cambia la marca de
                                    sesión vencida) y rclone-icloud-marcador.timer (cada 2 min); los
                                    instala icloud.sh marcador

Al quitarlos los guarda con su lugar en ~/.local/state/mint-macos/REMOTO-marcadores, y al volver
iCloud los repone ahí mismo. Solo toca los que ya existen: no crea ninguno, y el que el usuario quite
con iCloud funcionando no vuelve.
"""
import os
import subprocess
import sys
import tempfile
import time
from urllib.parse import unquote

CASA = os.path.expanduser("~")
REMOTO = sys.argv[1] if len(sys.argv) > 1 else "icloud"
CARPETA = (sys.argv[2] if len(sys.argv) > 2 else os.path.join(CASA, "iCloud Drive")).rstrip("/")
ARCHIVO = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(CASA, ".config"), "gtk-3.0/bookmarks")
ESTADO = os.path.join(CASA, ".local/state/mint-macos")
MARCA = os.path.join(ESTADO, f"{REMOTO}-vencida")
GUARDADOS = os.path.join(ESTADO, f"{REMOTO}-marcadores")  # LUGAR<tab>LÍNEA
ESPERA = float(os.environ.get("ICLOUD_MARCADOR_ESPERA", "5"))


def montado():
    # De mountinfo y no con stat: mirar la carpeta es lo que se cuelga.
    punto = CARPETA.replace(" ", "\\040")
    with open("/proc/self/mountinfo", encoding="utf-8", errors="surrogateescape") as f:
        return any(linea.split(" ")[4] == punto for linea in f)


def contesta():
    # En otro proceso y con tope: si rclone no responde, el que espera es ls.
    r = subprocess.run(["timeout", "-k", "2", "10", "ls", "-U", "--", CARPETA],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0


def disponible():
    if os.path.exists(MARCA) or not montado():  # con la marca ya se sabe: ni se le pregunta
        return False
    if contesta():
        return True
    time.sleep(ESPERA)  # un tropiezo de la red no mueve el lateral
    return contesta()


def uri(linea):
    return linea.split(" ", 1)[0]


def de_icloud(linea):
    ruta = unquote(uri(linea).removeprefix("file://"))
    return uri(linea).startswith("file://") and (ruta == CARPETA or ruta.startswith(CARPETA + "/"))


def leer(ruta):
    try:
        with open(ruta, encoding="utf-8", errors="surrogateescape") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def escribir(ruta, texto, antes=None):
    """De un golpe. Con «antes», solo si el archivo sigue igual: Fynder y GTK también lo escriben."""
    ruta = os.path.realpath(ruta)
    fd, nuevo = tempfile.mkstemp(dir=os.path.dirname(ruta), prefix=".marcadores-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as f:
            f.write(texto)
        os.chmod(nuevo, os.stat(ruta).st_mode & 0o777 if os.path.exists(ruta) else 0o600)
        if antes is not None and leer(ruta) != antes:
            return False
        os.replace(nuevo, ruta)
        return True
    finally:
        if os.path.exists(nuevo):
            os.unlink(nuevo)


def leer_guardados():
    pares = [g.split("\t", 1) for g in leer(GUARDADOS).splitlines() if "\t" in g]
    return [(int(n), linea) for n, linea in pares if n.isdigit()]


def quitar():
    antes = leer(ARCHIVO)
    lineas = antes.splitlines()
    salen = [(i, linea) for i, linea in enumerate(lineas) if de_icloud(linea)]
    if not salen:
        return
    viejos = leer(GUARDADOS)
    ya = {uri(linea) for _, linea in salen}
    todos = sorted(salen + [g for g in leer_guardados() if uri(g[1]) not in ya])
    # Primero se guardan y después se quitan: si algo falla en el medio, no se pierden.
    os.makedirs(ESTADO, exist_ok=True)
    escribir(GUARDADOS, "".join(f"{n}\t{linea}\n" for n, linea in todos))
    if escribir(ARCHIVO, "".join(linea + "\n" for linea in lineas if not de_icloud(linea)), antes):
        print("<5>iCloud no contesta: sus marcadores quedan guardados hasta que vuelva")
    else:
        escribir(GUARDADOS, viejos)  # otro lo cambió ahora mismo: queda para la próxima vuelta


def reponer():
    guardados = leer_guardados()
    if not guardados:
        return
    antes = leer(ARCHIVO)
    lineas = antes.splitlines()
    for n, linea in sorted(guardados):
        if uri(linea) not in {uri(x) for x in lineas}:  # el usuario pudo ponerlo de nuevo
            lineas.insert(n, linea)
    if escribir(ARCHIVO, "".join(linea + "\n" for linea in lineas), antes):
        os.unlink(GUARDADOS)
        print("<5>iCloud contesta: repuestos sus marcadores")


if os.path.exists(ARCHIVO):
    reponer() if disponible() else quitar()
