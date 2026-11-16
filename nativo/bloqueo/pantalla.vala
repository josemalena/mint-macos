// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * La pantalla de bloqueo de Monterey, medida en la iMac con Monterey 12.7.6 a 1x (16-11-2026, por VNC;
 * capturas-20261116/monterey-bloqueo-1x): el fondo de escritorio NÍTIDO con un velo negro de ~12 %, el avatar redondo de
 * 144 px sin borde con su borde de arriba 169 px sobre el centro, el nombre en negrita a 20 px, un campo de 160×28 con
 * «Enter Password» y abajo solo Cancel (sin Switch User: el cambio rápido de usuario no está). Las medidas son en px fijos,
 * como los puntos de la Mac (no se escalan con la pantalla), y son las mismas del greeter (slick-greeter-mac).
 * PROVISIONAL: las pistas de clave.
 *
 * Seguridad:
 *  - una ventana sin gestor (override-redirect) por monitor, tapando todo; el teclado y el ratón se agarran (grab) y se
 *    reintenta hasta lograrlo; si el grab se pierde se vuelve a tomar, y cada medio segundo la ventana se sube al frente
 *    (notificaciones, menús, el Dock);
 *  - nada pasa a la aplicación del frente: el grab es del teclado completo;
 *  - la clave se verifica con PAM (pam_ayuda.c) en un hilo y no se guarda; el campo y la copia se borran al terminar;
 *  - esta pantalla solo sale con código 0 si PAM dijo que sí; cualquier otra salida la relanza el supervisor.
 */
namespace Bloqueo {
    /** Las medidas de Monterey (arriba). escala queda en 1: px fijos, como los puntos de la Mac. */
    class Medidas {
        public static double escala = 1.0;
        public const int AVATAR = 144;
        public static int px (double pt) { return (int) Math.round (pt * escala); }
    }

    string css_para_escala () {
        return """
            window.bloqueo { background-color: #1e1f22; }
            .nombre-bloqueo { font-family: ".SF NS", sans-serif; font-weight: bold; font-size: %dpx; color: #ffffff; text-shadow: 0 1px 3px rgba(0, 0, 0, 0.45); }
            entry.clave-bloqueo { font-family: ".SF NS", sans-serif; font-size: %dpx; min-height: %dpx; padding: 0 %dpx 0 %dpx;
                border-radius: %dpx; border: none; box-shadow: none; outline: none; background-image: none;
                background-color: rgba(255, 255, 255, 0.42); color: #ffffff; caret-color: #ffffff; }
            entry.clave-bloqueo:focus { box-shadow: none; border: none; }
            entry.clave-bloqueo:disabled { color: rgba(255, 255, 255, 0.6); background-color: rgba(255, 255, 255, 0.28); }
            entry.clave-bloqueo selection { background-color: rgba(255, 255, 255, 0.5); color: #ffffff; }
            .guia-bloqueo { font-family: ".SF NS", sans-serif; font-size: %dpx; color: rgba(255, 255, 255, 0.62); }
            .reloj-bloqueo { font-family: ".SF NS", sans-serif; font-size: %dpx; color: #ffffff; text-shadow: 0 1px 2px rgba(0, 0, 0, 0.45); }
            button.flecha-bloqueo { min-width: %dpx; min-height: %dpx; padding: 0; border-radius: 50%%; border: none; box-shadow: none;
                background-image: none; background-color: rgba(255, 255, 255, 0.36); color: #ffffff; }
            button.circulo-bloqueo { min-width: %dpx; min-height: %dpx; padding: 0; border-radius: 50%%; border: none; box-shadow: none;
                background-image: none; background-color: rgba(255, 255, 255, 0.19); color: #ffffff; font-size: %dpx; }
            button.circulo-bloqueo:disabled { background-color: rgba(255, 255, 255, 0.12); color: rgba(255, 255, 255, 0.45); }
            .etiqueta-circulo { font-family: ".SF NS", sans-serif; font-weight: bold; font-size: %dpx; color: #ffffff; text-shadow: 0 1px 2px rgba(0, 0, 0, 0.45); }
        """.printf (Medidas.px (20), Medidas.px (13), Medidas.px (28), Medidas.px (6), Medidas.px (13), Medidas.px (14),
                    Medidas.px (13), Medidas.px (13), Medidas.px (22), Medidas.px (22), Medidas.px (35), Medidas.px (35), Medidas.px (18),
                    Medidas.px (12));
    }

