/*
 * Los widgets del Notification Center de Monterey, los de la captura 04-notification-center (José, 12-11-2026: «los que
 * están en las capturas de Monterey»): Calendar y Weather (chicos, uno al lado del otro), World Clock (Cupertino, Tokyo,
 * Sydney y Paris con su reloj de agujas), Stocks (DOW J, S&P 500 y AAPL con su línea del día) y Screen Time, más «Edit
 * Widgets». Todo dibujado aquí (nada de Apple). Los datos de afuera, sin clave y en segundo plano: el clima de
 * Open-Meteo (Santo Domingo, como la captura) y la bolsa de Yahoo Finance; si no hay red, el widget lo dice.
 */
namespace Barra {

    const string CSS_WIDGETS = """
.mac-widget { border-radius: 16px; padding: 12px; background-color: rgba(40,40,42,0.85); color: #ffffff; }
.mac-desplegable.claro .mac-widget { background-color: rgba(246,246,246,0.9); color: #000000; }
.mac-widget.clima { background-image: linear-gradient(to bottom, #3c8ad8, #6fb0ea); color: #ffffff; }
.mac-widget .grande { font-size: 30px; font-weight: 300; }
.mac-widget .chico { font-size: 11px; }
.mac-widget .rojo { color: #ff453a; font-weight: bold; font-size: 11px; }
.mac-widget .verde-caja { background-color: #30d158; color: #ffffff; border-radius: 5px; padding: 1px 5px; font-size: 11px; }
.mac-widget .rojo-caja { background-color: #ff453a; color: #ffffff; border-radius: 5px; padding: 1px 5px; font-size: 11px; }
.mac-boton-widgets { background: rgba(120,120,128,0.35); color: inherit; border: none; border-radius: 12px; padding: 2px 12px; font-size: 12px; }
""";

    bool css_widgets = false;

    void poner_css_widgets () {
        if (css_widgets) return;
        css_widgets = true;
        var css = new Gtk.CssProvider ();
        try { css.load_from_data (CSS_WIDGETS); } catch (Error e) {}
        Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
    }

    Gtk.Box widget (string? clase = null, int ancho = -1, int alto = -1) {
        var b = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
        b.get_style_context ().add_class ("mac-widget");
        if (clase != null) b.get_style_context ().add_class (clase);
        b.set_size_request (ancho, alto);
        return b;
    }

    Gtk.Label etiqueta (string t, string? clase = null, float x = 0) {
        var l = new Gtk.Label (t);
        l.xalign = x;
        if (clase != null) l.get_style_context ().add_class (clase);
        return l;
    }

    /* Baja una URL con curl, en segundo plano; null si no hay red. */
    async string? bajar (string url) {
        try {
            var p = new Subprocess.newv ({ "curl", "-fsSL", "--max-time", "12", "-A", "Mozilla/5.0", url },
                                         SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_SILENCE);
            string? salida;
            yield p.communicate_utf8_async (null, null, out salida, null);
            return p.get_successful () ? salida : null;
        } catch (Error e) { return null; }
    }

    /* ── Calendar ── */
    Gtk.Widget widget_calendario () {
        var t = new DateTime.now_local ();
        var w = widget (null, 155, 155);
        w.pack_start (etiqueta (t.format ("%A").up (), "rojo"), false, false, 0);
        w.pack_start (etiqueta (t.format ("%-d"), "grande"), false, false, 0);
        var nada = etiqueta ("No more events today", "chico");
        nada.wrap = true; nada.max_width_chars = 16;
        nada.get_style_context ().add_class ("mac-gris");
        nada.valign = Gtk.Align.END;
        w.pack_end (nada, true, true, 0);
        return w;
    }

    /* ── Weather ── */
    string texto_tiempo (int codigo) {
        if (codigo == 0) return "Clear";
        if (codigo == 1) return "Mostly Clear";
        if (codigo == 2) return "Partly Cloudy";
        if (codigo == 3) return "Mostly Cloudy";
        if (codigo == 45 || codigo == 48) return "Foggy";
        if (codigo >= 51 && codigo <= 57) return "Drizzle";
        if (codigo >= 61 && codigo <= 67) return "Rain";
        if (codigo >= 71 && codigo <= 77) return "Snow";
        if (codigo >= 80 && codigo <= 82) return "Showers";
        if (codigo >= 95) return "Thunderstorms";
        return "";
    }

