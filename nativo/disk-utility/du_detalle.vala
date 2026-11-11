/*
 * El panel de la derecha: SUVolumeWorkspaceViewController y SUDeviceWorkspaceViewController (nib de Disk Utility 10.15.8,
 * 632 × 423): ícono de 64 en (32, 24), el nombre en negrita de 24, la descripción en 13, la versión del sistema en 11, la caja del
 * tamaño de 120 × 40 a la derecha (tamaño en fina de 18); una raya en y 110, la barra de uso (568 × 100) en y 137, otra raya en
 * y 259 y la tabla de datos (568 × 96) en y 286.
 * Hipótesis (sin captura de Catalina): el orden de las filas de la tabla, los colores de la barra y el «•» de la descripción.
 */
namespace Discos {
    /** Un pedazo de la barra de uso. */
    struct Pedazo {
        public string nombre;
        public uint64 tamano;
        public string color;
    }

    const string[] COLORES = { "#3d7cf4", "#46b85a", "#f29b30", "#a55ad8", "#f2c94c", "#35b8b1", "#e8577a" };

    class BarraUso : Gtk.DrawingArea {
        Pedazo[] pedazos = {};
        uint64 total = 0;

        public BarraUso () {
            set_size_request (568, 100);
        }

        public void poner (Pedazo[] p, uint64 total) {
            pedazos = p;
            this.total = total;
            queue_draw ();
        }

        public override bool draw (Cairo.Context cr) {
            int ancho = get_allocated_width ();
            var ctx = get_style_context ();
            var fg = ctx.get_color (Gtk.StateFlags.NORMAL);
            const double ALTO_BARRA = 24;
            const double Y = 10;
            const double R = 4;
            // el marco de la barra (lo libre se ve vacío)
            redondeado (cr, 0.5, Y + 0.5, ancho - 1, ALTO_BARRA, R);
            cr.set_source_rgba (fg.red, fg.green, fg.blue, 0.06);
            cr.fill_preserve ();
            cr.set_source_rgba (fg.red, fg.green, fg.blue, 0.25);
            cr.set_line_width (1);
            cr.stroke ();
            if (total == 0) return true;
            cr.save ();
            redondeado (cr, 1, Y + 1, ancho - 2, ALTO_BARRA - 1, R);
            cr.clip ();
            double x = 1;
            foreach (var p in pedazos) {
                double w = (ancho - 2) * ((double) p.tamano / total);
                if (p.color != "") {
                    var c = Gdk.RGBA ();
                    c.parse (p.color);
                    Gdk.cairo_set_source_rgba (cr, c);
                    cr.rectangle (x, Y + 1, w, ALTO_BARRA - 1);
                    cr.fill ();
                    // la raya blanca entre pedazos
                    cr.set_source_rgba (1, 1, 1, 0.8);
                    cr.rectangle (x + w - 1, Y + 1, 1, ALTO_BARRA - 1);
                    cr.fill ();
                }
                x += w;
            }
            cr.restore ();

            // la leyenda: punto de color, nombre y tamaño, en columnas de 140
            var capa = create_pango_layout ("");
            double lx = 0, ly = Y + ALTO_BARRA + 14;
            foreach (var p in pedazos) {
                var c = Gdk.RGBA ();
                if (p.color != "") {
                    c.parse (p.color);
                } else {
                    c.red = fg.red;
                    c.green = fg.green;
                    c.blue = fg.blue;
                    c.alpha = 0.25;
                }
                cr.arc (lx + 5, ly + 7, 5, 0, 2 * Math.PI);
                Gdk.cairo_set_source_rgba (cr, c);
                cr.fill ();
                Gdk.cairo_set_source_rgba (cr, fg);
                capa.set_markup ("<span size='10500'>%s</span>".printf (Markup.escape_text (p.nombre)), -1);
                cr.move_to (lx + 15, ly - 1);
                Pango.cairo_show_layout (cr, capa);
                capa.set_markup ("<span size='10500' weight='600'>%s</span>".printf (Formatos.tamano (p.tamano)), -1);
                cr.move_to (lx + 15, ly + 15);
                Pango.cairo_show_layout (cr, capa);
                lx += 140;
                if (lx + 130 > ancho) { lx = 0; ly += 34; }
            }
            return true;
        }

