#!/usr/bin/env python3
"""Las etiquetas del Finder y el comentario de Get Info, de la Mac a Linux, como atributos extendidos.

La llama migrar-datos.sh después de cada rsync (rsync -a no copia xattr, y con -X fallaría: el disco de
la Mac los entrega como «com.apple.metadata:…» y ext4 solo guarda el espacio «user.»).

    migrar_xattr.py ORIGEN DESTINO [--simular] [--desde RUTA] [--base RUTA] [--usuario-mac CARPETA] [--home DIR]

Recorre ORIGEN (la carpeta en la Mac, montada en solo lectura) y por cada archivo o carpeta con alguno de
los atributos de la lista escribe, en el mismo lugar de DESTINO, el mismo valor con el nombre «user.» + el
original. Nada más: ni cuarentena, ni FinderInfo, ni el resto de com.apple.*.

Reglas:
  - Una etiqueta vacía ([]) o un comentario vacío son lo que queda cuando se quita (en Documents, Desktop y
    Downloads de José eran 24,045 de 24,048): no se copian.
  - Lo que ya tenga ese atributo en el destino no se toca (como rsync --ignore-existing).
  - Solo se escribe en lo que rsync ya dejó en DESTINO; un enlace simbólico se trata como enlace.
  - Si el destino no acepta xattr (iCloud por rclone, exFAT, NTFS, FAT: ENOTSUP), las ETIQUETAS no se pierden: van a
    ~/.local/share/mint-macos/etiquetas/etiquetas.json (v2, la base de etiquetas/desde-mac.sh; rutas relativas a $HOME,
    «Documents/…»). --base es la ruta de DESTINO vista desde $HOME (si Documents es un enlace a otro disco, «Documents»);
    sin ella se calcula con DESTINO. Lo que ya esté en esa base no se pisa. El comentario de Get Info no tiene dónde
    ir en esa base: sale en la lista de lo que no se pudo guardar.
  - Lo que falle (sin permiso, destino sin xattr de usuario, valor demasiado grande) sale en una lista,
    nunca en silencio. Si el montaje de la Mac se cae a la mitad (libfsapfs a veces), lo dice y termina.
Con --simular solo cuenta. Recorre en orden fijo y por tandas (una pausa cada 400 entradas): libfsapfs se cae si
se le recorren decenas de miles seguidas. Si se cae, dice cómo seguir con --desde (la última ruta terminada). Sale con 0 aunque haya fallos sueltos (los .icloud dan EIO: se cuentan); con 1 si el montaje se cayó.
"""
import errno
import json
import os
import plistlib
import shlex
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "etiquetas"))
import catalogo  # el catálogo de etiquetas (colores y nombres), el mismo que lee desde-mac.sh

# El destino no sabe de xattr (o no de los de «user.»): rclone/FUSE da ENOTSUP o ENOSYS, exFAT/NTFS/FAT, ENOTSUP.
SIN_XATTR = (errno.ENOTSUP, errno.EOPNOTSUPP, errno.ENOSYS)
TAGS = "com.apple.metadata:_kMDItemUserTags"
COLORES = {1: "gris", 2: "verde", 3: "morado", 4: "azul", 5: "amarillo", 6: "rojo", 7: "naranja"}
BASE_JSON = "~/.local/share/mint-macos/etiquetas/etiquetas.json"

# Nombre en la Mac → cómo decide que el valor está vacío.
ATRIBUTOS = {
    "com.apple.metadata:_kMDItemUserTags": "lista",
    "com.apple.metadata:kMDItemFinderComment": "texto",
    "com.apple.metadata:_kMDItemFinderComment": "texto",
}


def vacio(tipo, valor):
    try:
        x = plistlib.loads(valor)
    except Exception:
        return False  # si no se entiende, se copia tal cual: no se decide por el usuario
    return not x