    /** El nombre completo de la cuenta (el campo de nombre real) o, si no hay, el usuario. */
    string nombre_completo () {
        var real = Environment.get_real_name ();
        if (real == null || real == "" || real == "Unknown") {
            return Environment.get_user_name ();
        }
        return real;
    }

    /** La foto de la cuenta, la misma del login: la de AccountsService (la que se elige en Users & Groups y enseña el
     *  greeter). Sin ella, la silueta gris, como el greeter: ~/.face ya no, porque es el avatar que trae la distro (en la
     *  MacBook, el remolino rojo de Debian; José, 12-11 y 16-11-2026) y el greeter (otro usuario) no lo puede leer. */
    Gdk.Pixbuf? foto_de_la_cuenta () {
        string[] rutas = {
            "/var/lib/AccountsService/icons/%s".printf (Environment.get_user_name ())
        };
        foreach (var r in rutas) {
            if (FileUtils.test (r, FileTest.IS_REGULAR)) {
                try {
                    var p = new Gdk.Pixbuf.from_file (r);
                    // «cover» cuadrado al centro, como el greeter
                    var lado = int.min (p.width, p.height);
                    return new Gdk.Pixbuf.subpixbuf (p, (p.width - lado) / 2, (p.height - lado) / 2, lado, lado)
                        .scale_simple (Medidas.px (Medidas.AVATAR) * 2, Medidas.px (Medidas.AVATAR) * 2, Gdk.InterpType.HYPER);
                } catch (Error e) {
                }
            }
        }
        return null;
    }

    /** El fondo de escritorio de la cuenta (dconf), nítido y «cover», como en Monterey. */
    Gdk.Pixbuf? fondo_de_escritorio (int ancho, int alto) {
        string? uri = null;
        try {
            var cfg = new Settings ("org.cinnamon.desktop.background");
            uri = cfg.get_string ("picture-uri");
        } catch (Error e) {
        }
        if (uri == null || uri == "") {
            return null;
        }
        try {
            var archivo = File.new_for_uri (uri);
            var ruta = archivo.get_path ();
            if (ruta == null) {
                return null;
            }
            var original = new Gdk.Pixbuf.from_file (ruta);
            // «cover»: llena la pantalla recortando lo que sobre
            double k = double.max ((double) ancho / original.width, (double) alto / original.height);
            int w = (int) Math.ceil (original.width * k), h = (int) Math.ceil (original.height * k);
            var cubierto = original.scale_simple (w, h, Gdk.InterpType.HYPER);
            return new Gdk.Pixbuf.subpixbuf (cubierto, (w - ancho) / 2, (h - alto) / 2, ancho, alto).copy ();
        } catch (Error e) {
            return null;
        }
    }

    class Avatar : Gtk.DrawingArea {
        Gdk.Pixbuf? foto;
        public Avatar () {
            foto = foto_de_la_cuenta ();
            set_size_request (Medidas.px (Medidas.AVATAR), Medidas.px (Medidas.AVATAR));
        }
        public override bool draw (Cairo.Context c) {
            double tam = Medidas.px (Medidas.AVATAR), r = tam / 2.0;
            c.arc (r, r, r, 0, 2 * Math.PI);
            c.clip ();
            if (foto != null) {
                double k = tam / foto.width;
                c.scale (k, k);
                Gdk.cairo_set_source_pixbuf (c, foto, 0, 0);
                c.paint ();
            } else {
                // La silueta gris del greeter (y de la Mac sin foto)
                c.set_source_rgb (0.62, 0.63, 0.66);
                c.paint ();
                c.set_source_rgb (0.89, 0.89, 0.90);
                c.arc (r, tam * 0.38, tam * 0.19, 0, 2 * Math.PI);
                c.fill ();
                c.arc (r, tam * 1.02, tam * 0.40, 0, 2 * Math.PI);
                c.fill ();
            }
            return true;
        }
    }