        static void redondeado (Cairo.Context cr, double x, double y, double w, double h, double r) {
            cr.new_sub_path ();
            cr.arc (x + w - r, y + r, r, -Math.PI / 2, 0);
            cr.arc (x + w - r, y + h - r, r, 0, Math.PI / 2);
            cr.arc (x + r, y + h - r, r, Math.PI / 2, Math.PI);
            cr.arc (x + r, y + r, r, Math.PI, 3 * Math.PI / 2);
            cr.close_path ();
        }
    }

    public class Detalle : Gtk.Box {
        Gtk.Image icono;
        Gtk.Label nombre;
        Gtk.Label descripcion;
        Gtk.Label sistema;
        Gtk.Label tamano;
        Gtk.Label compartido;
        BarraUso barra;
        Gtk.Label[] claves = {};
        Gtk.Label[] valores = {};

        public Detalle () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            get_style_context ().add_class ("du-detalle");
            margin_start = 32;
            margin_end = 32;
            margin_top = 24;

            var cabeza = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 16);
            icono = new Gtk.Image ();
            icono.pixel_size = 64;
            icono.valign = Gtk.Align.START;
            cabeza.pack_start (icono, false, false, 0);
            var textos = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            nombre = etiqueta ("du-nombre");
            descripcion = etiqueta ("du-descripcion");
            sistema = etiqueta ("du-sistema");
            // un nombre largo («WDC WDS500G2B0A-00SM50 Media») se corta con «…» en vez de ensanchar la ventana
            nombre.ellipsize = descripcion.ellipsize = sistema.ellipsize = Pango.EllipsizeMode.END;
            textos.pack_start (nombre, false, false, 0);
            textos.pack_start (descripcion, false, false, 0);
            textos.pack_start (sistema, false, false, 0);
            cabeza.pack_start (textos, true, true, 0);
            var caja_tam = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var marco = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            marco.get_style_context ().add_class ("du-caja-tamano");
            marco.set_size_request (120, 40);
            tamano = etiqueta ("du-tamano");
            tamano.halign = Gtk.Align.CENTER;
            tamano.valign = Gtk.Align.CENTER;
            marco.pack_start (tamano, true, true, 0);
            compartido = etiqueta ("du-compartido");
            compartido.halign = Gtk.Align.CENTER;
            caja_tam.pack_start (marco, false, false, 0);
            caja_tam.pack_start (compartido, false, false, 0);
            caja_tam.margin_top = 10;
            cabeza.pack_end (caja_tam, false, false, 0);
            cabeza.vexpand = false;
            pack_start (cabeza, false, false, 0);

            var raya1 = new Gtk.Separator (Gtk.Orientation.HORIZONTAL);
            raya1.margin_top = 18;
            pack_start (raya1, false, false, 0);
            barra = new BarraUso ();
            barra.margin_top = 22;
            pack_start (barra, false, false, 0);
            var raya2 = new Gtk.Separator (Gtk.Orientation.HORIZONTAL);
            raya2.margin_top = 22;
            pack_start (raya2, false, false, 0);

