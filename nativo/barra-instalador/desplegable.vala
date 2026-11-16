/*
 * El menú que baja de un ícono de la barra, como los de Monterey: una caja con las esquinas redondeadas (10 px), un
 * título en negrita con su interruptor si lo tiene (Wi-Fi, Bluetooth), filas que se resaltan al pasar, separadores y
 * deslizadores (Sound). Sin compositor no hay transparencia: el fondo es liso y las esquinas se recortan con la forma
 * de la ventana (XShape). Se cierra con un clic afuera (toma el ratón y el teclado, como un menú de GTK) o con Esc.
 */
namespace Barra {

    const string CSS_DESPLEGABLE = """
.mac-desplegable { background-color: #2b2b2d; color: #ffffff; border: 1px solid rgba(255,255,255,0.14); border-radius: 10px; }
.mac-desplegable.claro { background-color: #ececec; color: #000000; border-color: rgba(0,0,0,0.18); }
.mac-desplegable.mac-flotante { background-color: transparent; border: none; }
.mac-desplegable.mac-flotante .mac-tarjeta { background-color: rgba(40,40,42,0.82); color: #ffffff; }
/* En claro, la tarjeta gris claro y no casi blanca: la parte llena del deslizador es blanca (como en Monterey) y sobre una
   tarjeta blanca no se veía (José, 15-11). En la captura de Monterey clara la barra vacía es ~10 % más oscura que la
   tarjeta y la llena, blanca; aquí, sin el tinte del fondo, el gris. */
.mac-desplegable.mac-flotante.claro .mac-tarjeta { background-color: rgba(222,222,222,0.92); color: #000000; }
/* La letra de los otros menús de la barra (barra_main.vala): .SF NS Menú a 10.5pt. */
.mac-desplegable label { font-family: ".SF NS Menú", ".SF NS", "Inter", sans-serif; font-size: 10.5pt; }
.mac-desplegable .mac-titulo { font-weight: bold; }
.mac-desplegable .mac-gris { opacity: 0.55; }
.mac-desplegable .mac-seccion { font-size: 11px; font-weight: bold; opacity: 0.55; }
.mac-desplegable button.mac-fila { background: none; border: none; box-shadow: none; padding: 3px 10px; border-radius: 5px; min-height: 0; color: inherit; }
.mac-desplegable button.mac-fila:hover { background-color: #0a64d8; color: #ffffff; }
/* el paso apagado del parpadeo al elegir (Desplegable.fila) */
.mac-desplegable button.mac-fila.apagada:hover { background-color: transparent; color: inherit; }
.mac-desplegable button.mac-fila:disabled { opacity: 0.45; }
.mac-desplegable separator { margin: 5px 10px; background-color: rgba(255,255,255,0.14); min-height: 1px; }
.mac-desplegable.claro separator { background-color: rgba(0,0,0,0.12); }
.mac-desplegable scale trough { min-height: 22px; border-radius: 11px; background-image: none; background-color: rgba(255,255,255,0.18); border: none; }
.mac-desplegable scale trough highlight { border-radius: 11px; background-image: none; background-color: #ffffff; border: none; }
.mac-desplegable scale slider { min-width: 22px; min-height: 22px; border-radius: 11px; background-image: none; background-color: #ffffff; margin: 0; border: 1px solid rgba(0,0,0,0.25); box-shadow: 0 1px 2px rgba(0,0,0,0.3); }
.mac-desplegable.claro scale trough highlight { background-color: #ffffff; }
.mac-desplegable.claro scale trough { background-color: rgba(0,0,0,0.12); box-shadow: inset 0 0 0 1px rgba(0,0,0,0.06); }
.mac-desplegable .mac-tarjeta { background-color: rgba(255,255,255,0.08); border-radius: 10px; padding: 8px; }
.mac-desplegable.claro .mac-tarjeta { background-color: rgba(255,255,255,0.75); }
.mac-desplegable .mac-redondo { background-color: rgba(255,255,255,0.18); border-radius: 50%; min-width: 26px; min-height: 26px; padding: 0; border: none; box-shadow: none; }
.mac-desplegable .mac-redondo.prendido { background-color: #0a64d8; }
""";

    public delegate void Accion ();

    public class Desplegable : Gtk.Window {
        protected Gtk.Box caja;
        public signal void cerrado ();
        protected bool visible_ahora = false;
        static bool css_puesto = false;

        void poner_claro () {
            if (oscuro ()) get_style_context ().remove_class ("claro"); else get_style_context ().add_class ("claro");
            queue_draw ();
        }

