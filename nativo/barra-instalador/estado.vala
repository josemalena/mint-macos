/*
 * La derecha de la barra de sapOS en Xfce (mac-barra-instalador --escritorio), con el diseño de Monterey (capturas de
 * mint-macos-referencias/monterey-20261026: 02-barra-menu-estado-reloj, 03-control-center, 04-notification-center).
 * De derecha a izquierda: la fecha y la hora, Control Center, Spotlyte, el usuario, Wi-Fi, Bluetooth, el sonido y la
 * batería (José, 12-11-2026). Los íconos van dibujados con cairo (ningún archivo de Apple) y del color del texto de la
 * barra. Cada uno abre su Desplegable (desplegable.vala); la hora abre el Notification Center y el de los dos
 * interruptores, el Control Center.
 */
namespace Barra {

    /* El modo oscuro de la barra: el tema Constanza-Oscuro (o cualquiera que pida el oscuro). */
    bool oscuro () {
        var s = Gtk.Settings.get_default ();
        string tema = Environment.get_variable ("GTK_THEME") ?? s.gtk_theme_name ?? "";
        return s.gtk_application_prefer_dark_theme || tema.down ().contains ("oscuro") || tema.down ().contains ("dark");
    }

    public delegate void Dibujo (Cairo.Context c, double ancho, double alto);

    /* Un ícono de la barra: el dibujo, el resaltado redondeado al pasar o con su menú abierto (el de Monterey: 4 px de
       radio, blanco al 20 % en oscuro y negro al 10 % en claro) y el clic. */
    public class Indicador : Gtk.EventBox {
        Dibujo dibujar;
        int ancho_dibujo;
        public bool abierto { get; set; default = false; }
        bool encima = false;
        public signal void clic ();

        public Indicador (int ancho_dibujo, owned Dibujo dibujar) {
            this.ancho_dibujo = ancho_dibujo;
            this.dibujar = (owned) dibujar;
            visible_window = false;
            above_child = true;
            set_size_request (ancho_dibujo + 16, ALTO);
            add_events (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.ENTER_NOTIFY_MASK | Gdk.EventMask.LEAVE_NOTIFY_MASK);
            enter_notify_event.connect (() => { encima = true; queue_draw (); return false; });
            leave_notify_event.connect (() => { encima = false; queue_draw (); return false; });
            button_press_event.connect ((e) => { if (e.button == 1) clic (); return true; });
            notify["abierto"].connect (() => queue_draw ());
        }

        public override bool draw (Cairo.Context c) {
            double w = get_allocated_width (), h = get_allocated_height ();
            if (abierto) {
                c.set_source_rgba (oscuro () ? 1 : 0, oscuro () ? 1 : 0, oscuro () ? 1 : 0, oscuro () ? 0.2 : 0.1);
                redondo (c, 2, 2, w - 4, h - 4, 4);
                c.fill ();
            }
            var t = oscuro () ? 1.0 : 0.0;
            c.set_source_rgba (t, t, t, 0.95);
            c.save ();
            c.translate ((w - ancho_dibujo) / 2.0, 0);
            dibujar (c, ancho_dibujo, h);
            c.restore ();
            return false;
        }

        public void redibujar () { queue_draw (); }
    }

    void redondo (Cairo.Context c, double x, double y, double w, double h, double r) {
        c.new_sub_path ();
        c.arc (x + w - r, y + r, r, -Math.PI / 2, 0);
        c.arc (x + w - r, y + h - r, r, 0, Math.PI / 2);
        c.arc (x + r, y + h - r, r, Math.PI / 2, Math.PI);
        c.arc (x + r, y + r, r, Math.PI, 3 * Math.PI / 2);
        c.close_path ();
    }

    /* ── Los dibujos (a 1x; la barra mide 22 px y los íconos ~16 px) ─────────────────────────────────────────────── */

    /* El abanico del Wi-Fi: tres bandas; las que no llegan, al 30 %. barras < 0: apagado (solo el contorno). */
    void dibujo_wifi (Cairo.Context c, double w, double h, int barras) {
        double cx = w / 2.0, cy = h / 2.0 + 6;
        double[] radios = { 0, 3.5, 7, 10.5 };
        double r0, g0, b0, a0;
        c.get_source ().get_rgba (out r0, out g0, out b0, out a0);
        for (var i = 0; i < 3; i++) {
            c.new_path ();
            c.arc (cx, cy, radios[i + 1], -Math.PI * 3 / 4, -Math.PI / 4);
            if (radios[i] > 0) c.arc_negative (cx, cy, radios[i] + 1.4, -Math.PI / 4, -Math.PI * 3 / 4);
            else c.line_to (cx, cy);
            c.close_path ();
            if (barras < 0) {
                c.set_source_rgba (r0, g0, b0, a0 * 0.35);
            } else {
                c.set_source_rgba (r0, g0, b0, i < barras ? a0 : a0 * 0.3);
            }
            c.fill ();
        }
        c.set_source_rgba (r0, g0, b0, a0);
    }

