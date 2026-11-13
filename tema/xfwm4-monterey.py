#!/usr/bin/env python3
"""El borde de ventana de Monterey para xfwm4 (Xfce), entero (José, 12-11-2026: «con todo el borde de la ventana»).

    xfwm4-monterey.py <carpeta xfwm4 destino> claro|oscuro [<carpeta de semáforos de la Mac>]

Dibuja aquí (sin nada de Apple) lo que se mide en las capturas de Monterey (06-finder-lista-*-{claro,oscuro}):
esquinas de 10 px de radio arriba y abajo, la línea más clara de 1 px arriba, la barra de título de 28 px, el contorno
de 1 px a los lados y abajo y la línea oscura bajo la barra. Los colores son los de la captura sin el tinte del fondo
de pantalla (Monterey tiñe la ventana con el fondo; aquí se quita ese tinte, se deja el gris).

Los semáforos: con la carpeta de la Mac (semaforo-<botón>-<estado>[-oscuro].png, de car__Aqua/DarkAqua.car; solo la
ISO personal), los de Monterey; sin ella (la pública), unos círculos propios de los mismos colores y medidas.
"""
import os
import sys

from PIL import Image, ImageDraw

ALTO = 28      # barra de título de Monterey sin barra de herramientas
RADIO = 10     # esquinas
ANCHO_BOTON = 20
COLORES = {
    # parte: (activa, inactiva)
    "oscuro": {"arriba": ("#4b4b4b", "#3f3f3f"), "barra": ("#363636", "#2a2a2a"), "borde": ("#454545", "#2a2a2a"),
               "linea": ("#000000", "#000000"), "texto": ("#dcdcdc", "#6e6e6e")},
    "claro": {"arriba": ("#f9f9f9", "#efefef"), "barra": ("#f6f6f6", "#ebebeb"), "borde": ("#e3e3e3", "#ebebeb"),
              "linea": ("#d9d9d9", "#d9d9d9"), "texto": ("#4c4c4c", "#b3b3b3")},
}
SEMAFORO = {"close": ("#ff5f57", "#e0443e"), "hide": ("#febc2e", "#dea123"), "maximize": ("#28c840", "#1aab29")}


def color(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def barra(ancho, activa, pal, con_linea=True):
    """Una tira de la barra de título: la línea clara arriba, la barra y la línea oscura abajo."""
    i = 0 if activa else 1
    im = Image.new("RGBA", (ancho, ALTO), color(pal["barra"][i]))
    d = ImageDraw.Draw(im)
    d.line([(0, 0), (ancho, 0)], fill=color(pal["arriba"][i]))
    if con_linea:
        d.line([(0, ALTO - 1), (ancho, ALTO - 1)], fill=color(pal["linea"][i]))
    return im


def esquina_arriba(lado, activa, pal):
    """La esquina de arriba (RADIO de ancho): la barra recortada en cuarto de círculo, con su contorno."""
    i = 0 if activa else 1
    escala = 4   # se dibuja grande y se achica: el borde redondo sale suave
    w, h = RADIO * escala, ALTO * escala
    base = barra(RADIO, activa, pal).resize((w, h), Image.NEAREST)
    mascara = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mascara)
    md.rounded_rectangle([0, 0, w * 3, h * 3], radius=RADIO * escala, fill=255) if lado == "left" else \
        md.rounded_rectangle([-w * 2, 0, w, h * 3], radius=RADIO * escala, fill=255)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    im.paste(base, (0, 0), mascara)
    # El contorno de 1 px por el borde redondo.
    od = ImageDraw.Draw(im)
    caja = [0, 0, w * 3, h * 3] if lado == "left" else [-w * 2, 0, w - 1, h * 3]
    od.rounded_rectangle(caja, radius=RADIO * escala, outline=color(pal["borde"][i]), width=escala)
    return im.resize((RADIO, ALTO), Image.LANCZOS)


def esquina_abajo(lado, activa, pal, fondo):
    """La de abajo: el contorno redondo sobre el color del contenido (fondo)."""
    i = 0 if activa else 1
    escala = 4
    w = RADIO * escala
    mascara = Image.new("L", (w, w), 0)
    md = ImageDraw.Draw(mascara)
    caja = [0, -w * 2, w * 3, w - 1] if lado == "left" else [-w * 2, -w * 2, w - 1, w - 1]
    md.rounded_rectangle(caja, radius=RADIO * escala, fill=255)
    im = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    im.paste(Image.new("RGBA", (w, w), color(fondo)), (0, 0), mascara)
    ImageDraw.Draw(im).rounded_rectangle(caja, radius=RADIO * escala, outline=color(pal["borde"][i]), width=escala)
    return im.resize((RADIO, RADIO), Image.LANCZOS)


