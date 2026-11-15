/*
 * ⌘Tab de la Mac en Xfce (José, 15-11-2026: «sigue saliendo todas las ventanas»): un ícono por app, en el orden de uso, en
 * una tira centrada; el nombre solo bajo la elegida. Al soltar ⌘, esa app pasa al frente con todas sus ventanas. ⌘Tab
 * rápido (soltar antes de que salga la tira) cambia a la app anterior sin enseñarla. Con ⌘ abajo: Tab y ⇧Tab, ← → mueven,
 * Q cierra la app elegida, H la oculta, Esc sale. ⌘` sigue en xfwm4 (switch_window_key).
 *
 * Medidas de las capturas 13-cmd-tab-{claro,oscuro} de Monterey (referencias/monterey-20261015): celda de 133 px, ícono de
 * 128, el resaltado de 136 con esquinas de 10, la tira con esquinas de 18 y el nombre a 13 px en gris. Los mismos tiempos
 * que la extensión de Cinnamon (extensions/cmdtab@macos): keyd suelta Super un instante al mandar algunas teclas, así que
 * soltar ⌘ se toma como suelta pasados 40 ms.
 */
namespace Barra {

    const string CSS_CAMBIADOR = """
.mac-cambiador { background-color: rgba(44, 38, 51, 0.86); border-radius: 18px; padding: 16px 16px 8px 16px; }
.mac-cambiador.claro { background-color: rgba(241, 236, 241, 0.90); }
.mac-cambiador .mac-celda { border-radius: 10px; padding: 4px; }
.mac-cambiador .mac-celda.elegida { background-color: rgba(23, 15, 29, 0.85); }
.mac-cambiador.claro .mac-celda.elegida { background-color: rgba(209, 203, 209, 0.95); }
.mac-cambiador .mac-cambiador-nombre { font-family: ".SF NS", "Inter", sans-serif; font-size: 13px; color: #9a9a9a; }
.mac-cambiador.claro .mac-cambiador-nombre { color: #7a7a7a; }
""";

    public class Cambiador : Gtk.Window {
        const int ICONO = 128;
        const int CELDA = 136;
        const int MOSTRAR_MS = 150;   // ⌘Tab rápido: si ⌘ se suelta antes, no se enseña
        const int SUELTA_MS = 40;

        unowned Wnck.Screen pantalla;
        GenericArray<Wnck.Application> apps = new GenericArray<Wnck.Application> ();
        GenericArray<Gtk.Widget> celdas = new GenericArray<Gtk.Widget> ();
        Gtk.Box fila;
        Gtk.Label nombre;
        int elegida = 0;
        bool abierto = false;
        uint espera_mostrar = 0;
        uint espera_suelta = 0;
        static bool css_puesto = false;

        public Cambiador (Wnck.Screen pantalla) {
            Object (type: Gtk.WindowType.POPUP);
            this.pantalla = pantalla;
            if (!css_puesto) {
                css_puesto = true;
                var css = new Gtk.CssProvider ();
                try { css.load_from_data (CSS_CAMBIADOR); } catch (Error e) {}
                Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
            }
            app_paintable = true;
            var vis = get_screen ().get_rgba_visual ();
            if (vis != null) set_visual (vis);
            draw.connect ((c) => {
                c.set_operator (Cairo.Operator.SOURCE);
                c.set_source_rgba (0, 0, 0, 0);
                c.paint ();
                c.set_operator (Cairo.Operator.OVER);
                return false;
            });
            var caja = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            caja.get_style_context ().add_class ("mac-cambiador");
            fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            caja.pack_start (fila, false, false, 0);
            nombre = new Gtk.Label ("");
            nombre.get_style_context ().add_class ("mac-cambiador-nombre");
            nombre.halign = Gtk.Align.START;
            caja.pack_start (nombre, false, false, 0);
            add (caja);
            key_press_event.connect (tecla);
            key_release_event.connect (suelta);
        }

        static bool normal (Wnck.Window w) {
            var t = w.get_window_type ();
            return (t == Wnck.WindowType.NORMAL || t == Wnck.WindowType.DIALOG) && !w.is_skip_tasklist () && !Ventana.es_de_sistema (w);
        }