    /* La lupa de Spotlight. */
    void dibujo_lupa (Cairo.Context c, double w, double h) {
        c.set_line_width (1.6);
        c.arc (w / 2 - 1.5, h / 2 - 1.5, 5, 0, 2 * Math.PI);
        c.stroke ();
        c.set_line_cap (Cairo.LineCap.ROUND);
        c.set_line_width (2);
        c.move_to (w / 2 + 2.2, h / 2 + 2.2);
        c.line_to (w / 2 + 5.5, h / 2 + 5.5);
        c.stroke ();
    }

    /* Los dos interruptores de Control Center. */
    void dibujo_control (Cairo.Context c, double w, double h) {
        double x = w / 2 - 7.5, y = h / 2 - 7;
        c.set_line_width (1.3);
        redondo (c, x + 0.65, y + 0.65, 14, 6, 3); c.stroke ();
        c.arc (x + 3.9, y + 3.65, 2, 0, 2 * Math.PI); c.fill ();
        redondo (c, x + 0.65, y + 7.65, 14, 6, 3); c.fill ();
        double r, g, b, a;
        c.get_source ().get_rgba (out r, out g, out b, out a);
        c.save ();
        c.set_operator (Cairo.Operator.CLEAR);
        c.arc (x + 11.4, y + 10.65, 2, 0, 2 * Math.PI); c.fill ();
        c.restore ();
        c.set_source_rgba (r, g, b, a);
    }

    /* El parlante, con 0 a 3 ondas según el volumen; silenciado, sin ondas. */
    void dibujo_sonido (Cairo.Context c, double w, double h, int ondas) {
        double x = w / 2 - 8, y = h / 2;
        c.move_to (x, y - 2.5); c.line_to (x + 3, y - 2.5); c.line_to (x + 7, y - 6); c.line_to (x + 7, y + 6);
        c.line_to (x + 3, y + 2.5); c.line_to (x, y + 2.5); c.close_path (); c.fill ();
        c.set_line_width (1.4);
        c.set_line_cap (Cairo.LineCap.ROUND);
        for (var i = 0; i < ondas; i++) {
            c.arc (x + 7, y, 3.5 + i * 3, -Math.PI / 3.2, Math.PI / 3.2);
            c.stroke ();
        }
    }

    /* La runa de Bluetooth; apagado, al 40 %. */
    void dibujo_bluetooth (Cairo.Context c, double w, double h, bool prendido) {
        double r, g, b, a;
        c.get_source ().get_rgba (out r, out g, out b, out a);
        if (!prendido) c.set_source_rgba (r, g, b, a * 0.4);
        double x = w / 2, y = h / 2;
        c.set_line_width (1.5);
        c.set_line_join (Cairo.LineJoin.ROUND);
        c.set_line_cap (Cairo.LineCap.ROUND);
        c.move_to (x - 3.8, y - 3.3); c.line_to (x + 3.6, y + 3.4); c.line_to (x, y + 7); c.line_to (x, y - 7);
        c.line_to (x + 3.6, y - 3.4); c.line_to (x - 3.8, y + 3.3);
        c.stroke ();
        c.set_source_rgba (r, g, b, a);
    }

    /* La pila: el contorno, la carga y la punta; cargando, el rayo. */
    void dibujo_bateria (Cairo.Context c, double w, double h, double porcentaje, bool cargando) {
        double x = w / 2 - 12, y = h / 2 - 5.5;
        c.set_line_width (1);
        double r, g, b, a;
        c.get_source ().get_rgba (out r, out g, out b, out a);
        c.set_source_rgba (r, g, b, a * 0.45);
        redondo (c, x + 0.5, y + 0.5, 21, 10, 3); c.stroke ();
        c.rectangle (x + 22, y + 3.5, 1.6, 4); c.fill ();
        if (porcentaje <= 10 && !cargando) c.set_source_rgba (1, 0.23, 0.19, 1);   /* rojo de la Mac con poca carga */
        else c.set_source_rgba (r, g, b, a);
        redondo (c, x + 2, y + 2, double.max (1.5, 18 * porcentaje / 100.0), 7, 1.5); c.fill ();
        if (cargando) {
            c.set_source_rgba (r, g, b, a);
            c.move_to (x + 12, y - 1); c.line_to (x + 7.5, y + 6); c.line_to (x + 10.5, y + 6);
            c.line_to (x + 9.5, y + 12); c.line_to (x + 14.5, y + 4.5); c.line_to (x + 11.5, y + 4.5);
            c.close_path (); c.fill ();
        }
        c.set_source_rgba (r, g, b, a);
    }