def escribir_base(nuevos, usuario_mac, ruta, origen):
    """Mezcla en etiquetas.json (v2): lo que ya está gana. Devuelve cuántos elementos se agregaron."""
    previa = None
    if os.path.exists(ruta):
        try:
            with open(ruta, encoding="utf-8") as f:
                previa = json.load(f)
            if previa.get("formato") != 2:
                previa = None
        except Exception:
            previa = None
    cat = []
    if usuario_mac:
        try:
            cat = [{"nombre": n, "color": c, "color_nombre": COLORES.get(c), "visible": v}
                   for n, c, v in catalogo.leer(usuario_mac)]
        except Exception:
            pass
    base = previa or {"formato": 2, "origen": origen, "colores": {str(k): v for k, v in COLORES.items()},
                      "catalogo": cat, "elementos": {}}
    conocidas = {c["nombre"] for c in base["catalogo"]}
    agregados = 0
    for clave, (nombres, carpeta) in nuevos.items():
        if clave in base["elementos"]:
            continue
        base["elementos"][clave] = {"etiquetas": [{"n": n, "l": c} for n, c in nombres], "carpeta": carpeta, "icloud": False}
        agregados += 1
        for n, c in nombres:
            if n not in conocidas:
                conocidas.add(n)
                base["catalogo"].append({"nombre": n, "color": c, "color_nombre": COLORES.get(c), "visible": True})
    uso = {}
    for v in base["elementos"].values():
        for e in v["etiquetas"]:
            uso[e["n"]] = uso.get(e["n"], 0) + 1
    base["uso"] = dict(sorted(uso.items(), key=lambda kv: -kv[1]))
    base["elementos"] = dict(sorted(base["elementos"].items()))
    # Atómico (Fynder corre mientras se migra y puede leer a medio escribir): temporal en la misma carpeta, 600 antes
    # del replace, y os.replace.
    carpeta = os.path.dirname(ruta)
    os.makedirs(carpeta, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".etiquetas.", suffix=".tmp", dir=carpeta)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(base, f, ensure_ascii=False, indent=1)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o600)
        os.replace(tmp, ruta)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return agregados


