/*
 * Lo común de System Preferences: dónde están los íconos de Apple (settings/desde-mac.sh), cómo se pintan los glifos de la
 * barra y las piezas que repiten todos los paneles (etiqueta de fila, slider con marcas, control en gris).
 */
namespace Preferencias {
    public const string APP_ID = "io.github.josemalena.MintMacosSettings";
    public const string TITULO = "System Preferences";
    public const int ICONO = 40;               // el ícono de cada panel en la cuadrícula
    public const int COLUMNAS = 8;             // paneles por fila, como en Catalina
    public const int ANCHO = 668;              // el ancho de la ventana de Catalina
    public const int BUSCADOR_ANCHO = 158;     // medido en la captura de Catalina (1 px = 1 pt)
    public const int MIN_ALTO = 380;
    public const int MIN_PAGINA = 520;         // una página de panel no baja de esto: sus listas se estiran
    public const string MOTIVO = "This feature is not available on this computer.";

    public string carpeta_apps () {
        return Path.build_filename (Environment.get_home_dir (), ".local", "share", "mint-macos", "settings");
    }

    /** Donde está instalado el System Preferences de Python (su CSS y su ventana de respaldo). */
    public string carpeta_python () {
        var env = Environment.get_variable ("MP_PYTHON_DIR");
        return env != null ? env : Path.build_filename (Environment.get_home_dir (), ".local", "lib", "mint-macos", "settings");
    }

    /** El ícono de Apple del panel (settings/iconos/ID.png), o el del tema. */
    public Gdk.Pixbuf? pixbuf_icono (string ident, string icono_tema, int lado) {
        var ruta = Path.build_filename (carpeta_apps (), "iconos", ident + ".png");
        // Los de esta cuenta o, si no tiene, los del sistema (la ISO personal): en una cuenta nueva salían todos con el
        // engranaje genérico (José, 15-11, prueba-b).
        if (!FileUtils.test (ruta, FileTest.EXISTS)) ruta = Path.build_filename ("/usr/local/share/mint-macos/settings/iconos", ident + ".png");
        try {
            if (FileUtils.test (ruta, FileTest.EXISTS)) {
                return new Gdk.Pixbuf.from_file_at_size (ruta, lado, lado);
            }
        } catch (Error e) {
        }
        var tema = Gtk.IconTheme.get_default ();
        foreach (var nombre in new string[] { icono_tema, "preferences-system" }) {
            try {
                // FORCE_SIZE: que todos midan lo mismo, aunque el tema no tenga ese tamaño.
                return tema.load_icon (nombre, lado, Gtk.IconLookupFlags.FORCE_SIZE);
            } catch (Error e) {
            }
        }
        return null;
    }

    public Gtk.Image imagen_icono (string ident, string icono_tema, int lado) {
        var img = new Gtk.Image ();
        var pb = pixbuf_icono (ident, icono_tema, lado);
        if (pb != null) {
            img.set_from_pixbuf (pb);
        }
        img.set_size_request (lado, lado);
        return img;
    }

    /** El ícono grande de un panel dentro de su página (Siri…): el de Apple o el genérico del tema. */
    public Gtk.Image imagen_icono_panel (string ident, int lado) {
        var img = new Gtk.Image ();
        var ruta = Path.build_filename (carpeta_apps (), "iconos", ident + ".png");
        try {
            img.set_from_pixbuf (new Gdk.Pixbuf.from_file_at_size (ruta, lado, lado));
        } catch (Error e) {
            img.set_from_icon_name ("preferences-system", Gtk.IconSize.DIALOG);
        }
        return img;
    }

    /**
     * El color de los glifos de la barra de herramientas: el del texto del tema (blanco con un tema oscuro, gris oscuro con uno claro; en claro la
     * Catalina usa un gris, no el negro del texto, y baja la opacidad). Sin tema que lo diga, el blanco de siempre.
     */
    public Gdk.RGBA color_de_glifo (Gtk.Widget referencia) {
        Gdk.RGBA c = Gdk.RGBA ();
        c.red = 1.0; c.green = 1.0; c.blue = 1.0; c.alpha = 0.85;
        Gdk.RGBA fg;
        if (referencia.get_style_context ().lookup_color ("theme_fg_color", out fg)) {
            bool claro = 0.2126 * fg.red + 0.7152 * fg.green + 0.0722 * fg.blue < 0.5;    // texto oscuro = tema claro
            c.red = fg.red; c.green = fg.green; c.blue = fg.blue;
            c.alpha = claro ? 0.72 : 0.85;
        }
        return c;
    }

