#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Diálogos de la Mac para el menú Apple (applemenu@macos), en GTK3.

Modos:
  - forcequit : la ventana «Force Quit Applications» (lista por wmctrl, X11).
  - restart   : «Are you sure you want to restart…» con la cuenta regresiva.
  - shutdown  : lo mismo para apagar.
  - logoff    : lo mismo para cerrar la sesión.

Los tres de confirmación son el de Catalina medido en c42 (ver ConfirmDialog):
nunca sale encima el diálogo de Cinnamon: Logout va con --no-prompt y sin plan B
que lo abra; Restart y Shut Down piden RequestReboot/RequestShutdown al gestor
de sesión, que no abren diálogo (ver SESION_PETICION). «Reopen windows when logging back in» es el guardado
de sesión de Cinnamon (org.cinnamon.SessionManager auto-save-session).

Uso:
    python3 applemenu.py --mode forcequit
    python3 applemenu.py --mode restart [--seconds 60] [--print-json]
    python3 applemenu.py --mode restart --prueba   # lo enseña y no hace nada
"""

import argparse
import json
import os
import re
import signal
import subprocess
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Set, Tuple

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, Gio, GLib, Gdk  # noqa: E402


# ──────────────────────────────────────────────────────────────────────────────
# Force Quit strings
# ──────────────────────────────────────────────────────────────────────────────
FQ_TITLE = "Force Quit Applications"
FQ_SUBTITLE = "If an app doesn’t respond for a while, select its name and click Force Quit."
FQ_HINT = "You can open this window by pressing Command-Option-Escape."


# ──────────────────────────────────────────────────────────────────────────────
# Apagar y reiniciar se piden al gestor de sesión con RequestShutdown y
# RequestReboot, que NO abren diálogo. cinnamon-session-quit --reboot --no-prompt
# no sirve: --no-prompt solo se respeta en Logout; para apagar y reiniciar
# reenvía Shutdown()/Reboot(), y el gestor de sesión atiende esos con su propio
# cinnamon-session-quit interactivo, o sea el diálogo de Cinnamon encima de este
# (José, 13-10-2026). Si el gestor no contesta, systemctl de plan B.
SESION_PETICION = ["gdbus", "call", "--session", "--dest", "org.gnome.SessionManager",
                   "--object-path", "/org/gnome/SessionManager",
                   "--method"]
SESION_METODO = "org.gnome.SessionManager."


# Confirm dialog presets (wording follows your screenshots)
# ──────────────────────────────────────────────────────────────────────────────
CONF_PRESETS: Dict[str, Dict[str, object]] = {
    "shutdown": {
        "title": "Are you sure you want to shut down your computer now?",
        "countdown": "If you do nothing, the computer will shut down automatically\nin {n} seconds.",
        "action_label": "Shut Down",
        "default_reopen": True,
        "primary_cmd": SESION_PETICION + [SESION_METODO + "RequestShutdown"],
        "wait_primary": True,
        "fallback_cmds": [
            ["systemctl", "poweroff"],
            ["shutdown", "-h", "now"],
        ],
    },
    "restart": {
        "title": "Are you sure you want to restart your computer now?",
        "countdown": "If you do nothing, the computer will restart automatically\nin {n} seconds.",
        "action_label": "Restart",
        "default_reopen": True,
        "primary_cmd": SESION_PETICION + [SESION_METODO + "RequestReboot"],
        "wait_primary": True,
        "fallback_cmds": [
            ["systemctl", "reboot"],
            ["shutdown", "-r", "now"],
        ],
    },
    "logoff": {
        "title": "Are you sure you want to quit all applications\nand log out now?",
        "countdown": "If you do nothing, you will be logged out automatically in\n{n} seconds.",
        "action_label": "Log Out",
        "default_reopen": False,
        "primary_cmd": ["cinnamon-session-quit", "--logout", "--no-prompt"],
        # Sin plan B: «cinnamon-session-quit --logout» sin --no-prompt abría el
        # diálogo del sistema encima de este (José: que no salga).
        "fallback_cmds": [],
    },
}


DEFAULT_COUNTDOWN_SECONDS = 60


# ──────────────────────────────────────────────────────────────────────────────
# Force Quit: data + collection (wmctrl)
# ──────────────────────────────────────────────────────────────────────────────
@dataclass
class AppEntry:
    wmclass_raw: str
    name: str
    icon_name: str
    pids: List[int] = field(default_factory=list)


def prettify(s: str) -> str:
    if not s:
        return ""
    s = s.strip()
    s = re.sub(r"[_\-]+", " ", s)
    if s == s.lower():
        s = s[:1].upper() + s[1:]
    return s


def _run_wmctrl() -> str:
    return subprocess.check_output(["wmctrl", "-lpGx"], text=True, stderr=subprocess.DEVNULL)


def _parse_wmctrl(text: str) -> List[Tuple[str, int, str, str]]:
    out: List[Tuple[str, int, str, str]] = []
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue

        parts = line.split(None, 8)
        if len(parts) < 9:
            continue

        wid_hex = parts[0]
        pid_s = parts[2]
        wmclass = parts[7] or ""
        title = parts[8] or ""

        # Ignore Plank (any variant)
        if any(n in wmclass.lower() or n in title.lower() for n in ("plank", "muelle")):
            continue

        try:
            pid = int(pid_s)
        except Exception:
            pid = -1
        if pid <= 0:
            continue

        out.append((wid_hex, pid, wmclass, title))
    return out


def _resolve_icon_and_name(wmclass: str) -> Tuple[str, str]:
    """
    Map WM_CLASS -> (icon_name, display_name)
    Special cases:
      - nemo-desktop => name "Finder" + icon from Nemo (theme-based)
    """
    cls = wmclass
    if "." in wmclass:
        cls = wmclass.split(".")[-1]
    cls_low = cls.lower().strip()

    # Special-case: nemo-desktop acts as Finder
    if cls_low == "nemo-desktop":
        return ("nemo", "Finder")

    # Best-effort: match DesktopAppInfo via StartupWMClass / desktop id
    try:
        for appinfo in Gio.AppInfo.get_all():
            if not isinstance(appinfo, Gio.DesktopAppInfo):
                continue
            d: Gio.DesktopAppInfo = appinfo

            startup = (d.get_startup_wm_class() or "").lower()
            if startup and startup == cls_low:
                icon = d.get_icon()
                icon_name = icon.to_string() if icon else ""
                name = d.get_display_name() or d.get_name() or prettify(cls)
                return (icon_name, name)

            app_id = (d.get_id() or "").lower()
            if app_id.startswith(cls_low) or cls_low in app_id:
                icon = d.get_icon()
                icon_name = icon.to_string() if icon else ""
                name = d.get_display_name() or d.get_name() or prettify(cls)
                return (icon_name, name)
    except Exception:
        pass

    return ("application-x-executable", prettify(cls))


def collect_apps() -> List[AppEntry]:
    try:
        raw = _run_wmctrl()
    except Exception:
        return []

    rows = _parse_wmctrl(raw)

    grouped: Dict[str, Set[int]] = {}
    for _wid, pid, wmclass, _title in rows:
        if any(n in (wmclass or "").lower() for n in ("plank", "muelle")):
            continue
        grouped.setdefault(wmclass, set()).add(pid)

    apps: List[AppEntry] = []
    for wmclass, pids_set in grouped.items():
        if any(n in (wmclass or "").lower() for n in ("plank", "muelle")):
            continue
        icon_name, name = _resolve_icon_and_name(wmclass)
        pids = sorted(list(pids_set))
        apps.append(AppEntry(wmclass_raw=wmclass, name=name, icon_name=icon_name, pids=pids))

    # Finder first, then alpha
    def sort_key(a: AppEntry):
        return (0 if a.name == "Finder" else 1, a.name.lower())

    apps.sort(key=sort_key)
    return apps


# ──────────────────────────────────────────────────────────────────────────────
# Force Quit window (GTK3)
# ──────────────────────────────────────────────────────────────────────────────
class ForceQuitWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title=FQ_TITLE)
        # macOS reference size: ~360x390, resizable
        self.set_default_size(360, 390)
        self.set_resizable(True)
        # Hint as dialog so WM avoids maximize controls on Cinnamon themes.
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        self.set_border_width(12)
        self.connect("realize", self._on_realize_disable_maximize)

        self._apps: List[AppEntry] = collect_apps()
        self._selected: Optional[AppEntry] = None

        vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.add(vbox)

        subtitle = Gtk.Label(label=FQ_SUBTITLE)
        subtitle.set_xalign(0.0)
        subtitle.set_line_wrap(True)
        vbox.pack_start(subtitle, False, False, 0)

        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_hexpand(True)
        scroller.set_vexpand(True)
        vbox.pack_start(scroller, True, True, 0)

        self.listbox = Gtk.ListBox()
        self.listbox.set_hexpand(True)
        self.listbox.set_vexpand(True)
        self.listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.listbox.connect("row-selected", self._on_row_selected)
        scroller.add(self.listbox)

        self._populate()

        bottom = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        vbox.pack_start(bottom, False, False, 0)

        hint = Gtk.Label(label=FQ_HINT)
        hint.set_xalign(0.0)
        hint.set_line_wrap(True)
        hint.set_hexpand(True)
        bottom.pack_start(hint, True, True, 0)

        self.force_btn = Gtk.Button(label="Force Quit")
        self.force_btn.set_sensitive(False)
        self.force_btn.connect("clicked", self._on_force_quit)
        bottom.pack_start(self.force_btn, False, False, 0)

        self.connect("destroy", Gtk.main_quit)

    def _on_realize_disable_maximize(self, *_args):
        # Keep manual resize but disable maximize capability when supported by WM.
        try:
            gdk_win = self.get_window()
            if gdk_win is None:
                return
            funcs = Gdk.WMFunction.MOVE | Gdk.WMFunction.RESIZE | Gdk.WMFunction.CLOSE
            gdk_win.set_functions(funcs)
        except Exception:
            pass

    def _populate(self):
        for child in self.listbox.get_children():
            self.listbox.remove(child)

        if not self._apps:
            row = Gtk.ListBoxRow()
            lbl = Gtk.Label(label="No running applications")
            lbl.set_xalign(0.0)
            lbl.set_line_wrap(True)
            for m in ("top", "bottom", "start", "end"):
                getattr(lbl, f"set_margin_{m}")(8)
            row.add(lbl)
            row.set_selectable(False)
            self.listbox.add(row)
            self.listbox.show_all()
            return

        theme = Gtk.IconTheme.get_default()

        for app in self._apps:
            row = Gtk.ListBoxRow()
            row._app = app  # type: ignore

            h = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            h.set_margin_top(6)
            h.set_margin_bottom(6)
            h.set_margin_start(10)
            h.set_margin_end(10)

            icon_name = (app.icon_name or "").strip()
            img = None

            # 1) icon name exists in theme
            if icon_name and theme.has_icon(icon_name):
                img = Gtk.Image.new_from_icon_name(icon_name, Gtk.IconSize.DND)

            # 2) icon string looks like a path
            if img is None and icon_name.startswith("/"):
                try:
                    img = Gtk.Image.new_from_file(icon_name)
                except Exception:
                    img = None

            # 3) fallback
            if img is None:
                img = Gtk.Image.new_from_icon_name("application-x-executable", Gtk.IconSize.DND)

            img.set_pixel_size(20)
            h.pack_start(img, False, False, 0)

            lbl = Gtk.Label(label=app.name)
            lbl.set_xalign(0.0)
            lbl.set_hexpand(True)
            lbl.set_ellipsize(3)  # END
            h.pack_start(lbl, True, True, 0)

            row.add(h)
            self.listbox.add(row)

        self.listbox.show_all()

    def _on_row_selected(self, _lb, row):
        self._selected = None
        self.force_btn.set_sensitive(False)
        if not row:
            return
        app = getattr(row, "_app", None)
        if isinstance(app, AppEntry) and app.pids:
            self._selected = app
            self.force_btn.set_sensitive(True)

    def _on_force_quit(self, _btn):
        if not self._selected or not self._selected.pids:
            return

        pids = list(self._selected.pids)

        # TERM then (after 1.2s) KILL
        for pid in pids:
            try:
                os.kill(pid, signal.SIGTERM)
            except Exception:
                pass

        def kill_later():
            for pid in pids:
                try:
                    os.kill(pid, signal.SIGKILL)
                except Exception:
                    pass
            return False

        GLib.timeout_add(1200, kill_later)
        self.close()


# ──────────────────────────────────────────────────────────────────────────────
# Diálogo de Restart / Shut Down / Log Out, como el de Catalina (c42)
# ──────────────────────────────────────────────────────────────────────────────
# Medido en la captura de la Mac mini a 1x:
#   ventana de 416 × 196: franja superior de 21 px (degradado #3B3B3C → #313233,
#   línea negra debajo), cuerpo #2A2B2C, borde de 1 px #545556, esquinas de 5;
#   ícono: círculo #8B8D8E de 64 px a 20 px del borde y 21 px bajo la franja;
#   texto desde x 91, #DEDFDF: título en negrita (13 px) y la cuenta regresiva
#   en chico (11 px); casilla de 14 × 14 #4B4E51;
#   botones de 70 × 19 a 20 px del borde derecho y del de abajo, 14 px entre
#   ellos: Cancel #5F6061 y la acción en azul (#165EE1 → #1555CB).
# La fuente es SF (obligatoria): «.SF NS».
# Los íconos se dibujan aquí: ningún archivo de Apple.

ANCHO, ALTO, FRANJA, SOMBRA = 416, 196, 21, 24

CSS_DIALOGO = b"""
#mac-dialogo { background: transparent; }
#mac-caja {
  background-color: #2a2b2c;
  border: 1px solid #545556;
  border-radius: 5px;
  box-shadow: 0 10px 24px rgba(0, 0, 0, 0.55);
}
#mac-franja {
  background-image: linear-gradient(to bottom, #3b3b3c, #313233);
  border-bottom: 1px solid #000000;
  border-radius: 5px 5px 0 0;
}
#mac-titulo { font-family: ".SF NS"; font-weight: bold; font-size: 13px; color: #dedfdf; }
#mac-cuenta { font-family: ".SF NS"; font-size: 11px; color: #dedfdf; }
#mac-casilla, #mac-casilla label { font-family: ".SF NS"; font-size: 13px; color: #dedfdf; }
#mac-casilla check {
  min-width: 14px; min-height: 14px; margin: 0 6px 0 0;
  border-radius: 3px; border: 1px solid #5a5d60;
  background-image: none; background-color: #4b4e51;
}
#mac-casilla check:checked { background-color: #165ee1; border-color: #165ee1; color: #ffffff; }
button.mac-boton {
  font-family: ".SF NS"; font-size: 13px; color: #e7e7e7;
  min-height: 19px; min-width: 50px; padding: 0 10px; margin: 0; outline: none;
  border-radius: 5px; border: none; box-shadow: none; text-shadow: none;
  background-image: none; background-color: #5f6061;
}
button.mac-boton label { padding: 0; margin: 0; min-width: 0; }
button.mac-boton:hover { background-color: #6a6b6c; }
button.mac-boton.mac-boton-accion { background-image: linear-gradient(to bottom, #165ee1, #1555cb); color: #ffffff; }
button.mac-boton.mac-boton-accion:hover { background-image: linear-gradient(to bottom, #2a6cec, #1a5ed6); }
"""


def _foto_de_la_cuenta():
    """La foto de la cuenta, la misma del login y del bloqueo: la de AccountsService (Users & Groups). Sin ella, None."""
    ruta = "/var/lib/AccountsService/icons/" + GLib.get_user_name()
    try:
        if os.path.isfile(ruta):
            from gi.repository import GdkPixbuf
            return GdkPixbuf.Pixbuf.new_from_file_at_scale(ruta, 64, 64, False)
    except GLib.Error:
        pass
    return None


def _dibujar_icono(modo, cr):
    """El círculo gris de Catalina con su signo en blanco, a 64 × 64. En Log Out, la foto de la cuenta si tiene
    (José, 12-11-2026); la silueta de la captura de Catalina solo sin foto."""
    import math
    if modo not in ("restart", "shutdown"):
        foto = _foto_de_la_cuenta()
        if foto is not None:
            cr.arc(32, 32, 32, 0, 2 * math.pi)
            cr.clip()
            Gdk.cairo_set_source_pixbuf(cr, foto, 0, 0)
            cr.paint()
            return
    cr.set_source_rgb(139 / 255, 141 / 255, 142 / 255)
    cr.arc(32, 32, 32, 0, 2 * math.pi)
    cr.fill()
    cr.set_source_rgb(1, 1, 1)
    cr.set_line_width(2.6)
    cr.set_line_join(1)  # redondo
    cr.set_line_cap(1)
    if modo == "restart":
        # ◁ como en c42.
        cr.move_to(20, 32)
        cr.line_to(41, 19.5)
        cr.line_to(41, 44.5)
        cr.close_path()
        cr.stroke()
    elif modo == "shutdown":
        # ⏻: el arco con la raya arriba.
        cr.arc(32, 33, 13, -math.pi / 2 + 0.55, 3 * math.pi / 2 - 0.55)
        cr.stroke()
        cr.move_to(32, 16)
        cr.line_to(32, 31)
        cr.stroke()
    else:
        # La persona: Log Out cierra la sesión de alguien. En la captura 1.32.56 PM es una silueta llena
        # (cabeza y hombros en blanco) dentro del círculo gris, no un contorno.
        cr.save()
        cr.arc(32, 32, 32, 0, 2 * math.pi)
        cr.clip()
        cr.new_path()
        cr.arc(32, 25, 10.3, 0, 2 * math.pi)
        cr.fill()
        cr.save()
        cr.translate(32, 56)
        cr.scale(19, 13)
        cr.arc(0, 0, 1, 0, 2 * math.pi)
        cr.restore()
        cr.fill()
        cr.restore()


class ConfirmDialog(Gtk.Window):
    """Restart / Shut Down / Log Out con la cuenta regresiva de 60 s (c42)."""

    def __init__(self, mode: str, countdown_seconds: int, reopen_default: bool):
        if mode not in CONF_PRESETS:
            raise ValueError(f"Unknown mode: {mode}")
        super().__init__(title="")
        self.mode = mode
        self.p = CONF_PRESETS[mode]
        self.remaining = max(1, int(countdown_seconds))
        self.respuesta = Gtk.ResponseType.CANCEL
        self._timer_id = 0

        self.set_name("mac-dialogo")
        self.set_decorated(False)
        self.set_resizable(False)
        self.set_keep_above(True)
        self.set_skip_taskbar_hint(True)
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        self.set_position(Gtk.WindowPosition.CENTER)
        pantalla = self.get_screen()
        visual = pantalla.get_rgba_visual()
        if visual is not None and pantalla.is_composited():
            self.set_visual(visual)
            self.set_app_paintable(True)
            margen = SOMBRA
        else:
            margen = 0
        self.set_default_size(ANCHO + 2 * margen, ALTO + 2 * margen)

        css = Gtk.CssProvider()
        css.load_from_data(CSS_DIALOGO)
        Gtk.StyleContext.add_provider_for_screen(pantalla, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1)

        # El fondo, el borde y la sombra van en una caja: el Fixed (que pone
        # cada pieza en su píxel) no pinta su propio CSS.
        fondo = Gtk.Box()
        fondo.set_name("mac-caja")
        fondo.set_size_request(ANCHO, ALTO)
        fondo.set_margin_top(margen); fondo.set_margin_bottom(margen)
        fondo.set_margin_start(margen); fondo.set_margin_end(margen)
        caja = Gtk.Fixed()
        caja.set_size_request(ANCHO, ALTO)
        fondo.pack_start(caja, True, True, 0)
        self.add(fondo)

        franja = Gtk.Box()
        franja.set_name("mac-franja")
        franja.set_size_request(ANCHO - 2, FRANJA)
        caja.put(franja, 1, 1)

        icono = Gtk.DrawingArea()
        icono.set_size_request(64, 64)
        icono.connect("draw", lambda _w, cr: _dibujar_icono(self.mode, cr))
        caja.put(icono, 20, FRANJA + 21)

        derecha = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        derecha.set_size_request(ANCHO - 91 - 20, -1)
        caja.put(derecha, 91, FRANJA + 20)

        titulo = Gtk.Label(label=str(self.p["title"]).replace("\n", " "))
        titulo.set_name("mac-titulo")
        titulo.set_xalign(0.0)
        titulo.set_line_wrap(True)
        titulo.set_max_width_chars(36)   # sin tope, el ancho «natural» (todo el texto en una línea) ensancha la ventana
        titulo.set_size_request(ANCHO - 91 - 20, -1)
        derecha.pack_start(titulo, False, False, 0)

        self.countdown_lbl = Gtk.Label()
        self.countdown_lbl.set_name("mac-cuenta")
        self.countdown_lbl.set_xalign(0.0)
        self.countdown_lbl.set_line_wrap(True)
        self.countdown_lbl.set_max_width_chars(46)   # ídem: el ancho natural queda en lo que mide la columna
        self.countdown_lbl.set_size_request(ANCHO - 91 - 20, -1)
        self.countdown_lbl.set_margin_top(8)
        derecha.pack_start(self.countdown_lbl, False, False, 0)

        self.reopen_cb = Gtk.CheckButton.new_with_label("Reopen windows when logging back in")
        self.reopen_cb.set_name("mac-casilla")
        self.reopen_cb.set_active(bool(reopen_default))
        self.reopen_cb.set_can_focus(False)
        self.reopen_cb.set_margin_top(6)
        derecha.pack_start(self.reopen_cb, False, False, 0)

        cancelar = Gtk.Button(label="Cancel")
        cancelar.get_style_context().add_class("mac-boton")
        cancelar.set_size_request(70, 19)
        cancelar.connect("clicked", lambda *_: self._terminar(Gtk.ResponseType.CANCEL))
        accion = Gtk.Button(label=str(self.p["action_label"]))
        accion.get_style_context().add_class("mac-boton")
        accion.get_style_context().add_class("mac-boton-accion")
        accion.set_size_request(70, 19)
        accion.connect("clicked", lambda *_: self._terminar(Gtk.ResponseType.OK))
        # Pegados a la derecha, a 16 px del borde interior (con el borde quedan
        # los 20 de la Mac: c42, x 241–310 y 325–394), 14 entre ellos. Miden 70
        # como mínimo y crecen con el texto, como «Shut Down» en la Mac.
        fila = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        fila.set_size_request(ANCHO - 16, 19)
        fila.pack_end(accion, False, False, 0)
        fila.pack_end(cancelar, False, False, 0)
        caja.put(fila, 0, ALTO - 20 - 19)

        # ⏎ hace la acción, ⎋ cancela: como en la Mac.
        self.connect("key-press-event", self._on_tecla)
        self.connect("delete-event", lambda *_: (self._terminar(Gtk.ResponseType.CANCEL), True)[1])
        self.connect("destroy", self._on_destroy)

        self._timer_id = GLib.timeout_add(1000, self._tick)
        self._update_countdown()
        self.show_all()
        accion.grab_focus()
        # Al frente y con el teclado, como en la Mac: ⏎ y ⎋ funcionan de una.
        GLib.idle_add(self._al_frente)

    def _al_frente(self):
        try:
            self.present_with_time(Gdk.CURRENT_TIME)
            ventana = self.get_window()
            if ventana is not None:
                ventana.focus(Gdk.CURRENT_TIME)
        except Exception:
            pass
        return False

    def _on_tecla(self, _w, event):
        if event.keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter):
            self._terminar(Gtk.ResponseType.OK)
            return True
        if event.keyval == Gdk.KEY_Escape:
            self._terminar(Gtk.ResponseType.CANCEL)
            return True
        return False

    def _terminar(self, respuesta):
        self.respuesta = respuesta
        Gtk.main_quit()

    def run(self):
        Gtk.main()
        return self.respuesta

    def _update_countdown(self):
        tmpl = str(self.p["countdown"]).replace("\n", " ")
        self.countdown_lbl.set_text(tmpl.format(n=self.remaining))

    def _tick(self):
        self.remaining -= 1
        if self.remaining <= 0:
            self._timer_id = 0
            self._terminar(Gtk.ResponseType.OK)
            return False
        self._update_countdown()
        return True

    def _on_destroy(self, *_args):
        if self._timer_id:
            try:
                GLib.source_remove(self._timer_id)
            except Exception:
                pass
            self._timer_id = 0


# El aviso del invitado al cerrar sesión (captura de José, 1.32.11 PM, a 1x):
# la hoja mide 442 × 158 con la franja de 24 px; el triángulo de aviso, de
# 58 px, a 22 px del borde y 19 bajo la franja; el texto desde x 92; los
# botones de 21 px de alto a 20 px del borde derecho y del de abajo, 12 px
# entre ellos: Cancel (71 px, el de ⏎, con el aro azul) y «Delete Files & Log Out».
ANCHO_INV, ALTO_INV, FRANJA_INV = 442, 158, 24

CSS_INVITADO = b"""
#mac-inv-titulo { font-family: ".SF NS"; font-weight: bold; font-size: 13px; color: #dedfdf; }
#mac-inv-texto { font-family: ".SF NS"; font-size: 11px; color: #dedfdf; }
button.mac-boton-inv {
  font-family: ".SF NS"; font-size: 13px; color: #e7e7e7;
  min-height: 21px; min-width: 50px; padding: 0 10px; margin: 0; outline: none;
  border-radius: 5px; border: 1px solid transparent; box-shadow: none; text-shadow: none;
  background-image: none; background-color: #5f6061;
}
button.mac-boton-inv label { padding: 0; margin: 0; min-width: 0; }
button.mac-boton-inv:hover { background-color: #6a6b6c; }
button.mac-boton-inv.mac-boton-pordefecto { border: 2px solid rgba(34, 110, 232, 0.85); }
"""


def _dibujar_aviso(cr):
    """El triángulo amarillo de aviso, a 58 × 58: va dibujado, no es un archivo de Apple."""
    import math
    r = 7.0
    pts = [(29, 3), (55, 51), (3, 51)]
    cr.set_line_join(1)
    cr.set_line_width(5)
    cr.set_source_rgb(0.93, 0.70, 0.05)
    cr.move_to(*pts[0]); cr.line_to(*pts[1]); cr.line_to(*pts[2]); cr.close_path()
    cr.stroke_preserve()
    cr.fill()
    cr.set_source_rgb(0.10, 0.09, 0.05)
    cr.set_line_width(5)
    cr.set_line_cap(1)
    cr.move_to(29, 20); cr.line_to(29, 35)
    cr.stroke()
    cr.arc(29, 43, 3.0, 0, 2 * math.pi)
    cr.fill()


class GuestLogoutDialog(Gtk.Window):
    """«If you log out, your files will be deleted»: el invitado de Catalina al cerrar sesión."""

    TITULO = "If you log out, your files will be deleted."
    TEXTO = ("You are logged in as a guest user. Logging out deletes all files and information "
             "in the guest user home folder. These files cannot be recovered.")

    def __init__(self):
        super().__init__(title="")
        self.respuesta = Gtk.ResponseType.CANCEL

        self.set_name("mac-dialogo")
        self.set_decorated(False)
        self.set_resizable(False)
        self.set_keep_above(True)
        self.set_skip_taskbar_hint(True)
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        self.set_position(Gtk.WindowPosition.CENTER)
        pantalla = self.get_screen()
        visual = pantalla.get_rgba_visual()
        if visual is not None and pantalla.is_composited():
            self.set_visual(visual)
            self.set_app_paintable(True)
            margen = SOMBRA
        else:
            margen = 0
        self.set_default_size(ANCHO_INV + 2 * margen, ALTO_INV + 2 * margen)

        for css in (CSS_DIALOGO, CSS_INVITADO):
            prov = Gtk.CssProvider()
            prov.load_from_data(css)
            Gtk.StyleContext.add_provider_for_screen(pantalla, prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1)

        fondo = Gtk.Box()
        fondo.set_name("mac-caja")
        fondo.set_size_request(ANCHO_INV, ALTO_INV)
        fondo.set_margin_top(margen); fondo.set_margin_bottom(margen)
        fondo.set_margin_start(margen); fondo.set_margin_end(margen)
        caja = Gtk.Fixed()
        caja.set_size_request(ANCHO_INV, ALTO_INV)
        fondo.pack_start(caja, True, True, 0)
        self.add(fondo)

        franja = Gtk.Box()
        franja.set_name("mac-franja")
        franja.set_size_request(ANCHO_INV - 2, FRANJA_INV)
        caja.put(franja, 1, 1)

        icono = Gtk.DrawingArea()
        icono.set_size_request(58, 58)
        icono.connect("draw", lambda _w, cr: _dibujar_aviso(cr))
        caja.put(icono, 22, FRANJA_INV + 19)

        ancho_texto = ANCHO_INV - 92 - 20
        titulo = Gtk.Label(label=self.TITULO)
        titulo.set_name("mac-inv-titulo")
        titulo.set_xalign(0.0)
        titulo.set_size_request(ancho_texto, -1)
        caja.put(titulo, 92, FRANJA_INV + 21)

        texto = Gtk.Label(label=self.TEXTO)
        texto.set_name("mac-inv-texto")
        texto.set_xalign(0.0)
        texto.set_yalign(0.0)
        texto.set_line_wrap(True)
        texto.set_max_width_chars(36)   # ídem: sin tope el ancho natural ensancha la ventana
        texto.set_size_request(ancho_texto, -1)
        caja.put(texto, 92, FRANJA_INV + 44)

        cancelar = Gtk.Button(label="Cancel")
        cancelar.get_style_context().add_class("mac-boton-inv")
        cancelar.get_style_context().add_class("mac-boton-pordefecto")
        cancelar.set_size_request(71, 21)
        cancelar.connect("clicked", lambda *_: self._terminar(Gtk.ResponseType.CANCEL))
        borrar = Gtk.Button(label="Delete Files & Log Out")
        borrar.get_style_context().add_class("mac-boton-inv")
        borrar.connect("clicked", lambda *_: self._terminar(Gtk.ResponseType.OK))
        fila = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        fila.set_size_request(ANCHO_INV - 16, 21)
        fila.pack_end(borrar, False, False, 0)
        fila.pack_end(cancelar, False, False, 0)
        caja.put(fila, 0, ALTO_INV - 21 - 20)

        # ⏎ es Cancel (lo destructivo no es el de por defecto) y ⎋ también.
        self.connect("key-press-event", self._on_tecla)
        self.connect("delete-event", lambda *_: (self._terminar(Gtk.ResponseType.CANCEL), True)[1])
        self.show_all()
        cancelar.grab_focus()
        GLib.idle_add(self._al_frente)

    def _al_frente(self):
        try:
            self.present_with_time(Gdk.CURRENT_TIME)
            ventana = self.get_window()
            if ventana is not None:
                ventana.focus(Gdk.CURRENT_TIME)
        except Exception:
            pass
        return False

    def _on_tecla(self, _w, event):
        if event.keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter, Gdk.KEY_Escape):
            self._terminar(Gtk.ResponseType.CANCEL)
            return True
        return False

    def _terminar(self, respuesta):
        self.respuesta = respuesta
        Gtk.main_quit()

    def run(self):
        Gtk.main()
        return self.respuesta


def _sesion_de_invitado() -> bool:
    """La cuenta temporal de LightDM se llama guest-XXXXXX."""
    return (os.environ.get("USER") or GLib.get_user_name() or "").startswith("guest-")


def _reabrir_ventanas_actual() -> bool:
    """«Reopen windows» es el guardado de sesión de Cinnamon."""
    try:
        return bool(Gio.Settings.new("org.cinnamon.SessionManager").get_boolean("auto-save-session"))
    except Exception:
        return False


def _guardar_reabrir_ventanas(valor: bool) -> None:
    try:
        Gio.Settings.new("org.cinnamon.SessionManager").set_boolean("auto-save-session", bool(valor))
        Gio.Settings.sync()
    except Exception:
        pass


def sesiones_graficas_ajenas(sesiones: List[dict], propia: str, mi_usuario: str) -> List[str]:
    """De las sesiones de logind (dicts con Id, Name, Type, Class, State), los usuarios con OTRA sesión gráfica
    abierta: Type x11 o wayland, Class user, que no se esté cerrando, y que sea de otra persona o una sesión
    gráfica distinta de la mía. Las de ssh (Type tty) NO cuentan: aquí casi siempre hay alguna abierta y no
    hay fuente de Apple que diga que cuenten como «otros usuarios conectados»."""
    usuarios = []
    for d in sesiones:
        if d.get("Id") == propia:
            continue
        if d.get("Type") in ("x11", "wayland", "mir") and d.get("Class") == "user" \
                and d.get("State") in ("active", "online"):
            usuarios.append(d.get("Name", ""))
    return usuarios


def otras_sesiones() -> List[str]:
    """Los usuarios con otra sesión gráfica abierta además de esta (ver sesiones_graficas_ajenas).
    MINT_APPLEMENU_OTRAS=1 la da por cierta (solo para las pruebas)."""
    if os.environ.get("MINT_APPLEMENU_OTRAS") == "1":
        return ["prueba"]
    try:
        propia = os.environ.get("XDG_SESSION_ID", "")
        salida = subprocess.run(["loginctl", "list-sessions", "--no-legend"], capture_output=True, text=True,
                                timeout=5).stdout
        sesiones = []
        for linea in salida.splitlines():
            partes = linea.split()
            if len(partes) < 3:
                continue
            info = subprocess.run(["loginctl", "show-session", partes[0], "-p", "Type", "-p", "Class",
                                   "-p", "State", "-p", "Name"], capture_output=True, text=True,
                                  timeout=5).stdout
            d = dict(l.split("=", 1) for l in info.splitlines() if "=" in l)
            d["Id"] = partes[0]
            sesiones.append(d)
        return sesiones_graficas_ajenas(sesiones, propia, os.environ.get("USER", ""))
    except (OSError, subprocess.SubprocessError):
        return []


# Reiniciar con otras sesiones gráficas: se pide a logind (systemctl reboot, interactivo), que exige la clave
# de administrador por polkit y la pide al agente (el diálogo de «Restarting may cause other users…»). Si no
# hay agente («Interactive authentication required») se cae al plan B: la confirmación de siempre.
# MINT_APPLEMENU_REBOOT cambia el comando (las pruebas usan pkcheck, que consulta sin reiniciar nada).
def reiniciar_con_otras_sesiones() -> str:
    """'ok' si logind aceptó, 'cancelado' si se negó la clave, 'sin-agente' si nadie pudo pedirla."""
    orden = os.environ.get("MINT_APPLEMENU_REBOOT")
    cmd = orden.split() if orden else ["systemctl", "reboot"]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
    except (OSError, subprocess.SubprocessError):
        return "sin-agente"
    if r.returncode == 0:
        return "ok"
    texto = (r.stderr + r.stdout).lower()
    if "interactive authentication required" in texto or "no authentication agent" in texto \
            or "challenge" in texto and "authentication" in texto:
        return "sin-agente"
    return "cancelado"


def _run_command(cmd: List[str], wait: bool = False) -> bool:
    """Lanza el comando. Con wait, espera y devuelve si salió bien (0): así un
    gestor de sesión que no contesta cae al plan B en vez de no hacer nada."""
    try:
        if wait:
            return subprocess.run(cmd, capture_output=True, timeout=15).returncode == 0
        subprocess.Popen(cmd)
        return True
    except Exception:
        return False


def execute_action(mode: str, reopen_windows: bool) -> bool:
    """
    Execute shutdown/restart/logoff. Returns True if we successfully launched a command.
    """
    preset = CONF_PRESETS[mode]
    primary = list(preset["primary_cmd"])  # type: ignore
    if _run_command(primary, wait=bool(preset.get("wait_primary"))):
        return True

    for fb in preset.get("fallback_cmds", []):  # type: ignore
        if _run_command(list(fb)):
            return True

    return False


# ──────────────────────────────────────────────────────────────────────────────
# Main
# ──────────────────────────────────────────────────────────────────────────────
def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", required=True, choices=["forcequit", "shutdown", "restart", "logoff", "guestlogout"])
    ap.add_argument("--seconds", type=int, default=DEFAULT_COUNTDOWN_SECONDS, help="Countdown seconds (confirm dialogs).")
    ap.add_argument("--print-json", action="store_true", help="Print result JSON to stdout (for applet).")
    ap.add_argument("--prueba", action="store_true",
                    help="Enseña el diálogo y no hace nada al confirmar ni al agotarse la cuenta: para medirlo.")
    args = ap.parse_args()

    if args.mode == "forcequit":
        win = ForceQuitWindow()
        win.show_all()
        Gtk.main()
        return 0

    # En una sesión de invitado, Log Out borra la cuenta: antes va el aviso de Catalina.
    if args.mode == "guestlogout" or (args.mode == "logoff" and _sesion_de_invitado()):
        resp = GuestLogoutDialog().run()
        did_execute = False
        if resp == Gtk.ResponseType.OK and not args.prueba:
            did_execute = execute_action("logoff", False)
        if args.print_json:
            print(json.dumps({"mode": "guestlogout", "confirmed": resp == Gtk.ResponseType.OK,
                              "executed": did_execute, "prueba": bool(args.prueba)}, ensure_ascii=False))
        return 0

    # Reiniciar con otros usuarios conectados: Catalina no enseña la confirmación de siempre sino «Restarting may
    # cause other users logged into this computer to lose unsaved changes» (captura 1.33.32 PM), con Name y
    # Password. Ese diálogo es el del agente de polkit de mint-macos (polkit/agente.py), que sale cuando
    # logind pide la clave de administrador para reiniciar con varias sesiones abiertas.
    if args.mode == "restart" and otras_sesiones() and not args.prueba:
        resultado = reiniciar_con_otras_sesiones()
        if args.print_json:
            print(json.dumps({"mode": "restart", "otras_sesiones": True, "resultado": resultado},
                             ensure_ascii=False))
        if resultado != "sin-agente":
            return 0          # se reinició o se canceló la clave: no hay nada más que preguntar
        # Plan B: sin agente que pida la clave, la confirmación de siempre.

    # Restart / Shut Down / Log Out: la casilla arranca como esté guardada
    # la sesión (en c42, desmarcada).
    dlg = ConfirmDialog(mode=args.mode, countdown_seconds=args.seconds,
                        reopen_default=_reabrir_ventanas_actual())
    resp = dlg.run()
    reopen = bool(dlg.reopen_cb.get_active())
    dlg.destroy()

    did_execute = False
    if resp == Gtk.ResponseType.OK and not args.prueba:
        _guardar_reabrir_ventanas(reopen)
        did_execute = execute_action(args.mode, reopen)

    if args.print_json:
        out = {
            "mode": args.mode,
            "confirmed": (resp == Gtk.ResponseType.OK),
            "reopen": reopen,
            "executed": did_execute,
            "prueba": bool(args.prueba),
            "seconds": int(args.seconds),
        }
        print(json.dumps(out, ensure_ascii=False))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