        /* Las apps en orden de uso: de la ventana de más arriba a la de más abajo en el apilado. */
        void juntar_apps () {
            apps = new GenericArray<Wnck.Application> ();
            unowned List<Wnck.Window> pila = pantalla.get_windows_stacked ();
            for (unowned List<Wnck.Window> l = pila.last (); l != null; l = l.prev) {
                var w = l.data;
                if (!normal (w)) continue;
                var a = w.get_application ();
                if (a == null) continue;
                bool ya = false;
                for (int i = 0; i < apps.length; i++) if (apps[i] == a) { ya = true; break; }
                if (!ya) apps.add (a);
            }
        }

        Wnck.Window? ventana_de (Wnck.Application a) {
            unowned List<Wnck.Window> pila = pantalla.get_windows_stacked ();
            for (unowned List<Wnck.Window> l = pila.last (); l != null; l = l.prev) {
                if (l.data.get_application () == a && normal (l.data)) return l.data;
            }
            return null;
        }

        /* El ícono de la app: el de su .desktop (por la clase de la ventana) en el tema; si no, el que da la ventana. */
        Gdk.Pixbuf? icono_de (Wnck.Application a) {
            var w = ventana_de (a);
            var tema = Gtk.IconTheme.get_default ();
            if (w != null) {
                string[] clases = { w.get_class_instance_name () ?? "", w.get_class_group_name () ?? "" };
                foreach (var c in clases) {
                    if (c == "") continue;
                    foreach (var id in new string[] { c + ".desktop", c.down () + ".desktop" }) {
                        var d = new DesktopAppInfo (id);
                        if (d != null && d.get_icon () != null) {
                            var info = tema.lookup_by_gicon (d.get_icon (), ICONO, Gtk.IconLookupFlags.FORCE_SIZE);
                            if (info != null) { try { return info.load_icon (); } catch (Error e) {} }
                        }
                    }
                    foreach (var ai in AppInfo.get_all ()) {
                        var d = ai as DesktopAppInfo;
                        if (d == null) continue;
                        var wm = d.get_startup_wm_class ();
                        if (wm != null && wm.down () == c.down () && d.get_icon () != null) {
                            var info = tema.lookup_by_gicon (d.get_icon (), ICONO, Gtk.IconLookupFlags.FORCE_SIZE);
                            if (info != null) { try { return info.load_icon (); } catch (Error e) {} }
                        }
                    }
                }
            }
            var p = a.get_icon ();
            return p != null ? p.scale_simple (ICONO, ICONO, Gdk.InterpType.BILINEAR) : null;
        }

        void armar () {
            foreach (var h in fila.get_children ()) h.destroy ();
            celdas = new GenericArray<Gtk.Widget> ();
            for (int i = 0; i < apps.length; i++) {
                var celda = new Gtk.EventBox ();
                celda.get_style_context ().add_class ("mac-celda");
                celda.set_size_request (CELDA, CELDA);
                var img = new Gtk.Image.from_pixbuf (icono_de (apps[i]));
                celda.add (img);
                int k = i;
                celda.enter_notify_event.connect (() => { elegir (k); return false; });
                celda.button_release_event.connect (() => { elegir (k); activar (); return true; });
                fila.pack_start (celda, false, false, 0);
                celdas.add (celda);
            }
            if (oscuro ()) get_style_context ().remove_class ("claro"); else get_style_context ().add_class ("claro");
            var caja = get_child ();
            if (oscuro ()) caja.get_style_context ().remove_class ("claro"); else caja.get_style_context ().add_class ("claro");
        }

        void elegir (int i) {
            if (apps.length == 0) return;
            elegida = (i % apps.length + apps.length) % apps.length;
            for (int k = 0; k < celdas.length; k++) {
                if (k == elegida) celdas[k].get_style_context ().add_class ("elegida");
                else celdas[k].get_style_context ().remove_class ("elegida");
            }
            var w = ventana_de (apps[elegida]);
            nombre.label = w != null ? nombre_app (w) : apps[elegida].get_name ();
            // El nombre centrado bajo la celda elegida (como en la captura), sin salirse de la tira.
            int min, nat;
            nombre.get_preferred_width (out min, out nat);
            nombre.margin_start = int.max (0, elegida * CELDA + CELDA / 2 - nat / 2);
        }