    /* La pila sin batería (battery-missing de Monterey): el contorno y la punta, con una X adentro. */
    void dibujo_sin_bateria (Cairo.Context c, double w, double h) {
        double x = w / 2 - 12, y = h / 2 - 5.5;
        double r, g, b, a;
        c.get_source ().get_rgba (out r, out g, out b, out a);
        c.set_line_width (1);
        c.set_source_rgba (r, g, b, a * 0.6);
        redondo (c, x + 0.5, y + 0.5, 21, 10, 3); c.stroke ();
        c.rectangle (x + 22, y + 3.5, 1.6, 4); c.fill ();
        c.set_source_rgba (r, g, b, a);
        c.set_line_width (1.4);
        c.set_line_cap (Cairo.LineCap.ROUND);
        c.move_to (x + 8, y + 2.8); c.line_to (x + 14, y + 8.2);
        c.move_to (x + 14, y + 2.8); c.line_to (x + 8, y + 8.2);
        c.stroke ();
    }

    /* La silueta de la cuenta (cuando no hay foto). */
    void dibujo_persona (Cairo.Context c, double w, double h) {
        double x = w / 2, y = h / 2;
        c.set_line_width (1.3);
        c.arc (x, y, 7.3, 0, 2 * Math.PI); c.stroke ();
        c.arc (x, y - 2, 2.6, 0, 2 * Math.PI); c.fill ();
        c.save ();
        c.arc (x, y, 6.5, 0, 2 * Math.PI); c.clip ();
        c.new_path ();
        c.save (); c.translate (x, y + 6.2); c.scale (5, 3.6); c.arc (0, 0, 1, 0, 2 * Math.PI); c.restore ();
        c.fill ();
        c.restore ();
    }

    /* ── La derecha entera ──────────────────────────────────────────────────────────────────────────────────── */

    public class Derecha : Gtk.Box {
        Gtk.Window barra;
        Gtk.Label reloj;
        Indicador i_wifi;
        Indicador i_bluetooth;
        Indicador i_sonido;
        Indicador i_bateria;
        Indicador i_control;
        Gtk.EventBox caja_reloj;
        public Redes redes;
        public Bluetooth bt;
        public Sonido sonido;
        public Bateria bateria;
        Desplegable? abierto_ahora = null;
        Indicador? indicador_abierto = null;
        NotificationCenter? centro_notif = null;
        ControlCenter? centro_control = null;