    Gtk.Widget widget_clima () {
        var w = widget ("clima", 155, 155);
        var ciudad = etiqueta ("Santo Domingo"); ciudad.get_style_context ().add_class ("mac-titulo");
        var grados = etiqueta ("--°", "grande");
        var cielo = etiqueta ("", "chico");
        var minmax = etiqueta ("", "chico");
        w.pack_start (ciudad, false, false, 0);
        w.pack_start (grados, false, false, 0);
        w.pack_end (minmax, false, false, 0);
        w.pack_end (cielo, false, false, 0);
        bajar.begin ("https://api.open-meteo.com/v1/forecast?latitude=18.47&longitude=-69.89&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1",
                     (o, r) => {
            var s = bajar.end (r);
            if (s == null) { cielo.label = "No connection"; return; }
            try {
                var p = new Json.Parser (); p.load_from_data (s);
                var raiz = p.get_root ().get_object ();
                var ahora = raiz.get_object_member ("current");
                var dia = raiz.get_object_member ("daily");
                grados.label = "%.0f°".printf (ahora.get_double_member ("temperature_2m"));
                cielo.label = texto_tiempo ((int) ahora.get_int_member ("weather_code"));
                minmax.label = "H:%.0f° L:%.0f°".printf (dia.get_array_member ("temperature_2m_max").get_double_element (0),
                                                        dia.get_array_member ("temperature_2m_min").get_double_element (0));
            } catch (Error e) { cielo.label = ""; }
        });
        return w;
    }

    /* ── World Clock ── */
    void dibujar_reloj (Cairo.Context c, double w, double h, DateTime t, bool noche) {
        double cx = w / 2, cy = h / 2, r = double.min (w, h) / 2 - 1;
        c.arc (cx, cy, r, 0, 2 * Math.PI);
        if (noche) c.set_source_rgb (0.1, 0.1, 0.1); else c.set_source_rgb (1, 1, 1);
        c.fill ();
        if (noche) c.set_source_rgb (1, 1, 1); else c.set_source_rgb (0, 0, 0);
        c.set_font_size (r * 0.32);
        for (int i = 1; i <= 12; i++) {
            double a = i * Math.PI / 6 - Math.PI / 2;
            var n = i.to_string ();
            Cairo.TextExtents e; c.text_extents (n, out e);
            c.move_to (cx + Math.cos (a) * r * 0.76 - e.width / 2 - e.x_bearing, cy + Math.sin (a) * r * 0.76 + e.height / 2);
            c.show_text (n);
        }
        double hh = (t.get_hour () % 12 + t.get_minute () / 60.0) * Math.PI / 6 - Math.PI / 2;
        double mm = (t.get_minute () + t.get_second () / 60.0) * Math.PI / 30 - Math.PI / 2;
        double ss = t.get_second () * Math.PI / 30 - Math.PI / 2;
        c.set_line_cap (Cairo.LineCap.ROUND);
        c.set_line_width (2.2); c.move_to (cx, cy); c.line_to (cx + Math.cos (hh) * r * 0.5, cy + Math.sin (hh) * r * 0.5); c.stroke ();
        c.set_line_width (1.6); c.move_to (cx, cy); c.line_to (cx + Math.cos (mm) * r * 0.78, cy + Math.sin (mm) * r * 0.78); c.stroke ();
        c.set_source_rgb (1, 0.58, 0); c.set_line_width (0.8);
        c.move_to (cx, cy); c.line_to (cx + Math.cos (ss) * r * 0.85, cy + Math.sin (ss) * r * 0.85); c.stroke ();
        c.arc (cx, cy, 1.5, 0, 2 * Math.PI); c.fill ();
    }