    /** La superficie de un glifo de Apple pintada de ese color (null si el glifo no está en el disco). */
    public Cairo.ImageSurface? superficie_de_glifo (string nombre, Gdk.RGBA color) {
        int escala = Gdk.Screen.get_default ().get_monitor_scale_factor (0);
        escala = escala >= 2 ? 2 : 1;
        var ruta = Path.build_filename (carpeta_apps (), "glifos", "%s@%dx.png".printf (nombre, escala));
        Gdk.Pixbuf pb;
        try {
            pb = new Gdk.Pixbuf.from_file (ruta);
        } catch (Error e) {
            return null;
        }
        int ancho = pb.get_width (), alto = pb.get_height ();
        var mascara = new Cairo.ImageSurface (Cairo.Format.ARGB32, ancho, alto);
        var cr = new Cairo.Context (mascara);
        Gdk.cairo_set_source_pixbuf (cr, pb, 0, 0);
        cr.paint ();
        var pintado = new Cairo.ImageSurface (Cairo.Format.ARGB32, ancho, alto);
        cr = new Cairo.Context (pintado);
        cr.set_source_rgba (color.red, color.green, color.blue, color.alpha);
        cr.mask_surface (mascara, 0, 0);
        pintado.set_device_scale (escala, escala);
        return pintado;
    }

    /**
     * Un glifo de la barra de herramientas de Apple, pintado del color del tema de `referencia` (o del dado). Salen en negro de la Mac
     * (settings/desde-mac.sh): aquí se usan como máscara. Sin ellos se usa el ícono simbólico del tema.
     */
    public Gtk.Image glifo (string nombre, string respaldo, Gtk.Widget? referencia = null) {
        Gdk.RGBA color = referencia != null ? color_de_glifo (referencia) : Gdk.RGBA () { red = 1.0, green = 1.0, blue = 1.0, alpha = 0.85 };
        var sup = superficie_de_glifo (nombre, color);
        if (sup == null) {
            return new Gtk.Image.from_icon_name (respaldo, Gtk.IconSize.MENU);
        }
        return new Gtk.Image.from_surface (sup);
    }

    /** La etiqueta de una fila («Size:»), a la derecha. */
    public Gtk.Label etiqueta_fila (string texto) {
        var l = new Gtk.Label (texto);
        l.xalign = 1.0f;
        l.get_style_context ().add_class ("mp-fila-etiqueta");
        return l;
    }

    /** Un control en gris, como en una Mac que no tuviera esa función. */
    public Gtk.Widget gris (Gtk.Widget w) {
        w.set_sensitive (false);
        w.set_tooltip_text (MOTIVO);
        return w;
    }

    /** El «?» redondo de abajo a la derecha de los paneles de Catalina (aquí no hay Help Viewer: en gris). */
    public Gtk.Widget boton_ayuda () {
        var b = new Gtk.Button.with_label ("?");
        b.get_style_context ().add_class ("circular");
        b.set_size_request (24, 24);
        return gris (b);
    }

    public Gtk.Frame marco_lista () {
        var m = new Gtk.Frame (null);
        m.get_style_context ().add_class ("mp-sd-lista");
        return m;
    }

    public void margenes (Gtk.Widget w, int arriba, int abajo, int inicio, int fin) {
        w.margin_top = arriba;
        w.margin_bottom = abajo;
        w.margin_start = inicio;
        w.margin_end = fin;
    }
}

