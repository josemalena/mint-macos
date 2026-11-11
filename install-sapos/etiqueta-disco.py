#!/usr/bin/env python3
# El nombre que sale debajo del ícono en el Startup Manager de la Mac (⌥ al
# encender): .disk_label (pantallas normales, la MacBook de 2008) y
# .disk_label_2x (Retina), sin bless. El firmware de 2008 (MacBook5,1, también
# el MacPro3,1) los lee SOLO de la carpeta bendecida de un volumen HFS+, al lado
# de boot.efi (System/Library/CoreServices); en una partición FAT pone «EFI
# Boot» y no los mira (probado en la MacBook5,1, 11-11-2026). Por eso la ISO de
# sapOS lleva una vista HFS+ bendecida (imagen/construir.sh).
#
#   python3 etiqueta-disco.py "sapOS" [carpeta]
#
# El formato (el de bless, BLGenerateLabelData): un byte de versión (1), el
# ancho y el alto en big-endian de 16 bits, y un byte por píxel. El byte NO es
# el gris: es un índice de la paleta de 8 bits de la Mac, y solo se usan 16
# tonos. Escribir el gris tal cual (0-255) pinta colores sueltos de la paleta.
# Comprobado contra las etiquetas que hizo bless (10-11-2026): usan exactamente
# estos 16 valores.
import os
import struct
import sys

from PIL import Image, ImageDraw, ImageFont

# Del más claro (fondo, transparente) al texto lleno, de 16 en 16 niveles de gris.
PALETA = bytes((0x00, 0xF6, 0xF7, 0x2A, 0xF8, 0xF9, 0x55, 0xFA,
                0xFB, 0x80, 0xFC, 0xFD, 0xAB, 0xFE, 0xFF, 0xD6))

# La fuente de la Mac si desde-mac.sh la dejó; si no, la de Mint. Con sudo, el
# HOME es el de root: icono-disco.sh pasa el del usuario en ETIQUETA_HOME.
_HOME = os.environ.get("ETIQUETA_HOME") or os.path.expanduser("~")
FUENTES = (os.path.join(_HOME, ".local/share/fonts/san-francisco/SFNS.ttf"),
           "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")

# Las medidas de las etiquetas de bless: alto FIJO de 12 píxeles por escala, la
# línea base 2 por escala sobre el borde de abajo y a lo sumo 340 de ancho por
# escala. El alto no sale de lo que mide el texto: «Install sapOS» daba 63×12 a
# 1x y 124×23 a 2x, y el firmware espera 12 y 24.
ALTO = 12
BASE = 2
ANCHO_MAX = 340
# El tamaño de la letra a 1x: el que llena el alto sin tocar el borde de arriba.
LETRA = 10


def fuente(px):
    for ruta in FUENTES:
        if os.path.exists(ruta):
            return ImageFont.truetype(ruta, px)
    sys.exit("✗ no encuentro ninguna fuente: " + ", ".join(FUENTES))


def etiqueta(texto, escala):
    alto, base, margen = ALTO * escala, BASE * escala, escala
    medir = ImageDraw.Draw(Image.new("L", (1, 1)))
    # Si no cabe en 340 por escala, la letra baja hasta que quepa.
    tam = LETRA * escala
    while True:
        f = fuente(tam)
        ancho = int(round(medir.textlength(texto, font=f))) + 2 * margen
        if ancho <= ANCHO_MAX * escala or tam <= 6 * escala:
            break
        tam -= 1
    ancho = min(ancho, ANCHO_MAX * escala)
    img = Image.new("L", (ancho, alto), 0)
    ImageDraw.Draw(img).text((margen, alto - base), texto, font=f, fill=255, anchor="ls")
    pixeles = bytes(PALETA[g >> 4] for g in img.tobytes())
    return struct.pack(">BHH", 1, img.width, img.height) + pixeles, img.size


def main():
    if len(sys.argv) < 2:
        sys.exit('uso: etiqueta-disco.py "Texto" [carpeta]')
    texto, carpeta = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else ".")
    for escala, nombre in ((1, ".disk_label"), (2, ".disk_label_2x")):
        datos, (w, h) = etiqueta(texto, escala)
        with open(os.path.join(carpeta, nombre), "wb") as out:
            out.write(datos)
        print(f"  {nombre}: «{texto}», {w}×{h}")


if __name__ == "__main__":
    main()