    Gtk.Widget widget_relojes () {
        var w = widget ();
        var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        fila.homogeneous = true;
        string[,] ciudades = { { "Cupertino", "America/Los_Angeles" }, { "Tokyo", "Asia/Tokyo" },
                               { "Sydney", "Australia/Sydney" }, { "Paris", "Europe/Paris" } };
        var aqui = new DateTime.now_local ();
        for (int i = 0; i < 4; i++) {
            var nombre = ciudades[i, 0];
            TimeZone zona;
            try { zona = new TimeZone.identifier (ciudades[i, 1]); } catch (Error e) { zona = new TimeZone.local (); }
            var col = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var dibujo = new Gtk.DrawingArea ();
            dibujo.set_size_request (60, 60);
            dibujo.draw.connect ((c) => {
                var t = new DateTime.now (zona);
                dibujar_reloj (c, dibujo.get_allocated_width (), dibujo.get_allocated_height (), t, t.get_hour () < 6 || t.get_hour () >= 18);
                return false;
            });
            Timeout.add_seconds (1, () => { if (!dibujo.get_mapped ()) return dibujo.get_parent () != null; dibujo.queue_draw (); return Source.CONTINUE; });
            var alla = new DateTime.now (zona);
            int dif = (int) ((alla.get_utc_offset () - aqui.get_utc_offset ()) / TimeSpan.HOUR);
            int dias = alla.get_day_of_year () - aqui.get_day_of_year ();
            string dia = dias > 0 ? "Tomorrow" : (dias < 0 ? "Yesterday" : "Today");
            col.pack_start (dibujo, false, false, 0);
            col.pack_start (etiqueta (nombre, "chico", 0.5f), false, false, 0);
            var d = etiqueta ("%s\n%+dHRS".printf (dia, dif), "chico", 0.5f);
            d.justify = Gtk.Justification.CENTER;
            d.get_style_context ().add_class ("mac-gris");
            col.pack_start (d, false, false, 0);
            fila.pack_start (col, true, true, 0);
        }
        w.pack_start (fila, false, false, 0);
        return w;
    }

    /* ── Stocks ── */
    Gtk.Widget widget_bolsa () {
        var w = widget ();
        w.spacing = 8;
        string[,] acciones = { { "%5EDJI", "DOW J", "Dow Jones Industrial Average" },
                               { "%5EGSPC", "S&P 500", "Standard and Poor's 500" },
                               { "AAPL", "AAPL", "Apple Inc." } };
        for (int i = 0; i < 3; i++) {
            var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            var izq = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            var sim = etiqueta (acciones[i, 1]); sim.get_style_context ().add_class ("mac-titulo");
            var nom = etiqueta (acciones[i, 2], "chico"); nom.get_style_context ().add_class ("mac-gris");
            nom.ellipsize = Pango.EllipsizeMode.END; nom.max_width_chars = 18;
            izq.pack_start (sim, false, false, 0);
            izq.pack_start (nom, false, false, 0);
            izq.set_size_request (120, -1);
            double[] cierres = {};
            double previo = 0;
            var linea = new Gtk.DrawingArea ();
            linea.set_size_request (70, 28);
            linea.draw.connect ((c) => {
                if (cierres.length < 2) return false;
                double mn = previo, mx = previo;
                foreach (var v in cierres) { mn = double.min (mn, v); mx = double.max (mx, v); }
                if (mx - mn < 1e-6) mx = mn + 1;
                double W = linea.get_allocated_width (), H = linea.get_allocated_height ();
                c.set_source_rgba (0.6, 0.6, 0.6, 0.6); c.set_line_width (0.8); c.set_dash ({ 1.5, 1.5 }, 0);
                double yp = H - (previo - mn) / (mx - mn) * H; c.move_to (0, yp); c.line_to (W, yp); c.stroke ();
                c.set_dash (null, 0);
                if (cierres[cierres.length - 1] >= previo) c.set_source_rgb (0.19, 0.82, 0.35); else c.set_source_rgb (1, 0.27, 0.23);
                c.set_line_width (1.4);
                for (int k = 0; k < cierres.length; k++) {
                    double x = k * W / (cierres.length - 1), y = H - (cierres[k] - mn) / (mx - mn) * H;
                    if (k == 0) c.move_to (x, y); else c.line_to (x, y);
                }
                c.stroke ();
                return false;
            });
            var der = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var precio = etiqueta ("--", null, 1); precio.get_style_context ().add_class ("mac-titulo");
            var cambio = etiqueta ("", null, 1);
            cambio.halign = Gtk.Align.END;
            der.pack_start (precio, false, false, 0);
            der.pack_start (cambio, false, false, 0);
            fila.pack_start (izq, false, false, 0);
            fila.pack_start (linea, true, true, 0);
            fila.pack_end (der, false, false, 0);
            w.pack_start (fila, false, false, 0);
            bajar.begin ("https://query1.finance.yahoo.com/v8/finance/chart/%s?range=1d&interval=15m".printf (acciones[i, 0]), (o, r) => {
                var s = bajar.end (r);
                if (s == null) { precio.label = "—"; return; }
                try {
                    var p = new Json.Parser (); p.load_from_data (s);
                    var res = p.get_root ().get_object ().get_object_member ("chart").get_array_member ("result").get_object_element (0);
                    var meta = res.get_object_member ("meta");
                    double ahora = meta.get_double_member ("regularMarketPrice");
                    previo = meta.has_member ("chartPreviousClose") ? meta.get_double_member ("chartPreviousClose") : ahora;
                    var cl = res.get_object_member ("indicators").get_array_member ("quote").get_object_element (0).get_array_member ("close");
                    foreach (var n in cl.get_elements ()) if (n.get_node_type () == Json.NodeType.VALUE) cierres += n.get_double ();
                    double dif = ahora - previo;
                    precio.label = ahora >= 1000 ? "%'.0f".printf (ahora) : "%.2f".printf (ahora);
                    cambio.label = "%+.2f".printf (dif);
                    cambio.get_style_context ().add_class (dif >= 0 ? "verde-caja" : "rojo-caja");
                    linea.queue_draw ();
                } catch (Error e) { precio.label = "—"; }
            });
        }
        return w;
    }