def main():
    argv = sys.argv[1:]
    simular = "--simular" in argv
    desde = None
    if "--desde" in argv:  # seguir después de una caída: la ruta (relativa al origen) con la que terminó la corrida anterior
        k = argv.index("--desde")
        desde = tuple(argv[k + 1].strip("/").split("/")) if k + 1 < len(argv) else None
        del argv[k:k + 2]
    opc = {}
    for nombre in ("--base", "--usuario-mac", "--home"):
        if nombre in argv:
            k = argv.index(nombre)
            opc[nombre] = argv[k + 1] if k + 1 < len(argv) else None
            del argv[k:k + 2]
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 2 or ("--desde" in sys.argv[1:] and desde is None) or None in opc.values():
        print(__doc__.split("\n\n")[1].strip(), file=sys.stderr)
        return 2
    origen, destino = (os.path.abspath(a) for a in args)
    home = os.path.abspath(opc.get("--home") or os.path.expanduser("~"))
    base = (opc.get("--base") or "").strip("/")
    if not base:
        base = os.path.relpath(destino, home) if destino.startswith(home + os.sep) else destino.lstrip("/")
    para_json = {}  # ruta relativa a $HOME → ([(nombre, color)], es_carpeta): lo que el destino no pudo guardar como xattr
    sin_donde = 0   # comentarios de Get Info que no tienen dónde ir en el destino sin xattr
    vistos = escritos = vacios = ya = 0
    fallos = []
    sinleer = []
    caido = False
    ultima = None  # la última entrada terminada, como tupla de nombres: sirve para --desde
    revisadas = 0

    def guardar_en_base(k, valor, rd):
        """El destino no guarda xattr: las etiquetas van a la base de etiquetas.json; el comentario no tiene dónde."""
        nonlocal sin_donde
        if k != TAGS:
            sin_donde += 1
            return
        try:
            nombres = [(t.partition("\n")[0], int(t.partition("\n")[2] or 0)) for t in plistlib.loads(valor)]
        except Exception:
            fallos.append((rd, "las etiquetas no se entienden (no se guardaron)"))
            return
        rel = os.path.relpath(rd, destino)
        clave = base if rel == "." else base + "/" + rel
        para_json[clave] = (nombres, os.path.isdir(rd) and not os.path.islink(rd))

    def uno(ro, rd):
        nonlocal vistos, escritos, vacios, ya
        try:
            nombres = os.listxattr(ro, follow_symlinks=False)
        except OSError as e:
            if e.errno in (errno.ENOTCONN, errno.ENODEV):
                raise
            if e.errno == errno.EIO:  # p. ej. un .icloud que quedó en la nube: no se puede leer, el resto sí
                sinleer.append(ro)
            return
        for k in nombres:
            tipo = ATRIBUTOS.get(k)
            if not tipo:
                continue
            vistos += 1
            try:
                valor = os.getxattr(ro, k, follow_symlinks=False)
            except OSError as e:
                if e.errno in (errno.ENOTCONN, errno.ENODEV):
                    raise
                fallos.append((ro, os.strerror(e.errno)))
                continue
            if vacio(tipo, valor):
                vacios += 1
                continue
            nuevo = "user." + k
            if simular:
                escritos += 1
                continue
            try:
                if nuevo in os.listxattr(rd, follow_symlinks=False):
                    ya += 1
                    continue
                os.setxattr(rd, nuevo, valor, follow_symlinks=False)
                escritos += 1
            except FileNotFoundError:
                fallos.append((rd, "no está en el destino (rsync no lo copió)"))
            except OSError as e:
                if e.errno in SIN_XATTR:
                    guardar_en_base(k, valor, rd)
                else:
                    fallos.append((rd, os.strerror(e.errno)))

    def recorrer(clave):
        """Preorden con los nombres ordenados: el orden de las tuplas de nombres, para poder seguir con --desde."""
        nonlocal ultima, revisadas
        raiz = os.path.join(origen, *clave)
        try:
            with os.scandir(raiz) as it:
                hijos = sorted(e.name for e in it)
        except OSError as e:
            if e.errno in (errno.ENOTCONN, errno.ENODEV):
                raise
            if e.errno == errno.EIO:
                sinleer.append(raiz)
            return
        for n in hijos:
            k = clave + (n,)
            ro = os.path.join(raiz, n)
            es_carpeta = os.path.isdir(ro) and not os.path.islink(ro)
            if desde is None or k > desde:
                uno(ro, os.path.normpath(os.path.join(destino, *k)))
                ultima = k
                revisadas += 1
                if revisadas % 400 == 0:  # en tandas: libfsapfs se cae si se le recorren decenas de miles seguidas
                    time.sleep(0.3)
            # una carpeta se abre si va después de --desde o si lo contiene
            if es_carpeta and (desde is None or k > desde or desde[:len(k)] == k):
                recorrer(k)

    try:
        if os.path.isfile(origen) and not os.path.islink(origen):  # un solo archivo (para probar)
            uno(origen, destino)
        elif desde is None:
            uno(origen, destino)  # la carpeta misma también puede llevar etiqueta
            recorrer(())
        else:
            recorrer(())
    except OSError as e:
        if e.errno in (errno.ENOTCONN, errno.ENODEV):
            caido = True
        else:
            raise

    en_base = 0
    if para_json and not simular:
        en_base = escribir_base(para_json, opc.get("--usuario-mac"), os.path.expanduser(BASE_JSON) if "--home" not in opc else os.path.join(home, BASE_JSON[2:]), origen)
    print("  etiquetas y comentarios: %d en la Mac · %d vacíos (no se copian) · %s %d · %d ya estaban"
          % (vistos, vacios, "se copiarían" if simular else "copiados", escritos, ya))
    if en_base:
        print("  %d etiquetas en ~/.local/share/mint-macos/etiquetas/etiquetas.json (el destino no guarda xattr)" % en_base)
    if sin_donde:
        print("  %d comentarios de Get Info no se guardaron: el destino no guarda xattr y la base solo lleva etiquetas" % sin_donde)
    if sinleer:
        print("  %d sin poder leer sus atributos (Input/output error, como los .icloud): no se migran sus etiquetas" % len(sinleer))
    for ruta, motivo in fallos[:20]:
        print("    ✗ %s: %s" % (ruta, motivo))
    if len(fallos) > 20:
        print("    … y %d más" % (len(fallos) - 20))
    if caido:
        print("    ✗ el montaje de la Mac se cayó a la mitad (libfsapfs, por recorrer mucho seguido). Lo copiado hasta aquí vale.")
        print("      Para seguir: vuelve a montar el disco de la Mac (fusermount -u <punto>; fsapfsmount …) y corre")
        print("      migrar_xattr.py %s %s %s--desde %s" % (shlex.quote(origen), shlex.quote(destino),
              "--simular " if simular else "", shlex.quote("/".join(ultima)) if ultima else "''"))
        print("      (sin --desde también sirve: no pisa lo que ya está, solo tarda más)")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
