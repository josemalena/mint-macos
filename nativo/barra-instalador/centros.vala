/*
 * Control Center y Notification Center de Monterey (capturas 03-control-center y 04-notification-center de
 * monterey-20261026).
 *
 * Control Center: la tarjeta de Wi-Fi y Bluetooth (círculo azul si está prendido, el nombre de la red o «Off»), Focus
 * (No molestar de xfce4-notifyd), Screen Mirroring (Displays), Display (el brillo, si la pantalla deja escribirlo sin
 * ser root) y Sound (el volumen), y lo que está sonando (MPRIS: el título y ▶︎ ⏭) si hay un reproductor.
 *
 * Notification Center: se abre con un clic en la hora. Las notificaciones de hoy (el registro de xfce4-notifyd,
 * ~/.cache/xfce4/notifyd/log.sqlite, leído en solo lectura con python3) y el widget del calendario (el día y la fecha).
 */
namespace Barra {

    /* Una tarjeta redondeada de Control Center. */
    Gtk.Box tarjeta (Gtk.Orientation o = Gtk.Orientation.VERTICAL, int espacio = 6) {
        var b = new Gtk.Box (o, espacio);
        b.get_style_context ().add_class ("mac-tarjeta");
        return b;
    }

    /* Un botón redondo (el círculo de Wi-Fi, Bluetooth, Focus) con su dibujo, azul si está prendido. */
    Gtk.Button boton_redondo (bool prendido, owned Dibujo dibujo) {
        var b = new Gtk.Button ();
        b.get_style_context ().add_class ("mac-redondo");
        if (prendido) b.get_style_context ().add_class ("prendido");
        b.relief = Gtk.ReliefStyle.NONE;
        b.add (new Dibujito (26, (owned) dibujo));
        b.valign = Gtk.Align.CENTER;
        return b;
    }

    Gtk.Box fila_cc (Gtk.Button boton, string titulo, string subtitulo) {
        var h = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        h.pack_start (boton, false, false, 0);
        var v = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        v.valign = Gtk.Align.CENTER;
        var t = new Gtk.Label (titulo); t.xalign = 0; t.get_style_context ().add_class ("mac-titulo");
        var s = new Gtk.Label (subtitulo); s.xalign = 0; s.get_style_context ().add_class ("mac-gris");
        v.pack_start (t, false, false, 0);
        v.pack_start (s, false, false, 0);
        h.pack_start (v, true, true, 0);
        return h;
    }

    /* El brillo de la pantalla: por /sys/class/backlight si se deja escribir, o por el ayudante de xfce4-power-manager
       (pkexec xfpm-power-backlight-helper; su polkit, org.xfce.power.backlight-helper, deja a la sesión activa sin clave).
       En la MacBook5,1 es nv_backlight, que solo escribe root. */
    const string AYUDANTE_BRILLO = "/usr/sbin/xfpm-power-backlight-helper";

    string? backlight () {
        try {
            var d = Dir.open ("/sys/class/backlight");
            string? n;
            while ((n = d.read_name ()) != null) {
                var b = Path.build_filename ("/sys/class/backlight", n, "brightness");
                if (FileUtils.test (b, FileTest.EXISTS)) return Path.build_filename ("/sys/class/backlight", n);
            }
        } catch (FileError e) {}
        return null;
    }

    bool brillo_disponible (string luz) {
        return true;   // se escribe directo, por logind (SetBrightness) o por el ayudante de xfpm
    }

    /* Primero logind: SetBrightness deja a la sesión activa cambiar el brillo sin clave ni regla de udev (lo que usa
       GNOME; Arranque, 15-11). Con pkexec el deslizador de Control Center no hacía nada en prueba-b (José, 15-11). */
    void poner_brillo (string luz, int valor) {
        if (Posix.access (luz + "/brightness", Posix.W_OK) == 0) {
            try { FileUtils.set_contents (luz + "/brightness", "%d".printf (valor)); } catch (FileError e) {}
            return;
        }
        try {
            var bus = Bus.get_sync (BusType.SYSTEM);
            bus.call.begin ("org.freedesktop.login1", "/org/freedesktop/login1/session/auto", "org.freedesktop.login1.Session",
                            "SetBrightness", new Variant ("(ssu)", "backlight", Path.get_basename (luz), (uint) valor), null,
                            DBusCallFlags.NONE, 2000, null, (o, r) => {
                try { bus.call.end (r); } catch (Error e) {
                    warning ("SetBrightness: %s; con pkexec", e.message);
                    lanzar ({ "pkexec", AYUDANTE_BRILLO, "--set-brightness", "%d".printf (valor) });
                }
            });
        } catch (Error e) {
            lanzar ({ "pkexec", AYUDANTE_BRILLO, "--set-brightness", "%d".printf (valor) });
        }
    }