        public Desplegable (int ancho = 0) {
            Object (type: Gtk.WindowType.POPUP);
            if (!css_puesto) {
                css_puesto = true;
                var css = new Gtk.CssProvider ();
                try { css.load_from_data (CSS_DESPLEGABLE); } catch (Error e) {}
                Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
            }
            type_hint = Gdk.WindowTypeHint.DROPDOWN_MENU;
            get_style_context ().add_class ("mac-desplegable");
            // Claro u oscuro según el tema de ahora, y cada vez que cambia: Control Center se arma una sola vez y se
            // quedaba claro con Appearance en Dark (José, 15-11).
            poner_claro ();
            var ajustes = Gtk.Settings.get_default ();
            ajustes.notify["gtk-theme-name"].connect (poner_claro);
            ajustes.notify["gtk-application-prefer-dark-theme"].connect (poner_claro);
            caja = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            caja.margin = 5;
            if (ancho > 0) caja.set_size_request (ancho, -1);
            add (caja);
            add_events (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.KEY_PRESS_MASK);
            button_press_event.connect ((e) => {
                int w = get_allocated_width (), h = get_allocated_height ();
                if (e.x < 0 || e.y < 0 || e.x > w || e.y > h) { cerrar (); return true; }
                return false;
            });
            key_press_event.connect ((e) => { if (e.keyval == Gdk.Key.Escape) { cerrar (); return true; } return false; });
            size_allocate.connect ((a) => recortar (a.width, a.height));
        }

        static Gdk.FilterFunc? filtro_escape = null;

        void escape (bool tomar) {
            var d = get_display () as Gdk.X11.Display;
            if (d == null) return;
            unowned X.Display x = d.get_xdisplay ();
            var raiz = x.default_root_window ();
            int kc = x.keysym_to_keycode (X.string_to_keysym ("Escape"));
            Gdk.error_trap_push ();
            foreach (var m in new uint[] { 0, X.KeyMask.Mod2Mask, X.KeyMask.LockMask, X.KeyMask.Mod2Mask | X.KeyMask.LockMask }) {
                if (tomar) x.grab_key (kc, m, raiz, false, X.GrabMode.Async, X.GrabMode.Async);
                else x.ungrab_key (kc, m, raiz);
            }
            x.flush ();
            Gdk.error_trap_pop_ignored ();
            var root = Gdk.get_default_root_window ();
            if (filtro_escape != null) { root.remove_filter (filtro_escape); filtro_escape = null; }
            if (!tomar) return;
            filtro_escape = (xev, ev) => {
                X.Event* e = (X.Event*) xev;
                if (e->type == X.EventType.KeyPress && (int) e->xkey.keycode == kc) {
                    Idle.add (() => { cerrar (); return Source.REMOVE; });
                    return Gdk.FilterReturn.REMOVE;
                }
                return Gdk.FilterReturn.CONTINUE;
            };
            root.add_filter (filtro_escape);
        }

        /* Un deslizador que sigue al sistema: cada 250 ms, mientras el menú está abierto, se pone en lo que dice leer (el
           volumen o el brillo, venga el cambio de las teclas o de otro lado), sin volver a aplicarlo. */
        public delegate double LeerValor ();

        protected void seguir (Gtk.Range r, owned LeerValor leer) {
            Timeout.add (250, () => {
                if (!visible_ahora || r.get_parent () == null) return Source.REMOVE;
                double v = leer ();
                if (Math.fabs (v - r.get_value ()) >= 1.0) {
                    var id = Signal.lookup ("value-changed", typeof (Gtk.Range));
                    SignalHandler.block_matched (r, SignalMatchType.ID, id, 0, null, null, null);
                    r.set_value (v);
                    SignalHandler.unblock_matched (r, SignalMatchType.ID, id, 0, null, null, null);
                }
                return Source.CONTINUE;
            });
        }

        /* Las esquinas redondeadas sin compositor: la forma de la ventana. */
        void recortar (int w, int h) {
            var s = new Cairo.ImageSurface (Cairo.Format.A1, w, h);
            var c = new Cairo.Context (s);
            redondo (c, 0, 0, w, h, 10);
            c.fill ();
            var region = Gdk.cairo_region_create_from_surface (s);
            shape_combine_region (region);
        }

        /* Lo que cada menú arma al abrirse (Wi-Fi busca redes, Sound lee los dispositivos…). */
        public virtual void antes_de_mostrar () {}

        public void mostrar_en (int x, int y, Gtk.Window barra) {
            antes_de_mostrar ();
            caja.show_all ();
            Gtk.Requisition min, nat;
            get_preferred_size (out min, out nat);
            var g = barra.get_display ().get_primary_monitor ().get_geometry ();
            // Que no se salga por la derecha (el reloj y Control Center van pegados al borde).
            if (x + nat.width > g.x + g.width - 6) x = g.x + g.width - 6 - nat.width;
            move (x, y);
            show_all ();
            visible_ahora = true;
            // Solo el puntero (para cerrar con clic afuera): con el teclado agarrado, las teclas de volumen, brillo y mute no
            // le llegaban a quien las maneja con todo cerrado (la barra, xfce4-power-manager), y no hacían nada (José,
            // 16-11-2026). El menú toma el foco del teclado, para Escape; las teclas del sistema siguen yendo al sistema y
            // los deslizadores se mueven solos con los cambios (seguir).
            var seat = get_display ().get_default_seat ();
            seat.grab (get_window (), Gdk.SeatCapabilities.ALL_POINTING, true, null, null, null);
            present ();
            get_window ().focus (Gdk.CURRENT_TIME);
            // El gestor de ventanas no siempre le da el foco a un menú desplegable: Escape se agarra en la raíz mientras
            // está abierto (solo esa tecla), y lo cierra venga de donde venga, como en la Mac.
            escape (true);
        }