    /* ── Screen Time: como en la captura, sin datos todavía: el aviso y la cuadrícula vacía. ── */
    Gtk.Widget widget_tiempo_pantalla () {
        var w = widget (null, -1, 150);
        var t = etiqueta ("Set up Screen Time in System Preferences.", "chico");
        t.get_style_context ().add_class ("mac-gris");
        w.pack_start (t, false, false, 0);
        var g = new Gtk.DrawingArea ();
        g.set_size_request (-1, 100);
        g.draw.connect ((c) => {
            double W = g.get_allocated_width (), H = g.get_allocated_height ();
            c.set_source_rgba (0.6, 0.6, 0.6, 0.35); c.set_line_width (0.6);
            for (int k = 0; k <= 3; k++) { double y = 6 + k * (H - 22) / 3; c.move_to (0, y); c.line_to (W - 30, y); }
            c.stroke ();
            c.set_source_rgba (0.6, 0.6, 0.6, 0.8); c.set_font_size (9);
            string[] x = { "6 AM", "12 PM", "6 PM" };
            for (int k = 0; k < 3; k++) { c.move_to (k * (W - 30) / 3 + 2, H - 4); c.show_text (x[k]); }
            string[] y = { "60m", "30m", "0m" };
            for (int k = 0; k < 3; k++) { c.move_to (W - 26, 9 + k * (H - 22) / 2 + (k == 2 ? -4 : 0)); c.show_text (y[k]); }
            return false;
        });
        w.pack_start (g, true, true, 0);
        return w;
    }

    /* Todos, en el orden de la captura, y «Edit Widgets» abajo. */
    void agregar_widgets (Gtk.Box caja) {
        poner_css_widgets ();
        var chicos = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
        chicos.homogeneous = true;
        chicos.pack_start (widget_calendario (), true, true, 0);
        chicos.pack_start (widget_clima (), true, true, 0);
        caja.pack_start (chicos, false, false, 0);
        caja.pack_start (widget_relojes (), false, false, 0);
        caja.pack_start (widget_bolsa (), false, false, 0);
        caja.pack_start (widget_tiempo_pantalla (), false, false, 0);
        var editar = new Gtk.Button.with_label ("Edit Widgets");
        editar.get_style_context ().add_class ("mac-boton-widgets");
        editar.halign = Gtk.Align.CENTER;
        editar.relief = Gtk.ReliefStyle.NONE;
        caja.pack_start (editar, false, false, 4);
    }
}