            var tabla = new Gtk.Grid ();
            tabla.get_style_context ().add_class ("du-tabla");
            tabla.margin_top = 22;
            tabla.column_homogeneous = true;
            for (int fila = 0; fila < 4; fila++) {
                for (int col = 0; col < 2; col++) {
                    var celda = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
                    celda.get_style_context ().add_class ("du-celda");
                    var k = etiqueta ("du-clave");
                    var v = etiqueta ("du-valor");
                    v.halign = Gtk.Align.END;
                    v.ellipsize = Pango.EllipsizeMode.MIDDLE;
                    v.selectable = true;
                    celda.pack_start (k, false, false, 0);
                    celda.pack_end (v, true, true, 0);
                    tabla.attach (celda, col, fila, 1, 1);
                    claves += k;
                    valores += v;
                }
            }
            pack_start (tabla, false, false, 0);
        }

        static Gtk.Label etiqueta (string clase) {
            var l = new Gtk.Label ("");
            l.halign = Gtk.Align.START;
            l.xalign = 0;
            l.get_style_context ().add_class (clase);
            return l;
        }

        void filas (string[] datos) {
            // datos: clave, valor… en el orden de la tabla (izquierda, derecha; de arriba abajo)
            for (int i = 0; i < claves.length; i++) {
                claves[i].label = i * 2 < datos.length ? datos[i * 2] + ":" : "";
                valores[i].label = i * 2 + 1 < datos.length ? datos[i * 2 + 1] : "";
            }
        }

        public static string icono_de (Unidad u) {
            if (u.optica) return "media-optical";
            if (u.seccion == Seccion.INTERNO) return "drive-harddisk";
            if (u.es_loop) return "drive-removable-media";
            return u.conexion == "USB" ? "drive-harddisk-usb" : "drive-removable-media";
        }

        static string ubicacion (Unidad u) { return u.seccion == Seccion.INTERNO ? "Internal" : "External"; }

        public void mostrar_volumen (Volumen v) {
            var u = v.unidad;
            icono.icon_name = icono_de (u);
            nombre.label = v.nombre;
            var tipo = u.es_loop ? "Disk Image Volume" : "%s %s Physical Volume".printf (u.conexion, ubicacion (u));
            descripcion.label = "%s • %s".printf (tipo, Formatos.nombre (v.tipo_fs));
            sistema.label = v.montado ? version_del_sistema (v.punto) : "";
            sistema.visible = sistema.label != "";
            tamano.label = Formatos.tamano (v.tamano);
            compartido.label = "";

            Pedazo[] p = {};
            if (v.medido) {
                p += Pedazo () { nombre = "Used", tamano = v.usado, color = COLORES[0] };
                p += Pedazo () { nombre = "Free", tamano = v.libre, color = "" };
                barra.poner (p, v.usado + v.libre);
            } else {
                p += Pedazo () { nombre = v.montado ? "Used" : "Not Mounted", tamano = v.tamano, color = "#9a9a9a" };
                barra.poner (p, v.tamano);
            }
            filas ({
                "Mount Point", v.montado ? v.punto : "Not Mounted", "Type", tipo,
                "Capacity", Formatos.tamano (v.tamano), "Owners", Formatos.con_duenos (v.tipo_fs) ? "Enabled" : "Disabled",
                "Available", v.medido ? Formatos.tamano (v.libre) : "—", "Connection", u.conexion,
                "Used", v.medido ? Formatos.tamano (v.usado) : "—", "Device", v.nombre_kernel
            });
        }

        public void mostrar_unidad (Unidad u) {
            icono.icon_name = icono_de (u);
            nombre.label = u.nombre;
            var tipo = u.es_loop ? "Disk Image" : "%s %s Physical Disk".printf (u.conexion, ubicacion (u));
            descripcion.label = "%s • %s".printf (tipo, Formatos.nombre_esquema (u.esquema));
            sistema.label = "";
            sistema.visible = false;
            tamano.label = Formatos.tamano (u.tamano);
            compartido.label = "";

            Pedazo[] p = {};
            uint64 ocupado = 0;
            int i = 0;
            foreach (var v in u.volumenes.data) {
                p += Pedazo () { nombre = v.nombre, tamano = v.tamano, color = COLORES[i++ % COLORES.length] };
                ocupado += v.tamano;
            }
            // el MiB de cada punta que deja la tabla GUID no es «Free space»: solo un hueco de verdad (16 MiB o más)
            if (u.tamano > ocupado + 16 * MIB) p += Pedazo () { nombre = "Free space", tamano = u.tamano - ocupado, color = "" };
            barra.poner (p, u.tamano);
            filas ({
                "Location", ubicacion (u), "Capacity", Formatos.tamano (u.tamano),
                "Connection", u.conexion, "Child count", u.volumenes.length.to_string (),
                "Partition Map", Formatos.nombre_esquema (u.esquema), "Type", u.es_loop ? "Disk Image" : (u.estado_solido ? "Solid state" : "Disk"),
                "S.M.A.R.T. status", u.es_loop ? "Not Supported" : u.smart, "Device", u.nombre_kernel
            });
        }

        /** La línea de la versión del sistema (en la Mac, «macOS 10.15.8»): el PRETTY_NAME de etc/os-release del volumen. */
        static string version_del_sistema (string punto) {
            try {
                string s;
                FileUtils.get_contents (Path.build_filename (punto, "etc", "os-release"), out s);
                foreach (var l in s.split ("\n"))
                    if (l.has_prefix ("PRETTY_NAME=")) return l.substring (12).replace ("\"", "");
            } catch (FileError e) {}
            return "";
        }
    }
}