    int leer_entero (string ruta) {
        string t;
        try { FileUtils.get_contents (ruta, out t); return int.parse (t.strip ()); } catch (FileError e) { return 0; }
    }

    /* MPRIS: el primer reproductor que haya en el bus de la sesión. */
    string? reproductor () {
        try {
            var bus = Bus.get_sync (BusType.SESSION);
            var r = bus.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames", null,
                                   new VariantType ("(as)"), DBusCallFlags.NONE, 1000);
            foreach (var n in r.get_child_value (0).get_strv ()) if (n.has_prefix ("org.mpris.MediaPlayer2.")) return n;
        } catch (Error e) {}
        return null;
    }

    void mpris (string servicio, string metodo) {
        try {
            Bus.get_sync (BusType.SESSION).call.begin (servicio, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", metodo,
                                                      null, null, DBusCallFlags.NONE, 2000, null);
        } catch (Error e) {}
    }

    string mpris_titulo (string servicio) {
        try {
            var r = Bus.get_sync (BusType.SESSION).call_sync (servicio, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Get",
                    new Variant ("(ss)", "org.mpris.MediaPlayer2.Player", "Metadata"), new VariantType ("(v)"), DBusCallFlags.NONE, 1000);
            var md = r.get_child_value (0).get_variant ();
            var t = md.lookup_value ("xesam:title", VariantType.STRING);
            if (t != null && t.get_string () != "") return t.get_string ();
        } catch (Error e) {}
        return servicio.substring ("org.mpris.MediaPlayer2.".length);
    }

    bool no_molestar () {
        var s = correr ({ "xfconf-query", "-c", "xfce4-notifyd", "-p", "/do-not-disturb" });
        return s != null && s.strip () == "true";
    }

    public class ControlCenter : Desplegable {
        Redes redes; Bluetooth bt; Sonido sonido;

        public ControlCenter (Redes redes, Bluetooth bt, Sonido sonido) {
            base (300);
            this.redes = redes; this.bt = bt; this.sonido = sonido;
            caja.spacing = 8;
            caja.margin = 10;
        }

        public override void antes_de_mostrar () {
            limpiar ();
            redes.leer (); bt.leer (); sonido.leer ();

            var arriba = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            arriba.homogeneous = true;
            var izq = tarjeta (Gtk.Orientation.VERTICAL, 10);
            string red = redes.actual != null ? texto_bytes (redes.actual) : (redes.prendido ? "Not Connected" : "Off");
            var bw = boton_redondo (redes.prendido, (c, w, h) => { c.save (); c.translate (w / 2 - 9, h / 2 - 12); dibujo_wifi (c, 18, 22, redes.barras > 0 ? redes.barras : 3); c.restore (); });
            bw.clicked.connect (() => { redes.prender (!redes.prendido); antes_de_mostrar (); caja.show_all (); });
            izq.pack_start (fila_cc (bw, "Wi-Fi", red), false, false, 0);
            if (bt.hay) {
                var bb = boton_redondo (bt.prendido, (c, w, h) => dibujo_bluetooth (c, w, h, true));
                bb.clicked.connect (() => { bt.prender (!bt.prendido); antes_de_mostrar (); caja.show_all (); });
                izq.pack_start (fila_cc (bb, "Bluetooth", bt.prendido ? "On" : "Off"), false, false, 0);
            }
            arriba.pack_start (izq, true, true, 0);

            var der = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
            var foco = tarjeta ();
            bool nm = no_molestar ();
            var bf = boton_redondo (nm, (c, w, h) => {   /* la luna de Focus */
                c.arc (w / 2, h / 2, 6, 0, 2 * Math.PI);
                c.save (); c.set_operator (Cairo.Operator.CLEAR); c.arc (w / 2 + 3.5, h / 2 - 3, 5.5, 0, 2 * Math.PI); c.fill (); c.restore ();
                c.arc (w / 2, h / 2, 6, 0, 2 * Math.PI); c.new_path ();
            });
            bf.clicked.connect (() => {
                correr ({ "xfconf-query", "-c", "xfce4-notifyd", "-p", "/do-not-disturb", "-n", "-t", "bool", "-s", no_molestar () ? "false" : "true" });
                antes_de_mostrar (); caja.show_all ();
            });
            foco.pack_start (fila_cc (bf, "Focus", nm ? "On" : "Off"), false, false, 0);
            der.pack_start (foco, true, true, 0);
            var espejo = tarjeta ();
            var be = boton_redondo (false, (c, w, h) => {
                c.set_line_width (1.3);
                redondo (c, w / 2 - 7, h / 2 - 6, 10, 8, 1.5); c.stroke ();
                redondo (c, w / 2 - 3, h / 2 - 2, 10, 8, 1.5); c.stroke ();
            });
            be.clicked.connect (() => { cerrar (); lanzar ({ "mac-settings", "display" }); });
            espejo.pack_start (fila_cc (be, "Screen", "Mirroring"), false, false, 0);
            der.pack_start (espejo, true, true, 0);
            arriba.pack_start (der, true, true, 0);
            agregar (arriba);

            var luz = backlight ();
            if (luz != null && brillo_disponible (luz)) {
                var t = tarjeta ();
                var l = new Gtk.Label ("Display"); l.xalign = 0; l.get_style_context ().add_class ("mac-titulo");
                t.pack_start (l, false, false, 0);
                int max = int.max (1, leer_entero (luz + "/max_brightness"));
                var s = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 1, 100, 1);
                s.draw_value = false;
                // Con curva, como las teclas (brightness-exponential): en nv_backlight lo que se nota está abajo; entre
                // 20 y 100 casi no cambia (Arranque, 15-11). El deslizador va de 1 a max en escala logarítmica.
                s.set_value (max > 1 ? 100.0 * Math.log (double.max (1, leer_entero (luz + "/brightness"))) / Math.log (max) : 100);
                // pkexec por cada movimiento sería lento: se aplica 120 ms después del último.
                uint espera = 0;
                s.value_changed.connect (() => {
                    if (espera != 0) Source.remove (espera);
                    espera = Timeout.add (120, () => { espera = 0; poner_brillo (luz, (int) Math.round (Math.pow (max, s.get_value () / 100))); return Source.REMOVE; });
                });
                t.pack_start (s, false, false, 0);
                agregar (t);
                seguir (s, () => espera != 0 ? s.get_value ()
                    : (max > 1 ? 100.0 * Math.log (double.max (1, leer_entero (luz + "/brightness"))) / Math.log (max) : 100));
            }

            var son = tarjeta ();
            var ls = new Gtk.Label ("Sound"); ls.xalign = 0; ls.get_style_context ().add_class ("mac-titulo");
            son.pack_start (ls, false, false, 0);
            var vs = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 0, 100, 1);
            vs.draw_value = false;
            vs.set_value (sonido.mudo ? 0 : sonido.volumen);
            vs.value_changed.connect (() => sonido.poner_volumen ((int) vs.get_value ()));
            seguir (vs, () => sonido.mudo ? 0 : sonido.volumen);
            son.pack_start (vs, false, false, 0);
            agregar (son);

            var rep = reproductor ();
            if (rep != null) {
                var m = tarjeta (Gtk.Orientation.HORIZONTAL, 8);
                var tl = new Gtk.Label (mpris_titulo (rep)); tl.xalign = 0; tl.ellipsize = Pango.EllipsizeMode.END;
                tl.get_style_context ().add_class ("mac-titulo");
                m.pack_start (tl, true, true, 0);
                var play = new Gtk.Button.with_label ("▶︎"); play.relief = Gtk.ReliefStyle.NONE;
                play.clicked.connect (() => mpris (rep, "PlayPause"));
                var sig = new Gtk.Button.with_label ("⏭"); sig.relief = Gtk.ReliefStyle.NONE;
                sig.clicked.connect (() => mpris (rep, "Next"));
                m.pack_end (sig, false, false, 0);
                m.pack_end (play, false, false, 0);
                agregar (m);
            }
        }
    }

    public class NotificationCenter : Desplegable {
        Gdk.Pixbuf? fondo = null;

        public NotificationCenter () {
            base (340);
            caja.spacing = 10;
            caja.margin = 10;
            // En Monterey el Notification Center no tiene caja: las tarjetas flotan sobre el fondo de pantalla.
            get_style_context ().add_class ("mac-flotante");
            app_paintable = true;
            // Los widgets no caben enteros en 800 px de alto: la columna se desplaza, como en la Mac.
            remove (caja);
            var desliza = new Gtk.ScrolledWindow (null, null);
            desliza.hscrollbar_policy = Gtk.PolicyType.NEVER;
            desliza.add (caja);
            add (desliza);
        }

        public void alternar (Gtk.Window barra) {
            if (get_visible ()) { cerrar (); return; }
            var g = barra.get_display ().get_primary_monitor ().get_geometry ();
            int alto = g.height - ALTO - 8;
            set_size_request (-1, alto);
            fondo = recorte_del_fondo (g.width, g.height, g.width - 360, ALTO + 4, 360, alto);
            mostrar_en (g.x + g.width - 360, g.y + ALTO + 4, barra);
        }

        public override bool draw (Cairo.Context c) {
            if (fondo != null) { Gdk.cairo_set_source_pixbuf (c, fondo, 0, 0); c.paint (); }
            else { c.set_source_rgb (0x3d / 255.0, 0x3d / 255.0, 0x3d / 255.0); c.paint (); }
            if (oscuro ()) c.set_source_rgba (0, 0, 0, 0.15); else c.set_source_rgba (1, 1, 1, 0.15);
            c.paint ();
            propagate_draw (get_child (), c);
            return true;
        }

        public override void antes_de_mostrar () {
            limpiar ();
            var avisos = notificaciones ();
            if (avisos.length () == 0) {
                var n = new Gtk.Label ("No Notifications");
                n.get_style_context ().add_class ("mac-gris");
                n.margin = 8;
                agregar (n);
            }
            foreach (var a in avisos) agregar (a);

            // Los widgets de la captura (widgets.vala): Calendar, Weather, World Clock, Stocks y Screen Time.
            agregar_widgets (caja);
            get_child ().show_all ();
        }

        /* Las de hoy, la más nueva arriba: app, título, texto y la hora. Del registro de xfce4-notifyd, en solo lectura. */
        List<Gtk.Widget> notificaciones () {
            var lista = new List<Gtk.Widget> ();
            var db = Path.build_filename (Environment.get_user_cache_dir (), "xfce4", "notifyd", "log.sqlite");
            if (!FileUtils.test (db, FileTest.EXISTS)) return lista;
            const string PY = "import json,sqlite3,sys,time\nc=sqlite3.connect('file:'+sys.argv[1]+'?mode=ro',uri=True)\nprint(json.dumps([list(r) for r in c.execute('select app_name,summary,body,timestamp from notifications order by timestamp desc limit 30')]))";
            var salida = correr ({ "python3", "-I", "-c", PY, db });
            if (salida == null) return lista;
            try {
                var p = new Json.Parser ();
                p.load_from_data (salida);
                foreach (var e in p.get_root ().get_array ().get_elements ()) {
                    var a = e.get_array ();
                    // La hora: el registro la guarda en microsegundos (hipótesis: si el número es chico, son segundos).
                    int64 marca = a.get_int_element (3);
                    int64 seg = marca > 100000000000 ? marca / 1000000 : marca;
                    if (seg < new DateTime.now_local ().to_unix () - 86400) continue;   /* solo las de las últimas 24 h */
                    var t = tarjeta (Gtk.Orientation.VERTICAL, 2);
                    var cab = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
                    var app = new Gtk.Label ((a.get_string_element (0) ?? "").up ()); app.xalign = 0; app.get_style_context ().add_class ("mac-seccion");
                    var cuando = new DateTime.from_unix_local (seg);
                    var hora = new Gtk.Label (cuando.format ("%-I:%M %p")); hora.get_style_context ().add_class ("mac-gris");
                    cab.pack_start (app, true, true, 0);
                    cab.pack_end (hora, false, false, 0);
                    t.pack_start (cab, false, false, 0);
                    var sum = new Gtk.Label (a.get_string_element (1) ?? ""); sum.xalign = 0; sum.wrap = true; sum.max_width_chars = 34;
                    sum.get_style_context ().add_class ("mac-titulo");
                    t.pack_start (sum, false, false, 0);
                    var cuerpo = a.get_string_element (2) ?? "";
                    if (cuerpo != "") {
                        var b = new Gtk.Label (cuerpo); b.xalign = 0; b.wrap = true; b.max_width_chars = 34; b.lines = 3;
                        b.ellipsize = Pango.EllipsizeMode.END;
                        t.pack_start (b, false, false, 0);
                    }
                    lista.append (t);
                }
            } catch (Error e) { debug ("notificaciones: %s", e.message); }
            return lista;
        }
    }
}