    class Cubierta : Gtk.Window {
        Gdk.Pixbuf? fondo;
        public Cubierta (Gdk.Rectangle g) {
            Object (type: Gtk.WindowType.POPUP);
            get_style_context ().add_class ("bloqueo");
            decorated = false;
            app_paintable = true;
            skip_taskbar_hint = true;
            set_default_size (g.width, g.height);
            move (g.x, g.y);
            fondo = fondo_de_escritorio (g.width, g.height);
        }
        public override bool draw (Cairo.Context c) {
            if (fondo != null) {
                Gdk.cairo_set_source_pixbuf (c, fondo, 0, 0);
                c.paint ();
                // Monterey oscurece el fondo ~12 % (escritorio contra bloqueo, en la misma Mac)
                c.set_source_rgba (0, 0, 0, 0.12);
                c.paint ();
            } else {
                c.set_source_rgb (0.12, 0.12, 0.14);
                c.paint ();
            }
            return base.draw (c);
        }
    }

    class Principal : Object {
        Cubierta[] cubiertas = {};
        Cubierta? primera = null;
        Gtk.Entry clave;
        Gtk.Label guia;
        Gtk.Widget campo_caja;      // el campo con su guía (lo que se atenúa y entra con fundido)
        Gtk.Widget centro_w;        // el bloque entero que se sacude: avatar, nombre y campo
        Gtk.Button flecha;
        Gtk.Label reloj;
        bool verificando = false;
        string servicio_pam;
        MainLoop lazo = new MainLoop ();
        int codigo = 1;

        public Principal () {
            servicio_pam = FileUtils.test ("/etc/pam.d/cinnamon-screensaver", FileTest.EXISTS) ? "cinnamon-screensaver" : "login";
            var pantalla0 = Gdk.Display.get_default ();
            var mon0 = pantalla0.get_primary_monitor () ?? pantalla0.get_monitor (0);
            Medidas.escala = 1.0;     // px fijos, como los puntos de la Mac (antes se escalaba a 800 de alto)
            var css = new Gtk.CssProvider ();
            try {
                css.load_from_data (css_para_escala (), -1);
                Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
            } catch (Error e) {
                warning ("CSS: %s", e.message);
            }
            var pantalla = Gdk.Display.get_default ();
            int n = pantalla.get_n_monitors ();
            var principal = pantalla.get_primary_monitor () ?? pantalla.get_monitor (0);
            for (int i = 0; i < n; i++) {
                var m = pantalla.get_monitor (i);
                Gdk.Rectangle g = m.get_geometry ();
                var c = new Cubierta (g);
                if (m == principal) {
                    armar_centro (c, g);
                    primera = c;
                }
                cubiertas += c;
            }
            foreach (var c in cubiertas) {
                c.show_all ();
            }
            // El puntero se ve (como en la Mac)
            var cursor = new Gdk.Cursor.from_name (Gdk.Display.get_default (), "default");
            foreach (var c in cubiertas) {
                if (c.get_window () != null) {
                    c.get_window ().set_cursor (cursor);
                }
            }
            Timeout.add (100, reintentar_grab);
            Timeout.add (500, subir);
            clave.grab_focus ();
            // El campo entra con un fundido de ~120 ms
            campo_caja.opacity = 0;
            animar_opacidad (campo_caja, 0, 1, 120, null);
        }