namespace Preferencias {
    /** ¿El Dock en uso es Muelle? Sí si su esquema está instalado y ya corrió en esta cuenta (tiene su carpeta de configuración);
     *  antes del cambio sigue siendo el Plank de antes. */
    public bool dock_es_muelle () {
        var fuente = SettingsSchemaSource.get_default ();
        return fuente != null && fuente.lookup ("org.mintmacos.muelle.dock.settings", true) != null
               && FileUtils.test (Path.build_filename (Environment.get_user_config_dir (), "muelle", "dock1"), FileTest.IS_DIR);
    }

    /** Los ajustes del dock1 del Dock en uso (Muelle o Plank); null si ninguno está instalado. */
    public Settings? abrir_dock () {
        var fuente = SettingsSchemaSource.get_default ();
        if (fuente == null) {
            return null;
        }
        if (dock_es_muelle ()) {
            return new Settings.with_path ("org.mintmacos.muelle.dock.settings", "/org/mintmacos/muelle/docks/dock1/");
        }
        if (fuente.lookup ("net.launchpad.plank.dock.settings", true) != null) {
            return new Settings.with_path ("net.launchpad.plank.dock.settings", "/net/launchpad/plank/docks/dock1/");
        }
        return null;
    }

    /** La carpeta de temas del usuario del Dock en uso. */
    public string carpeta_temas_dock () {
        return Path.build_filename (Environment.get_user_data_dir (), dock_es_muelle () ? "muelle" : "plank", "themes");
    }

    /** Settings del esquema si está instalado; null si no (g_settings_new con un esquema que falta aborta el programa). */
    public Settings? abrir_settings (string esquema) {
        var fuente = SettingsSchemaSource.get_default ();
        if (fuente == null || fuente.lookup (esquema, true) == null) {
            return null;
        }
        return new Settings (esquema);
    }

    /**
     * Las claves de un JSON plano (sin anidar) como texto, a la manera de str() de Python: «true» entre comillas es texto
     * «true», pero un true sin comillas es «True». Sin json-glib: los archivos que se leen aquí (timeshift.json…) son planos.
     */
    public HashTable<string, string> json_plano (string ruta) {
        var d = new HashTable<string, string> (str_hash, str_equal);
        try {
            string texto;
            FileUtils.get_contents (ruta, out texto);
            var re = new Regex ("\"((?:[^\"\\\\]|\\\\.)*)\"\\s*:\\s*(\"(?:[^\"\\\\]|\\\\.)*\"|true|false|null|-?[0-9.eE+-]+)");
            MatchInfo m;
            for (re.match (texto, 0, out m); m.matches (); m.next ()) {
                var v = m.fetch (2);
                if (v.has_prefix ("\"")) {
                    v = v.substring (1, v.length - 2).replace ("\\\"", "\"").replace ("\\\\", "\\");
                } else if (v == "true") {
                    v = "True";
                } else if (v == "false") {
                    v = "False";
                } else if (v == "null") {
                    v = "None";
                }
                d[m.fetch (1)] = v;
            }
        } catch (Error e) {
            return d;
        }
        return d;
    }

    public delegate void Hacer ();
}

namespace Preferencias {
    /** El texto de un JSON como lo escribe Python: json.dump(…, indent=4, sort_keys=True), con ensure_ascii (los no ASCII, como \uXXXX). */
    public string json_a_texto (Json.Node nodo, bool ordenar = true) {
        var sb = new StringBuilder ();
        escribir_nodo (sb, nodo, 0, ordenar);
        return sb.str;
    }

