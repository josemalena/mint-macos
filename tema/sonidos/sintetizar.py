"""Los sonidos de sapOS (la ISO pública): síntesis propia, sin muestras de nadie ni de Apple.

El método es el de la Tienda de la PSP (psp/tienda/assets/sonidos/sintetizar.py): osciladores con envolventes,
armónicos que se apagan, ruido filtrado y un eco corto. El carácter es dominicano sin caricatura: marimba de madera,
güira (metal raspado), tambora (parche grave y golpe seco), cuerda punteada (Karplus-Strong, como un cuatro) y
campana. Para la computadora: WAV PCM 16 bits, mono, 48 kHz, un pasa-altos suave a 110 Hz (parlantes de portátil) y
todos con el mismo volumen percibido (RMS) y el pico a -1 dB.

    python3 sintetizar.py <carpeta>   → <carpeta>/sistema/<evento>-<paleta>.wav (paletas A madera, B cristal,
                                        C cuerda) y <carpeta>/alertas/<NN>-<boceto>.wav (14 alertas)

Los nombres de las alertas son bocetos: los escoge José al escucharlas.
"""
import os
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 48000
RNG = np.random.default_rng(16112026)   # fijo: el mismo WAV cada vez


def nota(n):
    """Número MIDI → Hz."""
    return 440.0 * 2 ** ((n - 69) / 12)


def tiempo(dur):
    return np.arange(int(SR * dur)) / SR


def env(t, ataque, caida):
    e = np.minimum(t / ataque, 1.0) if ataque > 0 else np.ones_like(t)
    return e * np.exp(-t / caida)


def filtro(x, tipo, f):
    return sosfilt(butter(2, f, tipo, fs=SR, output="sos"), x)


def ruido(dur):
    return RNG.standard_normal(int(SR * dur))


# ── Instrumentos ────────────────────────────────────────────────────────────────────────────────────────────────

def marimba(f, dur, caida=0.12, vol=1.0):
    """Barra de madera: el fundamental largo, el 4.º armónico corto (el «toc») y un golpe de mazo."""
    t = tiempo(dur)
    s = (np.sin(2 * np.pi * f * t) + 0.40 * np.sin(2 * np.pi * 3.93 * f * t) * np.exp(-t / 0.02)
         + 0.15 * np.sin(2 * np.pi * 9.2 * f * t) * np.exp(-t / 0.005))
    mazo = filtro(ruido(dur), "bandpass", [800, 4000]) * np.exp(-t / 0.003) * 0.15
    return vol * (s * env(t, 0.0015, caida) + mazo)


def cristal(f, dur, caida=0.35, vol=1.0):
    """Campanita de vidrio: parciales inarmónicos que se apagan a distinto paso."""
    t = tiempo(dur)
    s = (np.sin(2 * np.pi * f * t) + 0.45 * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t / (caida * 0.5))
         + 0.25 * np.sin(2 * np.pi * 5.40 * f * t) * np.exp(-t / (caida * 0.25))
         + 0.10 * np.sin(2 * np.pi * 8.93 * f * t) * np.exp(-t / 0.02))
    return vol * s * env(t, 0.001, caida)


def cuerda(f, dur, brillo=0.5, vol=1.0):
    """Cuerda punteada (Karplus-Strong), como un cuatro: el ruido inicial se vuelve tono."""
    n = int(SR * dur)
    p = max(2, int(SR / f))
    buf = filtro(RNG.uniform(-1, 1, p), "lowpass", 2000 + 8000 * brillo)
    y = np.zeros(n)
    y[:p] = buf
    for i in range(p, n):
        y[i] = 0.996 * 0.5 * (y[i - p] + y[i - p + 1])
    return vol * y * env(tiempo(dur), 0.0005, dur * 0.6)


def guira(dur, golpes=1, vol=1.0, brillo=6000):
    """Güira: raspado de metal, ruido muy agudo en ráfagas cortas."""
    t = tiempo(dur)
    x = filtro(ruido(dur), "highpass", brillo)
    largo = dur / golpes
    e = np.zeros_like(t)
    for k in range(golpes):
        tt = t - k * largo
        e += np.where(tt >= 0, np.minimum(tt / 0.004, 1) * np.exp(-np.maximum(tt, 0) / (largo * 0.35)), 0)
    return vol * x * e * 0.6