        void armar_centro (Cubierta c, Gdk.Rectangle g) {
            var capa = new Gtk.Overlay ();
            capa.add (new Gtk.EventBox ());
            c.add (capa);

            // El bloque del centro: avatar (su borde de arriba 169 px sobre el centro de la pantalla), nombre y campo de clave
            var centro = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            centro.halign = Gtk.Align.CENTER;
            centro.valign = Gtk.Align.START;
            centro.margin_top = g.height / 2 - Medidas.px (169);
            var avatar = new Avatar ();
            avatar.halign = Gtk.Align.CENTER;
            centro.pack_start (avatar, false, false, 0);
            var nombre = new Gtk.Label (nombre_completo ());
            nombre.get_style_context ().add_class ("nombre-bloqueo");
            nombre.justify = Gtk.Justification.CENTER;
            nombre.wrap = true;
            nombre.wrap_mode = Pango.WrapMode.WORD;
            nombre.max_width_chars = 15;
            nombre.margin_top = Medidas.px (31);
            centro.pack_start (nombre, false, false, 0);

            clave = new Gtk.Entry ();
            clave.get_style_context ().add_class ("clave-bloqueo");
            clave.visibility = false;
            clave.invisible_char = '●';
            clave.width_chars = 1;
            clave.set_size_request (Medidas.px (160), Medidas.px (28));
            clave.halign = Gtk.Align.CENTER;
            clave.max_length = 1024;
            guia = new Gtk.Label ("Enter Password");
            guia.get_style_context ().add_class ("guia-bloqueo");
            guia.halign = Gtk.Align.START;
            guia.valign = Gtk.Align.CENTER;
            guia.margin_start = Medidas.px (14);
            var con_guia = new Gtk.Overlay ();
            con_guia.add (clave);
            con_guia.add_overlay (guia);
            con_guia.set_overlay_pass_through (guia, true);
            // El círculo con la flecha → a la derecha del campo, que aparece al escribir; a la izquierda un hueco igual para que el campo siga centrado
            flecha = new Gtk.Button.with_label ("→");
            flecha.get_style_context ().add_class ("flecha-bloqueo");
            flecha.relief = Gtk.ReliefStyle.NONE;
            flecha.can_focus = false;
            flecha.valign = Gtk.Align.CENTER;
            flecha.opacity = 0;
            flecha.margin_start = Medidas.px (8);
            flecha.clicked.connect (enviar);
            var hueco = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            hueco.set_size_request (Medidas.px (22) + Medidas.px (8), 1);
            var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            fila.halign = Gtk.Align.CENTER;
            fila.margin_top = Medidas.px (18);
            fila.pack_start (hueco, false, false, 0);
            fila.pack_start (con_guia, false, false, 0);
            fila.pack_start (flecha, false, false, 0);
            campo_caja = con_guia;
            centro.pack_start (fila, false, false, 0);
            clave.changed.connect (() => {
                bool hay = clave.get_text_length () > 0;
                guia.visible = !hay;
                flecha.opacity = hay ? 1 : 0;
            });
            clave.activate.connect (enviar);
            centro_w = centro;
            capa.add_overlay (centro);

            // Abajo solo Cancel, como en Monterey sin cambio rápido de usuario: el círculo de 35 px centrado 97 px sobre el borde
            // y la etiqueta 28 px bajo su centro (los mismos botones que el greeter).
            var abajo = new Gtk.Box (Gtk.Orientation.VERTICAL, Medidas.px (7));
            abajo.halign = Gtk.Align.CENTER;
            abajo.valign = Gtk.Align.START;
            abajo.margin_top = g.height - Medidas.px (97) - Medidas.px (35) / 2;
            var cancel = new Gtk.Button ();
            cancel.get_style_context ().add_class ("circulo-bloqueo");
            cancel.relief = Gtk.ReliefStyle.NONE;
            cancel.can_focus = false;
            cancel.halign = Gtk.Align.CENTER;
            var dibujo = new Gtk.DrawingArea ();
            dibujo.set_size_request (Medidas.px (35), Medidas.px (35));
            dibujo.draw.connect ((cr) => {
                double rr = Medidas.px (35) / 2.0;
                cr.set_source_rgba (1, 1, 1, 0.78);
                cr.set_line_width (1.5);
                cr.set_line_cap (Cairo.LineCap.ROUND);
                cr.arc (rr, rr, 10.5, 0, 2 * Math.PI);
                cr.stroke ();
                cr.move_to (rr - 3.5, rr - 3.5); cr.line_to (rr + 3.5, rr + 3.5);
                cr.move_to (rr + 3.5, rr - 3.5); cr.line_to (rr - 3.5, rr + 3.5);
                cr.stroke ();
                return false;
            });
            cancel.add (dibujo);
            cancel.clicked.connect (() => { clave.text = ""; clave.grab_focus (); });
            abajo.pack_start (cancel, false, false, 0);
            var etiqueta = new Gtk.Label ("Cancel");
            etiqueta.get_style_context ().add_class ("etiqueta-circulo");
            abajo.pack_start (etiqueta, false, false, 0);
            capa.add_overlay (abajo);

            // Arriba a la derecha, como Monterey (monterey-bloqueo-1x): «U.S. ⌨  [Wi-Fi]  Mon 16 Nov  10:44 AM». La
            // distribución con su nombre de macOS (el mismo que el greeter), el teclado de contorno, el Wi-Fi si hay tarjeta y
            // la fecha y hora como la barra.
            var arriba = new Gtk.Box (Gtk.Orientation.HORIZONTAL, Medidas.px (8));
            arriba.halign = Gtk.Align.END;
            arriba.valign = Gtk.Align.START;
            arriba.margin_end = Medidas.px (14);
            arriba.margin_top = Medidas.px (4);
            var distribucion = new Gtk.Label (nombre_distribucion ());
            distribucion.get_style_context ().add_class ("reloj-bloqueo");
            arriba.pack_start (distribucion, false, false, 0);
            var teclado = new Gtk.DrawingArea ();
            teclado.set_size_request (20, 14);
            teclado.valign = Gtk.Align.CENTER;
            teclado.draw.connect (dibujar_teclado);
            arriba.pack_start (teclado, false, false, 0);
            int barras = barras_wifi ();
            if (barras >= 0) {
                var wifi = new Gtk.DrawingArea ();
                wifi.set_size_request (18, 14);
                wifi.valign = Gtk.Align.CENTER;
                wifi.draw.connect ((cr) => dibujar_wifi (wifi, cr, barras));
                arriba.pack_start (wifi, false, false, 0);
            }
            reloj = new Gtk.Label ("");
            reloj.get_style_context ().add_class ("reloj-bloqueo");
            arriba.pack_start (reloj, false, false, 0);
            capa.add_overlay (arriba);
            poner_hora ();
            Timeout.add_seconds (5, () => { poner_hora (); return Source.CONTINUE; });
        }