    void escribir_cadena (StringBuilder sb, string s) {
        sb.append_c ('"');
        unichar c;
        int i = 0;
        while (s.get_next_char (ref i, out c)) {
            switch (c) {
            case '"': sb.append ("\\\""); break;
            case '\\': sb.append ("\\\\"); break;
            case '\n': sb.append ("\\n"); break;
            case '\r': sb.append ("\\r"); break;
            case '\t': sb.append ("\\t"); break;
            case '\b': sb.append ("\\b"); break;
            case '\f': sb.append ("\\f"); break;
            default:
                if (c < 0x20 || c > 0x7e) {
                    if (c > 0xFFFF) {
                        uint32 v = c - 0x10000;
                        sb.append ("\\u%04x\\u%04x".printf (0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF)));
                    } else {
                        sb.append ("\\u%04x".printf (c));
                    }
                } else {
                    sb.append_unichar (c);
                }
                break;
            }
        }
        sb.append_c ('"');
    }

    void escribir_nodo (StringBuilder sb, Json.Node n, int nivel, bool ordenar) {
        var sangria = string.nfill ((nivel + 1) * 4, ' ');
        var cierre = string.nfill (nivel * 4, ' ');
        switch (n.get_node_type ()) {
        case Json.NodeType.OBJECT:
            var o = n.get_object ();
            var miembros = o.get_members ();
            if (miembros.length () == 0) {
                sb.append ("{}");
                return;
            }
            var claves = new GenericArray<string> ();
            foreach (var k in miembros) {
                claves.add (k);
            }
            if (ordenar) {
                claves.sort ((a, b) => strcmp (a, b));
            }
            sb.append ("{\n");
            for (int i = 0; i < claves.length; i++) {
                sb.append (sangria);
                escribir_cadena (sb, claves[i]);
                sb.append (": ");
                escribir_nodo (sb, o.get_member (claves[i]), nivel + 1, ordenar);
                sb.append (i + 1 < claves.length ? ",\n" : "\n");
            }
            sb.append (cierre);
            sb.append_c ('}');
            break;
        case Json.NodeType.ARRAY:
            var a = n.get_array ();
            if (a.get_length () == 0) {
                sb.append ("[]");
                return;
            }
            sb.append ("[\n");
            for (uint i = 0; i < a.get_length (); i++) {
                sb.append (sangria);
                escribir_nodo (sb, a.get_element (i), nivel + 1, ordenar);
                sb.append (i + 1 < a.get_length () ? ",\n" : "\n");
            }
            sb.append (cierre);
            sb.append_c (']');
            break;
        case Json.NodeType.VALUE:
            var t = n.get_value_type ();
            if (t == typeof (string)) {
                escribir_cadena (sb, n.get_string ());
            } else if (t == typeof (bool)) {
                sb.append (n.get_boolean () ? "true" : "false");
            } else if (t == typeof (int64)) {
                sb.append (n.get_int ().to_string ());
            } else {
                var d = n.get_double ();
                sb.append (d == Math.floor (d) && Math.fabs (d) < 1e15 ? "%.1f".printf (d) : d.to_string ());
            }
            break;
        default:
            sb.append ("null");
            break;
        }
    }

    /** ¿Está la miniapp (applet) de Cinnamon en la barra de arriba? (enabled-applets: «panel1:zona:orden:uuid:instancia») */
    public bool applet_en_barra (string uuid) {
        foreach (var e in new Settings ("org.cinnamon").get_strv ("enabled-applets")) {
            var p = e.split (":");
            if (p.length >= 5 && p[3] == uuid) {
                return true;
            }
        }
        return false;
    }

    /** La pone en la barra (a la derecha, al final) o la quita; Cinnamon la carga o la descarga al momento. */
    public void poner_applet_en_barra (string uuid, bool si) {
        var cin = new Settings ("org.cinnamon");
        string[] lista = {};
        int orden = 0, instancia = 100;
        string panel = "panel1";
        bool quitada = false;
        foreach (var e in cin.get_strv ("enabled-applets")) {
            var p = e.split (":");
            if (p.length >= 5) {
                panel = p[0];
                int o = int.parse (p[2]), i = int.parse (p[4]);
                if (p[1] == "right" && o >= orden) {
                    orden = o + 1;
                }
                if (i >= instancia) {
                    instancia = i + 1;
                }
                if (p[3] == uuid) {
                    if (si) {
                        return;          // ya está (donde la haya puesto la persona: no se mueve)
                    }
                    if (!quitada) {
                        quitada = true;  // se quita una sola entrada, la primera; si la persona tiene más copias, quedan
                        continue;
                    }
                }
            }
            lista += e;
        }
        if (si) {
            lista += "%s:right:%d:%s:%d".printf (panel, orden, uuid, instancia);
        }
        cin.set_strv ("enabled-applets", lista);
    }
}