def tambora(dur, f=95, seco=0.0, vol=1.0):
    """Tambora: parche grave que baja de tono, y (seco > 0) el golpe del palo en el aro."""
    t = tiempo(dur)
    fi = f * (1 + 0.6 * np.exp(-t / 0.03))
    fase = 2 * np.pi * np.cumsum(fi) / SR
    cuerpo = np.sin(fase) * env(t, 0.001, 0.12)
    golpe = filtro(ruido(dur), "bandpass", [1500, 6000]) * np.exp(-t / 0.006) * seco
    return vol * (cuerpo + golpe)


def soplo(dur, f0, f1, ancho=0.3, vol=1.0):
    """Ruido de aire con un pasa-banda que se mueve de f0 a f1 (puf, brisa, ola)."""
    n = int(SR * dur)
    x = ruido(dur)
    salida = np.zeros(n)
    trozo = 256
    zi = None
    for i in range(0, n, trozo):
        fc = f0 + (f1 - f0) * i / n
        sos = butter(2, [max(fc * (1 - ancho), 40), min(fc * (1 + ancho), SR / 2 - 100)], "bandpass", fs=SR, output="sos")
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        # el estado del filtro pasa de un trozo al otro: sin clics al mover la banda
        salida[i:i + trozo], zi = sosfilt(sos, x[i:i + trozo], zi=zi)
    return vol * salida


def glis(f0, f1, dur, caida, vol=1.0):
    """Tono que se desliza (gota, coquí)."""
    t = tiempo(dur)
    f = f0 * (f1 / f0) ** (t / dur)
    return vol * np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.002, caida)


# ── Mezcla y acabado ────────────────────────────────────────────────────────────────────────────────────────────

def mezclar(partes, dur):
    total = np.zeros(int(SR * dur))
    for ini, x in partes:
        i = int(SR * ini)
        x = x[: max(0, len(total) - i)]
        total[i:i + len(x)] += x
    return total


def terminar(x, rms_db=-20.0):
    x = filtro(x, "highpass", 110)
    eco = np.zeros_like(x)
    for d, g in ((0.019, 0.14), (0.037, 0.08), (0.061, 0.04)):
        k = int(SR * d)
        eco[k:] += g * x[:-k]
    x = x + eco
    n = int(SR * 0.005)
    x[-n:] *= np.linspace(1, 0, n)          # sin clic al final
    rms = np.sqrt(np.mean(x ** 2)) + 1e-12
    x = x * (10 ** (rms_db / 20) / rms)
    pico = np.max(np.abs(x))
    if pico > 0.89:                          # -1 dBFS
        x = x * 0.89 / pico
    return (x * 32767).astype(np.int16)


# ── Los de sistema: un evento, tres paletas ─────────────────────────────────────────────────────────────────────

DO = 72  # Do5

def instrumento(paleta, f, dur, caida, vol=1.0):
    if paleta == "A":
        return marimba(f, dur, caida, vol)
    if paleta == "B":
        return cristal(f, dur, caida * 2.2, vol)
    return cuerda(f, dur, 0.6, vol)


def sistema(p):
    I = lambda n, d, c=0.12, v=1.0: instrumento(p, nota(n), d, c, v)
    return {
        # Entrada: un arpegio que abre (Do mayor con novena), la güira de brillo arriba
        "desktop-login": mezclar([(0.00, I(DO - 12, 2.2, 0.5)), (0.09, I(DO - 5, 2.0, 0.45, 0.8)),
                                  (0.18, I(DO, 1.9, 0.45, 0.8)), (0.27, I(DO + 4, 1.8, 0.4, 0.7)),
                                  (0.36, I(DO + 14, 1.6, 0.35, 0.6)), (0.30, guira(0.5, 1, 0.25))], 2.4),
        # A la papelera: un toque seco que cae
        "item-deleted": mezclar([(0, I(DO + 7, 0.25, 0.05)), (0.05, I(DO, 0.3, 0.06, 0.8)),
                                 (0.0, guira(0.12, 1, 0.3))], 0.4),
        # Vaciar la papelera: raspado largo de güira y el golpe de tambora
        "trash-empty": mezclar([(0, guira(0.45, 3, 0.8)), (0.38, tambora(0.4, 90, 0.6)),
                                (0.40, I(DO - 5, 0.3, 0.06, 0.5))], 0.85),
        # Sacar algo del Dock: un puf de aire
        "poof": mezclar([(0, soplo(0.35, 2500, 600, 0.4) * env(tiempo(0.35), 0.01, 0.09))], 0.4),
        # Captura: dos clics de madera, como un obturador
        "screen-capture": mezclar([(0, guira(0.05, 1, 0.6, 3000)), (0, I(DO + 19, 0.06, 0.012, 0.6)),
                                   (0.09, guira(0.05, 1, 0.5, 3000)), (0.09, I(DO + 12, 0.08, 0.015, 0.5))], 0.2),
        # El pop del volumen: corto y agudo, que se puede repetir mucho
        "audio-volume-change": mezclar([(0, I(DO + 12, 0.09, 0.02))], 0.1),
        # Conectar el cargador: dos notas que suben
        "power-plug": mezclar([(0, I(DO + 7, 0.4, 0.12)), (0.11, I(DO + 12, 0.5, 0.16))], 0.65),
        # Montar un disco (sube) y expulsarlo (baja)
        "device-added": mezclar([(0, I(DO, 0.3, 0.08)), (0.08, I(DO + 7, 0.35, 0.1))], 0.45),
        "device-removed": mezclar([(0, I(DO + 7, 0.3, 0.08)), (0.08, I(DO, 0.35, 0.1))], 0.45),
        # No se puede: tambora doble y madera apagada
        "dialog-error": mezclar([(0, tambora(0.3, 110, 0.4)), (0.10, tambora(0.3, 100, 0.3, 0.8)),
                                 (0.02, I(DO - 6, 0.2, 0.04, 0.4))], 0.45),
    }