        public Derecha (Gtk.Window barra) {
            Object (orientation: Gtk.Orientation.HORIZONTAL, spacing: 0);
            this.barra = barra;
            get_style_context ().add_class ("mac-derecha");

            redes = new Redes ();
            bt = new Bluetooth ();
            sonido = new Sonido ();
            bateria = new Bateria ();

            i_bateria = new Indicador (26, (c, w, h) => {
                if (bateria.falta) dibujo_sin_bateria (c, w, h); else dibujo_bateria (c, w, h, bateria.porcentaje, bateria.cargando);
            });
            i_bateria.clic.connect (() => abrir (i_bateria, menu_bateria ()));
            pack_start (i_bateria, false, false, 0);
            bateria.cambio.connect (() => { i_bateria.visible = bateria.hay || bateria.falta; i_bateria.redibujar (); });

            i_sonido = new Indicador (18, (c, w, h) => dibujo_sonido (c, w, h, sonido.mudo ? 0 : (sonido.volumen == 0 ? 0 : (sonido.volumen < 34 ? 1 : (sonido.volumen < 67 ? 2 : 3)))));
            i_sonido.clic.connect (() => abrir (i_sonido, new MenuSonido (sonido)));
            pack_start (i_sonido, false, false, 0);
            sonido.cambio.connect (() => i_sonido.redibujar ());

            i_bluetooth = new Indicador (12, (c, w, h) => dibujo_bluetooth (c, w, h, bt.prendido));
            i_bluetooth.clic.connect (() => abrir (i_bluetooth, new MenuBluetooth (bt)));
            pack_start (i_bluetooth, false, false, 0);
            bt.cambio.connect (() => { i_bluetooth.visible = bt.hay; i_bluetooth.redibujar (); });

            i_wifi = new Indicador (18, (c, w, h) => dibujo_wifi (c, w, h, redes.prendido ? redes.barras : -1));
            i_wifi.clic.connect (() => abrir (i_wifi, new MenuWifi (redes, barra)));
            pack_start (i_wifi, false, false, 0);
            redes.cambio.connect (() => { i_wifi.visible = redes.hay; i_wifi.redibujar (); });

            // Monterey: en la barra, la silueta genérica (el «Icon» de Fast User Switching); las fotos van en el menú.
            var i_usuario = new Indicador (18, (c, w, h) => dibujo_persona (c, w, h));
            i_usuario.clic.connect (() => abrir (i_usuario, new MenuUsuario ()));
            pack_start (i_usuario, false, false, 0);

            var i_lupa = new Indicador (16, (c, w, h) => dibujo_lupa (c, w, h));
            i_lupa.clic.connect (() => lanzar ({ "ulauncher-toggle" }));
            pack_start (i_lupa, false, false, 0);

            i_control = new Indicador (16, (c, w, h) => dibujo_control (c, w, h));
            i_control.clic.connect (() => {
                if (centro_control == null) centro_control = new ControlCenter (redes, bt, sonido);
                abrir (i_control, centro_control);
            });
            pack_start (i_control, false, false, 0);

            caja_reloj = new Gtk.EventBox ();
            caja_reloj.visible_window = false;
            reloj = new Gtk.Label ("");
            reloj.get_style_context ().add_class ("mac-reloj");
            caja_reloj.add (reloj);
            caja_reloj.margin_start = 4;
            caja_reloj.margin_end = 10;
            caja_reloj.add_events (Gdk.EventMask.BUTTON_PRESS_MASK);
            caja_reloj.button_press_event.connect ((e) => {
                if (e.button != 1) return true;
                if (centro_notif == null) centro_notif = new NotificationCenter ();
                centro_notif.alternar (barra);
                return true;
            });
            pack_start (caja_reloj, false, false, 0);
            poner_hora ();
            Timeout.add_seconds (1, () => { poner_hora (); return Source.CONTINUE; });

            show_all ();
            // Los que dependen del equipo (sin batería, sin Bluetooth, sin Wi-Fi no salen): no_show_all, para que el
            // show_all de la barra al entrar no los vuelva a mostrar.
            foreach (var i in new Indicador[] { i_bateria, i_bluetooth, i_wifi }) i.no_show_all = true;
            i_bateria.visible = bateria.hay || bateria.falta;
            i_bluetooth.visible = bt.hay;
            i_wifi.visible = redes.hay;
        }

        /* La hora como la de Monterey: «Mon 26 Oct  4:12 PM» (sin negrita), en el idioma de la cuenta. */
        void poner_hora () {
            var t = new DateTime.now_local ();
            var texto = t.format ("%a %-d %b  %-I:%M %p");
            if (reloj.label != texto) reloj.label = texto;
        }

        /* Abre el desplegable de un ícono (o lo cierra si ya estaba abierto), debajo de él y pegado a la barra. */
        void abrir (Indicador ind, Desplegable d) {
            if (abierto_ahora != null) {
                var era = abierto_ahora;
                abierto_ahora.cerrar ();
                if (era == d) return;
            }
            Gtk.Allocation a;
            ind.get_allocation (out a);
            int bx, by;
            barra.get_window ().get_origin (out bx, out by);
            ind.abierto = true;
            indicador_abierto = ind;
            abierto_ahora = d;
            d.cerrado.connect (() => {
                ind.abierto = false;
                if (abierto_ahora == d) abierto_ahora = null;
            });
            d.mostrar_en (bx + a.x, by + ALTO + 1, barra);
        }

        Desplegable menu_bateria () {
            var d = new Desplegable ();
            d.titulo ("Battery");
            if (bateria.falta) {
                d.texto ("No Batteries Available", true);   // el texto de la Mac sin batería (hipótesis: sin captura)
            } else {
                d.texto ("Power Source: " + (bateria.en_corriente ? "Power Adapter" : "Battery"), true);
                d.texto ("%.0f%%".printf (bateria.porcentaje), true);
            }
            d.separador ();
            d.fila ("Battery Preferences…", () => lanzar ({ "mac-settings", "power" }));
            return d;
        }
    }
}