        public void cerrar () {
            if (!visible_ahora) return;
            visible_ahora = false;
            escape (false);
            get_display ().get_default_seat ().ungrab ();
            hide ();
            cerrado ();
        }

        public void limpiar () {
            foreach (var h in caja.get_children ()) h.destroy ();
        }

        /* «Wi-Fi» en negrita, con su interruptor a la derecha si lo tiene. */
        public Gtk.Switch? titulo (string texto, bool con_interruptor = false, bool prendido = false) {
            var b = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            b.margin_start = 10; b.margin_end = 10; b.margin_top = 4; b.margin_bottom = 4;
            var l = new Gtk.Label (texto);
            l.get_style_context ().add_class ("mac-titulo");
            l.xalign = 0;
            b.pack_start (l, true, true, 0);
            Gtk.Switch? s = null;
            if (con_interruptor) {
                s = new Gtk.Switch ();
                s.active = prendido;
                s.valign = Gtk.Align.CENTER;
                b.pack_end (s, false, false, 0);
            }
            caja.pack_start (b, false, false, 0);
            return s;
        }

        public void seccion (string texto) {
            var l = new Gtk.Label (texto);
            l.get_style_context ().add_class ("mac-seccion");
            l.xalign = 0;
            l.margin_start = 10; l.margin_top = 4; l.margin_bottom = 2;
            caja.pack_start (l, false, false, 0);
        }

        public void texto (string t, bool gris = false) {
            var l = new Gtk.Label (t);
            l.xalign = 0;
            l.margin_start = 10; l.margin_end = 10; l.margin_top = 2; l.margin_bottom = 2;
            if (gris) l.get_style_context ().add_class ("mac-gris");
            caja.pack_start (l, false, false, 0);
        }

        public void separador () {
            caja.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 0);
        }

        /* Una fila que se resalta al pasar; al hacer clic, cierra el menú y hace lo suyo. */
        public Gtk.Button fila (string texto, owned Accion hacer, Gtk.Widget? izquierda = null, string? derecha = null,
                                bool activa = true) {
            var b = new Gtk.Button ();
            b.get_style_context ().add_class ("mac-fila");
            b.relief = Gtk.ReliefStyle.NONE;
            var h = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            if (izquierda != null) h.pack_start (izquierda, false, false, 0);
            var l = new Gtk.Label (texto);
            l.xalign = 0;
            l.ellipsize = Pango.EllipsizeMode.END;
            l.max_width_chars = 30;
            h.pack_start (l, true, true, 0);
            if (derecha != null) {
                var d = new Gtk.Label (derecha);
                d.get_style_context ().add_class ("mac-gris");
                h.pack_end (d, false, false, 0);
            }
            b.add (h);
            b.sensitive = activa;
            /* Como los otros menús de la barra (MenuMac): la fila se apaga y se vuelve a encender, 80 ms cada paso, y
               después se cierra el menú y corre la acción. */
            bool parpadeando = false;
            b.clicked.connect (() => {
                if (parpadeando) return;
                parpadeando = true;
                var estilo = b.get_style_context ();
                estilo.add_class ("apagada");
                Timeout.add (80, () => {
                    estilo.remove_class ("apagada");
                    Timeout.add (80, () => { parpadeando = false; cerrar (); hacer (); return Source.REMOVE; });
                    return Source.REMOVE;
                });
            });
            caja.pack_start (b, false, false, 0);
            return b;
        }

        /* Un deslizador de 0 a 100 (el volumen, el brillo), con su ícono a la izquierda. */
        public Gtk.Scale deslizador (double valor, owned Accion? al_cambiar_sin_valor = null) {
            var s = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 0, 100, 1);
            s.draw_value = false;
            s.set_value (valor);
            s.margin_start = 10; s.margin_end = 10; s.margin_top = 4; s.margin_bottom = 6;
            caja.pack_start (s, false, false, 0);
            return s;
        }

        public void agregar (Gtk.Widget w) { caja.pack_start (w, false, false, 0); }
    }

    /* Un ícono pequeño dibujado con cairo para poner en una fila (las redes Wi-Fi, los dispositivos). */
    public class Dibujito : Gtk.DrawingArea {
        Dibujo dibujar;
        public Dibujito (int lado, owned Dibujo dibujar) {
            this.dibujar = (owned) dibujar;
            set_size_request (lado, lado);
            valign = Gtk.Align.CENTER;
        }
        public override bool draw (Cairo.Context c) {
            var color = get_style_context ().get_color (get_state_flags ());
            c.set_source_rgba (color.red, color.green, color.blue, color.alpha);
            dibujar (c, get_allocated_width (), get_allocated_height ());
            return false;
        }
    }
}