# ── Las 14 alertas (Sound Effects): bocetos con nombre provisional ──────────────────────────────────────────────

def alertas():
    return [
        ("guira", mezclar([(0, guira(0.30, 2, 1.0))], 0.32)),
        ("tambora", mezclar([(0, tambora(0.35, 100, 0.7)), (0.12, tambora(0.3, 120, 0.4, 0.7))], 0.45)),
        ("caracol", mezclar([(0, soplo(0.6, 900, 1000, 0.08) * env(tiempo(0.6), 0.08, 0.25) * 1.5
                              + 0.4 * glis(nota(64), nota(65), 0.6, 0.3))], 0.65)),
        ("coqui", mezclar([(0, glis(nota(84), nota(86), 0.08, 0.05)), (0.12, glis(nota(88), nota(93), 0.14, 0.09))], 0.3)),
        ("ola", mezclar([(0, soplo(0.9, 300, 1800, 0.5) * env(tiempo(0.9), 0.3, 0.35))], 0.95)),
        ("gota", mezclar([(0, glis(nota(79), nota(91), 0.12, 0.06))], 0.18)),
        ("coco", mezclar([(0, marimba(nota(67), 0.15, 0.025)), (0.07, marimba(nota(60), 0.15, 0.03, 0.8))], 0.25)),
        ("bambu", mezclar([(0, marimba(nota(76), 0.3, 0.06)), (0.06, marimba(nota(81), 0.3, 0.07, 0.7)),
                           (0.12, marimba(nota(76), 0.3, 0.08, 0.5))], 0.45)),
        ("cristal", mezclar([(0, cristal(nota(88), 0.8, 0.3))], 0.8)),
        ("campana", mezclar([(0, cristal(nota(72), 1.2, 0.5)), (0, cristal(nota(79), 1.0, 0.4, 0.4))], 1.2)),
        ("marimba", mezclar([(0, marimba(nota(72), 0.4, 0.15)), (0.10, marimba(nota(79), 0.5, 0.18))], 0.65)),
        ("brisa", mezclar([(0, soplo(0.7, 1500, 3000, 0.3) * env(tiempo(0.7), 0.15, 0.25) * 0.7
                            + 0.5 * cristal(nota(91), 0.7, 0.3))], 0.75)),
        ("trueno", mezclar([(0, filtro(ruido(0.7), "lowpass", 300) * env(tiempo(0.7), 0.02, 0.2) * 2
                             + tambora(0.7, 60, 0.0, 0.8))], 0.75)),
        ("cuatro", mezclar([(0, cuerda(nota(69), 0.6, 0.7)), (0.07, cuerda(nota(76), 0.6, 0.7, 0.8))], 0.7)),
    ]


def main():
    salida = sys.argv[1]
    os.makedirs(os.path.join(salida, "sistema"), exist_ok=True)
    os.makedirs(os.path.join(salida, "alertas"), exist_ok=True)
    for p in "ABC":
        for evento, x in sistema(p).items():
            wavfile.write(os.path.join(salida, "sistema", f"{evento}-{p}.wav"), SR, terminar(x))
    for i, (nombre, x) in enumerate(alertas(), 1):
        wavfile.write(os.path.join(salida, "alertas", f"{i:02d}-{nombre}.wav"), SR, terminar(x, -21.0))


if __name__ == "__main__":
    main()