        /* ⌘Tab (o ⇧⌘Tab) desde la barra. */
        public void abrir (bool atras) {
            if (abierto) { elegir (elegida + (atras ? -1 : 1)); return; }
            juntar_apps ();
            if (apps.length < 2 && !atras) {
                if (apps.length == 1) traer (apps[0]);
                return;
            }
            abierto = true;
            armar ();
            elegir (atras ? apps.length - 1 : 1);
            // El teclado para este cambiador mientras ⌘ siga abajo: así llegan Tab, las flechas y el soltar ⌘.
            realize ();
            var seat = Gdk.Display.get_default ().get_default_seat ();
            show_all ();
            move (-10000, -10000);
            seat.grab (get_window (), Gdk.SeatCapabilities.KEYBOARD, false, null, null, null);
            espera_mostrar = Timeout.add (MOSTRAR_MS, () => {
                espera_mostrar = 0;
                int ancho, alto;
                get_preferred_width (null, out ancho);
                get_preferred_height (null, out alto);
                var g = Gdk.Display.get_default ().get_primary_monitor ().get_geometry ();
                move (g.x + (g.width - ancho) / 2, g.y + (g.height - alto) / 2);
                return Source.REMOVE;
            });
        }

        void cerrar () {
            abierto = false;
            if (espera_mostrar != 0) { Source.remove (espera_mostrar); espera_mostrar = 0; }
            if (espera_suelta != 0) { Source.remove (espera_suelta); espera_suelta = 0; }
            Gdk.Display.get_default ().get_default_seat ().ungrab ();
            hide ();
        }

        void traer (Wnck.Application a) {
            uint32 t = Gtk.get_current_event_time ();
            if (t == 0) t = (uint32) (get_monotonic_time () / 1000);
            var frente = ventana_de (a);
            foreach (unowned Wnck.Window w in a.get_windows ()) {
                if (!normal (w) || w == frente) continue;
                if (w.is_minimized ()) w.unminimize (t);
                w.activate (t);
            }
            if (frente != null) {
                if (frente.is_minimized ()) frente.unminimize (t);
                frente.activate (t);
            }
        }

        void activar () {
            if (!abierto) return;
            var a = apps.length > 0 ? apps[elegida] : null;
            cerrar ();
            if (a != null) traer (a);
        }

        bool es_super (uint kv) { return kv == Gdk.Key.Super_L || kv == Gdk.Key.Super_R || kv == Gdk.Key.Meta_L || kv == Gdk.Key.Meta_R; }

        bool tecla (Gdk.EventKey e) {
            if (espera_suelta != 0 && es_super (e.keyval)) { Source.remove (espera_suelta); espera_suelta = 0; return true; }
            switch (e.keyval) {
            case Gdk.Key.Tab: elegir (elegida + 1); return true;
            case Gdk.Key.ISO_Left_Tab: elegir (elegida - 1); return true;
            case Gdk.Key.Right: elegir (elegida + 1); return true;
            case Gdk.Key.Left: elegir (elegida - 1); return true;
            case Gdk.Key.Escape: cerrar (); return true;
            case Gdk.Key.q: case Gdk.Key.Q:
                foreach (unowned Wnck.Window w in apps[elegida].get_windows ()) w.close (e.time);
                Timeout.add (300, () => {
                    if (!abierto) return Source.REMOVE;
                    juntar_apps (); armar (); elegir (int.min (elegida, apps.length - 1));
                    return Source.REMOVE;
                });
                return true;
            case Gdk.Key.h: case Gdk.Key.H:
                foreach (unowned Wnck.Window w in apps[elegida].get_windows ()) if (normal (w)) w.minimize ();
                return true;
            }
            return true;
        }

        bool suelta (Gdk.EventKey e) {
            if (!es_super (e.keyval)) return true;
            if (espera_suelta != 0) Source.remove (espera_suelta);
            espera_suelta = Timeout.add (SUELTA_MS, () => { espera_suelta = 0; activar (); return Source.REMOVE; });
            return true;
        }
    }
}