        /** La distribución de XKB de la sesión con el nombre que le da macOS (InfoPlist.strings de AppleKeyboardLayouts):
         *  us → U.S., latam → Latin American, es → Spanish; las demás, en mayúsculas. */
        string nombre_distribucion () {
            string salida = "";
            try {
                Process.spawn_command_line_sync ("setxkbmap -query", out salida, null, null);
            } catch (Error e) {
            }
            string distribucion = "", variante = "";
            foreach (var l in salida.split ("\n")) {
                if (l.has_prefix ("layout:")) distribucion = l.substring (7).strip ().split (",")[0];
                if (l.has_prefix ("variant:")) variante = l.substring (8).strip ().split (",")[0];
            }
            switch (distribucion) {
            case "us": return variante == "intl" ? "U.S. International - PC" : "U.S.";
            case "latam": return "Latin American";
            case "es": return "Spanish";
            case "": return "";
            default: return distribucion.up ();
            }
        }

        bool dibujar_teclado (Gtk.Widget w, Cairo.Context c) {
            double x = 1.5, y = 1.5, an = 17, al = 11, r = 2;
            c.new_path ();
            c.arc (x + an - r, y + r, r, -Math.PI / 2, 0);
            c.arc (x + an - r, y + al - r, r, 0, Math.PI / 2);
            c.arc (x + r, y + al - r, r, Math.PI / 2, Math.PI);
            c.arc (x + r, y + r, r, Math.PI, 3 * Math.PI / 2);
            c.close_path ();
            c.set_source_rgba (1, 1, 1, 0.95);
            c.set_line_width (1.2);
            c.stroke ();
            for (var i = 0; i < 6; i++) c.rectangle (x + 2.5 + i * 2.2, y + 3, 1.2, 1.2);
            c.rectangle (x + 4.5, y + 7, 8, 1.2);
            c.fill ();
            return true;
        }

