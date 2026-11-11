#!/usr/bin/env python3
"""La vista HFS+ de la ISO de sapOS, bendecida como lo hace bless en la Mac (construir.sh la llama al final).

    bendecir-hfs.py ISO            completa la bendición y la revisa
    bendecir-hfs.py ISO --revisar  solo la revisa (sale con 1 si falta algo)

El firmware de 2008 (MacBook5,1, MacPro3,1) solo lee .disk_label en la carpeta bendecida de un HFS+, al lado de
boot.efi (hallazgo del 11-11-2026). La bendición son tres palabras del finderInfo del encabezado del volumen HFS+:
    [0]  la carpeta del sistema bendecida (System/Library/CoreServices)
    [1]  el archivo de arranque (boot.efi)
    [5]  la carpeta bendecida de OS X (la misma CoreServices)
bless de la Mac pone la misma carpeta en [0] y en [5]. xorriso no deja dar dos bendiciones a un mismo objeto
(«p» llena [0] y «x» llena [5]; probado con xorriso 1.5.6), así que construir.sh bendice «p» e «i», y aquí se copia
[0] en [5], en el encabezado y en su copia del final del volumen. El encabezado de HFS+ no lleva suma de control.

Lo de la Mac se encuentra por el mapa de particiones de Apple (APM) de la ISO: la entrada Apple_HFS.
"""
import struct
import sys

BLOQUE_APM = 2048  # construir.sh: apm_block_size=2048 (lo mismo que trae la ISO de Mint)


def particion_hfs(f):
    for i in range(1, 64):
        f.seek(i * BLOQUE_APM)
        e = f.read(512)
        if e[:2] != b'PM':
            break
        inicio, tam = struct.unpack('>II', e[8:16])
        tipo = e[48:80].rstrip(b'\0')
        f.seek(inicio * BLOQUE_APM + 1024)
        if tipo == b'Apple_HFS' and f.read(2) == b'H+':
            return inicio * BLOQUE_APM
    return None


def encabezados(f, base):
    """El encabezado del volumen y su copia del final (blockSize y totalBlocks del encabezado)."""
    f.seek(base + 1024)
    h = f.read(512)
    tam_bloque, bloques = struct.unpack('>II', h[40:48])
    copia = base + tam_bloque * bloques - 1024
    f.seek(copia)
    otros = [base + 1024]
    if f.read(2) == b'H+':
        otros.append(copia)
    return otros


def finder(f, pos):
    f.seek(pos + 80)
    return list(struct.unpack('>8I', f.read(32)))


def main():
    if len(sys.argv) < 2:
        sys.exit('uso: bendecir-hfs.py ISO [--revisar]')
    iso, revisar = sys.argv[1], '--revisar' in sys.argv[2:]
    with open(iso, 'rb' if revisar else 'r+b') as f:
        base = particion_hfs(f)
        if base is None:
            sys.exit('✗ la ISO no tiene una partición Apple_HFS con un HFS+ (¿se armó sin -hfsplus on?)')
        for pos in encabezados(f, base):
            fi = finder(f, pos)
            if not revisar and fi[0] and not fi[5]:
                fi[5] = fi[0]
                f.seek(pos + 80 + 5 * 4)
                f.write(struct.pack('>I', fi[5]))
            print('  HFS+ en el byte %d, encabezado en %d: finderInfo %s' % (base, pos, fi))
            if not (fi[0] and fi[1] and fi[5]):
                sys.exit('✗ la vista HFS+ no está bendecida: las palabras 0, 1 y 5 del finderInfo tienen que ser '
                         'distintas de 0 (la carpeta, boot.efi y la carpeta de OS X)')
    print('✓ HFS+ bendecido: la carpeta en [0] y [5], boot.efi en [1]')


if __name__ == '__main__':
    main()
