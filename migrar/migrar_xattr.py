#!/usr/bin/env python3
"""Las etiquetas del Finder y el comentario de Get Info, de la Mac a Linux, como atributos extendidos.

La llama migrar-datos.sh después de cada rsync (rsync -a no copia xattr, y con -X fallaría: el disco de
la Mac los entrega como «com.apple.metadata:…» y ext4 solo guarda el espacio «user.»).

    migrar_xattr.py ORIGEN DESTINO [--simular]

Recorre ORIGEN (la carpeta en la Mac, montada en solo lectura) y por cada archivo o carpeta con alguno de
los atributos de la lista escribe, en el mismo lugar de DESTINO, el mismo valor con el nombre «user.» + el
original. Nada más: ni cuarentena, ni FinderInfo, ni el resto de com.apple.*.

Reglas:
  - Una etiqueta vacía ([]) o un comentario vacío son lo que queda cuando se quita (en Documents, Desktop y
    Downloads de José eran 24,045 de 24,048): no se copian.
  - Lo que ya tenga ese atributo en el destino no se toca (como rsync --ignore-existing).
  - Solo se escribe en lo que rsync ya dejó en DESTINO; un enlace simbólico se trata como enlace.
  - Lo que falle (sin permiso, destino sin xattr de usuario, valor demasiado grande) sale en una lista,
    nunca en silencio. Si el montaje de la Mac se cae a la mitad (libfsapfs a veces), lo dice y termina.
Con --simular solo cuenta. Sale con 0 aunque haya fallos sueltos (los .icloud dan EIO: se cuentan); con 1 si el montaje se cayó.
"""
import errno
import os
import plistlib
import sys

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


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    simular = "--simular" in sys.argv[1:]
    if len(args) != 2:
        print(__doc__.split("\n\n")[1].strip(), file=sys.stderr)
        return 2
    origen, destino = (os.path.abspath(a) for a in args)
    vistos = escritos = vacios = ya = 0
    fallos = []
    sinleer = []
    caido = False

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
                fallos.append((rd, os.strerror(e.errno)))

    try:
        if os.path.isfile(origen) and not os.path.islink(origen):  # un solo archivo (para probar)
            uno(origen, destino)
        for raiz, carpetas, archivos in os.walk(origen):
            rel = os.path.relpath(raiz, origen)
            for n in ["."] + carpetas + archivos if rel == "." else carpetas + archivos:
                ro = raiz if n == "." else os.path.join(raiz, n)
                rd = os.path.join(destino, rel, n) if n != "." else os.path.join(destino, rel)
                uno(ro, os.path.normpath(rd))
    except OSError as e:
        if e.errno in (errno.ENOTCONN, errno.ENODEV):
            caido = True
        else:
            raise

    print("  etiquetas y comentarios: %d en la Mac · %d vacíos (no se copian) · %s %d · %d ya estaban"
          % (vistos, vacios, "se copiarían" if simular else "copiados", escritos, ya))
    if sinleer:
        print("  %d sin poder leer sus atributos (Input/output error, como los .icloud): no se migran sus etiquetas" % len(sinleer))
    for ruta, motivo in fallos[:20]:
        print("    ✗ %s: %s" % (ruta, motivo))
    if len(fallos) > 20:
        print("    … y %d más" % (len(fallos) - 20))
    if caido:
        print("    ✗ el montaje de la Mac se cayó a la mitad: lo copiado hasta aquí vale; vuelve a correr (no pisa)")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