        /** Las barras del Wi-Fi por NetworkManager (como el greeter): -1 sin tarjeta Wi-Fi, 0 sin conexión, 1–3 la señal. */
        int barras_wifi () {
            bool hay = false;
            int fuerza = -1;
            try {
                var bus = Bus.get_sync (BusType.SYSTEM);
                var r = bus.call_sync ("org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
                                       "org.freedesktop.NetworkManager", "GetDevices", null, new VariantType ("(ao)"),
                                       DBusCallFlags.NONE, 500);
                var it = r.get_child_value (0).iterator ();
                Variant? d;
                while ((d = it.next_value ()) != null) {
                    var ruta = d.get_string ();
                    var tipo = propiedad (bus, ruta, "org.freedesktop.NetworkManager.Device", "DeviceType");
                    if (tipo == null || tipo.get_uint32 () != 2) continue;
                    hay = true;
                    var ap = propiedad (bus, ruta, "org.freedesktop.NetworkManager.Device.Wireless", "ActiveAccessPoint");
                    if (ap == null || ap.get_string () == "/") continue;
                    var f = propiedad (bus, ap.get_string (), "org.freedesktop.NetworkManager.AccessPoint", "Strength");
                    if (f != null) fuerza = int.max (fuerza, f.get_byte ());
                }
            } catch (Error e) {
            }
            if (!hay) return -1;
            return fuerza < 0 ? 0 : (fuerza > 66 ? 3 : (fuerza > 33 ? 2 : 1));
        }

        Variant? propiedad (DBusConnection bus, string ruta, string interfaz, string nombre) {
            try {
                var r = bus.call_sync ("org.freedesktop.NetworkManager", ruta, "org.freedesktop.DBus.Properties", "Get",
                                       new Variant ("(ss)", interfaz, nombre), new VariantType ("(v)"), DBusCallFlags.NONE, 500);
                return r.get_child_value (0).get_variant ();
            } catch (Error e) {
                return null;
            }
        }

        /** El abanico del Wi-Fi del greeter: tres bandas; las que no llegan, en blanco al 30 %. */
        bool dibujar_wifi (Gtk.Widget w, Cairo.Context c, int barras) {
            double cx = w.get_allocated_width () / 2.0, cy = w.get_allocated_height () - 1.0;
            double[] radios = { 0, 4.5, 8.5, 12.5 };
            for (var i = 0; i < 3; i++) {
                c.new_path ();
                c.arc (cx, cy, radios[i + 1], -Math.PI * 3 / 4, -Math.PI / 4);
                if (radios[i] > 0) c.arc_negative (cx, cy, radios[i] + 1.5, -Math.PI / 4, -Math.PI * 3 / 4);
                else c.line_to (cx, cy);
                c.close_path ();
                c.set_source_rgba (1, 1, 1, i < barras ? 1.0 : 0.3);
                c.fill ();
            }
            return true;
        }

        void poner_hora () {
            reloj.label = new DateTime.now_local ().format ("%a %-d %b  %-I:%M %p");
        }

        /** Un fundido de opacidad (de, a) en `ms` milisegundos. */
        void animar_opacidad (Gtk.Widget w, double de, double a, int ms, owned VoidFunc? al_terminar) {
            int64 inicio = get_monotonic_time ();
            Timeout.add (16, () => {
                double t = (get_monotonic_time () - inicio) / 1000.0 / ms;
                if (t >= 1) {
                    w.opacity = a;
                    if (al_terminar != null) al_terminar ();
                    return false;
                }
                w.opacity = de + (a - de) * t;
                return true;
            });
        }

        /** El teclado y el ratón son de esta pantalla. Mientras no se logre el grab se reintenta, y si se pierde, se retoma. */
        int grabs_fallidos = 0;
        int64 fallando_desde = 0;      // desde cuándo falla el grab sin parar (0 = no está fallando)
        bool recurso_usado = false;    // ya se pidió dm-tool lock en esta racha de fallos