def boton_propio(nombre, estado):
    """Un semáforo dibujado aquí (la pública): círculo de 12 px; encima, su signo; inactivo, gris."""
    escala = 4
    im = Image.new("RGBA", (16 * escala, 16 * escala), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if estado == "inactive":
        lleno, borde = (128, 128, 128, 110), (110, 110, 110, 140)
    else:
        lleno = color(SEMAFORO[nombre][0]); borde = color(SEMAFORO[nombre][1])
        if estado == "pressed":
            lleno = tuple(int(c * 0.8) for c in lleno[:3]) + (255,)
    d.ellipse([2 * escala, 2 * escala, 14 * escala - 1, 14 * escala - 1], fill=lleno, outline=borde, width=escala // 2)
    if estado in ("prelight", "pressed"):
        g = (90, 20, 15, 255) if nombre == "close" else ((120, 70, 5, 255) if nombre == "hide" else (10, 80, 15, 255))
        c, r = 8 * escala, 3 * escala
        if nombre == "close":
            d.line([(c - r, c - r), (c + r, c + r)], fill=g, width=escala); d.line([(c - r, c + r), (c + r, c - r)], fill=g, width=escala)
        elif nombre == "hide":
            d.line([(c - r, c), (c + r, c)], fill=g, width=escala)
        else:
            d.polygon([(c - r, c - 1), (c - r, c - r), (c - 1, c - r)], fill=g); d.polygon([(c + r, c + 1), (c + r, c + r), (c + 1, c + r)], fill=g)
    return im.resize((16, 16), Image.LANCZOS)


def main():
    destino, variante = sys.argv[1], sys.argv[2]
    mac = sys.argv[3] if len(sys.argv) > 3 and os.path.isdir(sys.argv[3]) else None
    pal = COLORES[variante]
    fondo_contenido = "#1e1e1e" if variante == "oscuro" else "#ffffff"
    os.makedirs(destino, exist_ok=True)
    for activa, e in ((True, "active"), (False, "inactive")):
        i = 0 if activa else 1
        for n in range(1, 6):
            barra(4, activa, pal).save(os.path.join(destino, f"title-{n}-{e}.png"))
        esquina_arriba("left", activa, pal).save(os.path.join(destino, f"top-left-{e}.png"))
        esquina_arriba("right", activa, pal).save(os.path.join(destino, f"top-right-{e}.png"))
        for lado in ("left", "right"):
            Image.new("RGBA", (1, 8), color(pal["borde"][i])).save(os.path.join(destino, f"{lado}-{e}.png"))
        Image.new("RGBA", (8, 1), color(pal["borde"][i])).save(os.path.join(destino, f"bottom-{e}.png"))
        esquina_abajo("left", activa, pal, fondo_contenido).save(os.path.join(destino, f"bottom-left-{e}.png"))
        esquina_abajo("right", activa, pal, fondo_contenido).save(os.path.join(destino, f"bottom-right-{e}.png"))
    nombres_mac = {"close": "cerrar", "hide": "minimizar", "maximize": "zoom"}
    estados_mac = {"active": "normal", "inactive": "inactivo", "prelight": "encima", "pressed": "apretado"}
    sufijo = "-oscuro" if variante == "oscuro" else ""
    for b in ("close", "hide", "maximize", "maximize-toggled"):
        base = "maximize" if b == "maximize-toggled" else b
        for e in ("active", "inactive", "prelight", "pressed"):
            fondo = barra(ANCHO_BOTON, e != "inactive", pal)
            if mac:
                sem = Image.open(os.path.join(mac, f"semaforo-{nombres_mac[base]}-{estados_mac[e]}{sufijo}.png")).convert("RGBA")
            else:
                sem = boton_propio(base, e)
            fondo.alpha_composite(sem, ((ANCHO_BOTON - sem.width) // 2, (ALTO - sem.height) // 2))
            fondo.save(os.path.join(destino, f"{b}-{e}.png"))
    with open(os.path.join(destino, "themerc"), "w") as f:
        f.write(f"""# sapOS (tema/xfwm4-monterey.py): el borde de ventana de Monterey ({variante}).
button_offset=0
button_spacing=0
show_app_icon=false
full_width_title=true
title_alignment=center
title_horizontal_offset=0
title_shadow_active=false
title_shadow_inactive=false
active_text_color={pal['texto'][0]}
inactive_text_color={pal['texto'][1]}
shadow_delta_height=24
shadow_delta_width=24
shadow_delta_x=0
shadow_delta_y=-12
shadow_opacity=45
""")
    print(f"xfwm4 de Monterey ({variante}, semáforos {'de la Mac' if mac else 'propios'}) en {destino}")


if __name__ == "__main__":
    main()
