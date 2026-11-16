#!/usr/bin/env python3
"""Las etiquetas del Finder y el comentario de Get Info, de la Mac a Linux, como atributos extendidos.

La llama migrar-datos.sh después de cada rsync (rsync -a no copia xattr, y con -X fallaría: el disco de
la Mac los entrega como «com.apple.metadata:…» y ext4 solo guarda el espacio «user.»).

    migrar_xattr.py ORIGEN DESTINO [--simular] [--desde RUTA]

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
Con --simular solo cuenta. Recorre en orden fijo y por tandas (una pausa cada 400 entradas): libfsapfs se cae si
se le recorren decenas de miles seguidas. Si se cae, dice cómo seguir con --desde (la última ruta terminada). Sale con 0 aunque haya fallos sueltos (los .icloud dan EIO: se cuentan); con 1 si el montaje se cayó.
"""
import errno
import os
import plistlib
import shlex
import sys
import time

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
    argv = sys.argv[1:]
    simular = "--simular" in argv
    desde = None
    if "--desde" in argv:  # seguir después de una caída: la ruta (relativa al origen) con la que terminó la corrida anterior
        k = argv.index("--desde")
        desde = tuple(argv[k + 1].strip("/").split("/")) if k + 1 < len(argv) else None
        del argv[k:k + 2]
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 2 or ("--desde" in sys.argv[1:] and desde is None):
        print(__doc__.split("\n\n")[1].strip(), file=sys.stderr)
        return 2
    origen, destino = (os.path.abspath(a) for a in args)
    vistos = escritos = vacios = ya = 0
    fallos = []
    sinleer = []
    caido = False
    ultima = None  # la última entrada terminada, como tupla de nombres: sirve para --desde
    revisadas = 0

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

    print("  etiquetas y comentarios: %d en la Mac · %d vacíos (no se copian) · %s %d · %d ya estaban"
          % (vistos, vacios, "se copiarían" if simular else "copiados", escritos, ya))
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