        /**
         * Último recurso (fail-closed de verdad): si en ~2 s no se logra el grab, por cualquier motivo (Cinnamon sin Eval o colgado, otro
         * programa con el grab), el bloqueo no se queda «medio puesto»: se pide el del greeter de LightDM (dm-tool lock), que no depende de
         * nada de esta sesión. Se anota en el log de la sesión.
         */
        void ultimo_recurso () {
            recurso_usado = true;
            var dm_tool = Environment.find_program_in_path ("dm-tool");
            anotar ("el grab lleva más de 2 s sin lograrse: último recurso, dm-tool lock (%s)".printf (dm_tool ?? "no está dm-tool"));
            if (dm_tool == null) {
                return;
            }
            try {
                new Subprocess (SubprocessFlags.STDOUT_SILENCE | SubprocessFlags.STDERR_SILENCE, dm_tool, "lock");
            } catch (Error e) {
                anotar ("no pude lanzar dm-tool lock: %s".printf (e.message));
            }
        }

        void anotar (string linea) {
            warning ("%s", linea);
            try {
                var carpeta = Path.build_filename (Environment.get_user_state_dir (), "mint-macos");
                DirUtils.create_with_parents (carpeta, 0700);
                var f = FileStream.open (Path.build_filename (carpeta, "bloqueo.log"), "a");
                if (f != null) {
                    f.printf ("%s %s\n", new DateTime.now_local ().format ("%Y-%m-%d %H:%M:%S"), linea);
                }
            } catch (Error e) {
            }
        }

        bool reintentar_grab () {
            if (primera == null) {
                return Source.CONTINUE;
            }
            var ventana = primera.get_window ();
            if (ventana == null) {
                return Source.CONTINUE;
            }
            var seat = Gdk.Display.get_default ().get_default_seat ();
            // GDK da el grab otra vez sin problema si ya es nuestro; si otro lo tiene, se queda en reintento
            var r = seat.grab (ventana, Gdk.SeatCapabilities.ALL, true, null, null, null);
            if (r != Gdk.GrabStatus.SUCCESS) {
                warning ("grab: %s (se reintenta)", r.to_string ());
                grabs_fallidos++;
                // Quien tiene el grab es casi siempre Cinnamon: mientras hay un menú abierto Muffin agarra el teclado y el ratón
                // (begin_modal). Se le pide que suelte los modales (popModal de cada uno) y el siguiente intento ya lo logra.
                // Solo si el grab falló: sin él no hay nada que soltar.
                if (r == Gdk.GrabStatus.ALREADY_GRABBED && grabs_fallidos >= 3 && grabs_fallidos <= 30 && grabs_fallidos % 3 == 0) {
                    pedir_a_cinnamon_que_suelte ();
                }
                if (fallando_desde == 0) {
                    fallando_desde = get_monotonic_time ();
                }
                if (!recurso_usado && get_monotonic_time () - fallando_desde > 2000000) {
                    ultimo_recurso ();
                }
            } else {
                grabs_fallidos = 0;
                fallando_desde = 0;
                recurso_usado = false;
                if (!clave.has_focus) {
                    clave.grab_focus ();
                }
            }
            return Source.CONTINUE;
        }

        void pedir_a_cinnamon_que_suelte () {
            const string JS = "(function(){ let m = imports.ui.main; while (m.modalActorFocusStack.length > 0) " +
                "m.popModal(m.modalActorFocusStack[m.modalActorFocusStack.length - 1].actor); })()";
            try {
                var bus = Bus.get_sync (BusType.SESSION);
                bus.call.begin ("org.Cinnamon", "/org/Cinnamon", "org.Cinnamon", "Eval", new Variant ("(s)", JS),
                                null, DBusCallFlags.NO_AUTO_START, 2000, null, (o, res) => {
                    try { bus.call.end (res); } catch (Error e) { warning ("Cinnamon no soltó el grab: %s", e.message); }
                });
            } catch (Error e) {
                warning ("sin bus de sesión para pedirle a Cinnamon que suelte el grab: %s", e.message);
            }
        }

        bool subir () {
            // Su sesión se cerró: sale sin desbloquear (código 3) y el supervisor, que ve lo mismo, termina.
            if (Estado.sesion_terminada ()) {
                codigo = 3;
                lazo.quit ();
                return Source.REMOVE;
            }
            foreach (var c in cubiertas) {
                var w = c.get_window ();
                if (w != null) {
                    w.raise ();
                }
            }
            return Source.CONTINUE;
        }

        void enviar () {
            if (verificando || clave.get_text_length () == 0) {
                return;
            }
            verificando = true;
            clave.sensitive = false;
            flecha.sensitive = false;
            // El campo se atenúa en ~200 ms mientras se comprueba (High Sierra)
            animar_opacidad (campo_caja, 1, 0.6, 200, null);
            // Copia de la clave solo para PAM (el buffer de GTK no se puede borrar a mano): se borra al terminar
            unowned string texto = clave.get_text ();
            size_t largo = texto.length;
            var copia = new uint8[largo + 1];
            Memory.copy (copia, texto, largo);
            string usuario = Environment.get_user_name ();
            string servicio = servicio_pam;
            new Thread<int> ("pam", () => {
                int r = PamAyuda.autenticar (servicio, usuario, copia, largo);
                Memory.set (copia, 0, copia.length);
                Idle.add (() => { terminado (r); return false; });
                return r;
            });
        }

        void terminado (int resultado) {
            verificando = false;
            if (resultado == 0) {
                clave.text = "";
                codigo = 0;
                lazo.quit ();
                return;
            }
            // Clave mala: sacudida del bloque entero, el campo recupera su tono en ~170 ms y la clave queda SELECCIONADA para escribir encima
            clave.sensitive = true;
            flecha.sensitive = true;
            animar_opacidad (campo_caja, 0.6, 1, 170, null);
            clave.grab_focus ();
            clave.select_region (0, -1);
            sacudir ();
        }

        // La sacudida medida (QuickTime a 60 cuadros): 400 ms, horizontal, del bloque entero; empieza a la izquierda, ~3 vaivenes con amplitudes
        // 14, 14, 8 y 6 pt. (t en ms desde el principio, dx en pt)
        const int[] SACUDIDA_T = { 0, 17, 33, 50, 67, 83, 100, 117, 133, 150, 167, 183, 200, 217, 250, 267, 283, 317, 333, 350, 383, 400 };
        const int[] SACUDIDA_DX = { 0, -14, -13, -5, 6, 13, 12, 4, -6, -14, -13, -6, 3, 8, 3, -3, -8, -4, 2, 6, 3, 0 };

        void sacudir () {
            int64 inicio = get_monotonic_time ();
            Timeout.add (16, () => {
                double ms = (get_monotonic_time () - inicio) / 1000.0;
                double dx = 0;
                if (ms < 400) {
                    for (int i = 1; i < SACUDIDA_T.length; i++) {
                        if (ms <= SACUDIDA_T[i]) {
                            double f = (ms - SACUDIDA_T[i - 1]) / (SACUDIDA_T[i] - SACUDIDA_T[i - 1]);
                            dx = SACUDIDA_DX[i - 1] + (SACUDIDA_DX[i] - SACUDIDA_DX[i - 1]) * f;
                            break;
                        }
                    }
                }
                int px = (int) Math.round (dx * Medidas.escala);
                // El bloque está centrado: un margen a un lado de 2·dx lo corre dx
                centro_w.margin_start = px > 0 ? 2 * px : 0;
                centro_w.margin_end = px < 0 ? -2 * px : 0;
                if (ms >= 400) {
                    centro_w.margin_start = 0;
                    centro_w.margin_end = 0;
                    return false;
                }
                return true;
            });
        }

        public int correr () {
            lazo.run ();
            var seat = Gdk.Display.get_default ().get_default_seat ();
            seat.ungrab ();
            return codigo;
        }
    }

    public int pantalla (string[] args) {
        unowned string[] a = args;
        Gtk.init (ref a);
        var p = new Principal ();
        return p.correr ();
    }
}
