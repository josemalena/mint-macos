/*
 * Partition (SUPartitionSheetController, 800 × 490): el pastel de 287 × 287 a la izquierda con + y − debajo; a la derecha
 * «Partition Information» (Name, Format, Size con MB/GB/TB) y «Device Information» (Device, Scheme, Size); abajo ?, Revert,
 * Cancel y Apply. Apply pregunta con «Partition device “X”?» y la lista de lo que se borra y lo que se agrega.
 * Esta versión: + toma un hueco libre (o parte en dos una partición nueva), − borra una partición (o deshace una nueva), y el
 * tamaño se escribe. No achica ni agranda las particiones que ya existen: eso pide cambiar el tamaño del sistema de archivos
 * (Filesystem.Resize), y queda para después (DISENO.md).
 */
namespace Discos {
    class Rebanada {
        public Volumen? volumen = null;     // la partición que ya existe; null: nueva o libre
        public bool libre = false;
        public bool nueva = false;
        public string nombre = "";
        public string formato = "ext4";
        public uint64 inicio = 0;
        public uint64 tamano = 0;
        public bool chica = false;          // se dibuja más grande de lo que es (el «*» de la Mac)
    }

    class Pastel : Gtk.DrawingArea {
        public GenericArray<Rebanada> rebanadas;
        public int elegida = 0;
        public signal void elegir (int n);
        double[] desde = {};
        double[] hasta = {};

        public Pastel () {
            set_size_request (287, 287);
            add_events (Gdk.EventMask.BUTTON_PRESS_MASK);
        }

        void angulos () {
            desde = {};
            hasta = {};
            uint64 total = 0;
            foreach (var r in rebanadas.data) total += r.tamano;
            if (total == 0) return;
            const double MINIMO = 2 * Math.PI / 30;     // 12°: lo chico se ve
            double sobra = 2 * Math.PI;
            int chicas = 0;
            uint64 grande = 0;
            foreach (var r in rebanadas.data) {
                r.chica = 2 * Math.PI * r.tamano / total < MINIMO;
                if (r.chica) { chicas++; sobra -= MINIMO; } else grande += r.tamano;
            }
            double a = -Math.PI / 2;
            foreach (var r in rebanadas.data) {
                double ang = r.chica ? MINIMO : (grande > 0 ? sobra * r.tamano / grande : 0);
                desde += a;
                hasta += a + ang;
                a += ang;
            }
        }

        public override bool draw (Cairo.Context cr) {
            angulos ();
            int w = get_allocated_width (), h = get_allocated_height ();
            double cx = w / 2.0, cy = h / 2.0, radio = double.min (w, h) / 2.0 - 4;
            var fg = get_style_context ().get_color (Gtk.StateFlags.NORMAL);
            int color = 0;
            for (int i = 0; i < rebanadas.length; i++) {
                var r = rebanadas[i];
                cr.move_to (cx, cy);
                cr.arc (cx, cy, radio, desde[i], hasta[i]);
                cr.close_path ();
                var c = Gdk.RGBA ();
                if (r.libre) {
                    c.red = c.green = c.blue = 1;
                    c.alpha = 0.92;
                } else {
                    c.parse (COLORES[color++ % COLORES.length]);
                }
                Gdk.cairo_set_source_rgba (cr, c);
                cr.fill_preserve ();
                cr.set_source_rgba (fg.red, fg.green, fg.blue, 0.35);
                cr.set_line_width (1);
                cr.stroke ();
            }
            if (elegida >= 0 && elegida < rebanadas.length) {
                cr.move_to (cx, cy);
                cr.arc (cx, cy, radio, desde[elegida], hasta[elegida]);
                cr.close_path ();
                cr.set_source_rgba (0.1, 0.35, 0.9, 1);
                cr.set_line_width (3);
                cr.stroke ();
            }
            // nombre y tamaño en el medio de cada rebanada, si cabe
            var capa = create_pango_layout ("");
            for (int i = 0; i < rebanadas.length; i++) {
                var r = rebanadas[i];
                if (hasta[i] - desde[i] < 0.45) continue;
                double medio = (desde[i] + hasta[i]) / 2;
                double tx = cx + Math.cos (medio) * radio * 0.58, ty = cy + Math.sin (medio) * radio * 0.58;
                var t = (r.libre ? "Free space" : r.nombre) + (r.chica ? " *" : "") + "\n" + Formatos.tamano (r.tamano);
                capa.set_markup ("<span size='9500'>%s</span>".printf (Markup.escape_text (t)), -1);
                capa.set_alignment (Pango.Alignment.CENTER);
                int lw, lh;
                capa.get_pixel_size (out lw, out lh);
                if (r.libre) cr.set_source_rgba (0.2, 0.2, 0.2, 1); else cr.set_source_rgba (1, 1, 1, 1);
                cr.move_to (tx - lw / 2.0, ty - lh / 2.0);
                Pango.cairo_show_layout (cr, capa);
            }
            return true;
        }

        public override bool button_press_event (Gdk.EventButton e) {
            int w = get_allocated_width (), h = get_allocated_height ();
            double dx = e.x - w / 2.0, dy = e.y - h / 2.0;
            if (dx * dx + dy * dy > (double.min (w, h) / 2.0) * (double.min (w, h) / 2.0)) return false;
            double a = Math.atan2 (dy, dx);
            for (int i = 0; i < desde.length; i++) {
                for (int k = -1; k <= 1; k++) {
                    double b = a + k * 2 * Math.PI;
                    if (b >= desde[i] && b < hasta[i]) { elegir (i); return true; }
                }
            }
            return false;
        }
    }

    public class HojaParticion : Hoja {
        Unidad unidad;
        GenericArray<Rebanada> rebanadas = new GenericArray<Rebanada> ();
        GenericArray<Volumen> a_borrar = new GenericArray<Volumen> ();
        Pastel pastel;
        Gtk.Entry e_nombre;
        Gtk.ComboBoxText c_formato;
        Gtk.Entry e_tamano;
        Gtk.ComboBoxText c_unidad;
        Gtk.Label usado;
        Gtk.Label nota_chica;
        Gtk.Button mas;
        Gtk.Button menos;
        Gtk.Button aplicar;
        Gtk.Stack paginas;
        Progreso progreso;
        bool poniendo = false;
        bool corriendo = false;

        public HojaParticion (Gtk.Window padre, Unidad unidad) {
            base (padre, 800);
            this.unidad = unidad;
            paginas = new Gtk.Stack ();
            paginas.vhomogeneous = false;      // el progreso es más bajo que el formulario: la hoja se encoge
            cuerpo.pack_start (paginas, false, false, 0);
            var form = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            Gtk.Label t, i;
            form.pack_start (cabeza (Detalle.icono_de (unidad), out t, out i), false, false, 0);
            t.label = "Partition device “%s”?".printf (unidad.nombre);
            i.label = "Click add (+) to increase the number of partitions on the device. Click on each partition to change the name and format. Enter the size of each partition and click Apply.";
            i.max_width_chars = 100;

            var caja = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 32);
            caja.get_style_context ().add_class ("du-particion-caja");
            caja.margin_bottom = 12;
            var izq = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
            izq.margin = 20;
            izq.margin_end = 0;
            pastel = new Pastel ();
            pastel.rebanadas = rebanadas;
            pastel.elegir.connect ((n) => { pastel.elegida = n; poner_campos (); pastel.queue_draw (); });
            izq.pack_start (pastel, false, false, 0);
            var mm = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            mm.get_style_context ().add_class ("linked");
            mm.halign = Gtk.Align.CENTER;
            mas = new Gtk.Button.from_icon_name ("list-add-symbolic", Gtk.IconSize.MENU);
            menos = new Gtk.Button.from_icon_name ("list-remove-symbolic", Gtk.IconSize.MENU);
            mas.set_size_request (35, -1);
            menos.set_size_request (35, -1);
            mas.clicked.connect (agregar);
            menos.clicked.connect (quitar);
            mm.pack_start (mas, false, false, 0);
            mm.pack_start (menos, false, false, 0);
            izq.pack_start (mm, false, false, 0);
            caja.pack_start (izq, false, false, 0);

            var der = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
            der.margin_top = 42;
            der.margin_end = 20;
            der.pack_start (Hoja.texto ("Partition Information", "du-hoja-seccion"), false, false, 0);
            var rej = new Gtk.Grid ();
            rej.column_spacing = 6;
            rej.row_spacing = 6;
            e_nombre = new Gtk.Entry ();
            e_nombre.hexpand = true;
            e_nombre.changed.connect (() => { if (!poniendo) { var r = actual (); if (r != null && r.nueva) { r.nombre = e_nombre.text; pastel.queue_draw (); } } });
            c_formato = new Gtk.ComboBoxText ();
            foreach (var f in Formatos.PARA_BORRAR) c_formato.append (f, Formatos.nombre (f));
            c_formato.changed.connect (() => {
                if (poniendo) return;
                var r = actual ();
                if (r != null && r.nueva) {
                    r.formato = c_formato.active_id;
                    e_nombre.max_length = Formatos.largo_maximo (r.formato);
                }
            });
            var fila_tam = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
            e_tamano = new Gtk.Entry ();
            e_tamano.width_chars = 8;
            e_tamano.activate.connect (cambiar_tamano);
            e_tamano.focus_out_event.connect (() => { cambiar_tamano (); return false; });
            c_unidad = new Gtk.ComboBoxText ();
            foreach (var u in new string[] { "MB", "GB", "TB" }) c_unidad.append (u, u);
            c_unidad.active_id = "GB";
            c_unidad.changed.connect (() => { if (!poniendo) poner_campos (); });
            fila_tam.pack_start (e_tamano, false, false, 0);
            fila_tam.pack_start (c_unidad, false, false, 0);
            campo (rej, 0, "Name:", e_nombre);
            campo (rej, 1, "Format:", c_formato);
            campo (rej, 2, "Size:", fila_tam);
            der.pack_start (rej, false, false, 0);
            usado = Hoja.texto ("", "du-hoja-texto");
            usado.margin_start = 63;
            der.pack_start (usado, false, false, 0);
            nota_chica = Hoja.texto ("* Small partition shown larger than actual size.", "du-hoja-texto");
            nota_chica.margin_start = 63;
            nota_chica.no_show_all = true;
            der.pack_start (nota_chica, false, false, 0);

            var info = Hoja.texto ("Device Information", "du-hoja-seccion");
            info.margin_top = 18;
            der.pack_start (info, false, false, 0);
            var rej2 = new Gtk.Grid ();
            rej2.column_spacing = 6;
            rej2.row_spacing = 6;
            campo (rej2, 0, "Device:", Hoja.texto (unidad.nombre_kernel, "du-hoja-campo-valor"));
            campo (rej2, 1, "Scheme:", Hoja.texto (Formatos.nombre_esquema (unidad.esquema != "" ? unidad.esquema : "gpt"), "du-hoja-campo-valor"));
            campo (rej2, 2, "Size:", Hoja.texto (Formatos.tamano (unidad.tamano), "du-hoja-campo-valor"));
            der.pack_start (rej2, false, false, 0);
            caja.pack_start (der, true, true, 0);
            form.pack_start (caja, false, false, 0);

            var botones = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            botones.margin = 14;
            botones.margin_top = 4;
            var ayuda = new Gtk.Button.with_label ("?");          // el botón redondo de ayuda de la Mac (sin ayuda todavía)
            ayuda.get_style_context ().add_class ("circular");
            ayuda.sensitive = false;
            botones.pack_start (ayuda, false, false, 0);
            var revertir = boton ("Revert");
            revertir.clicked.connect (() => { armar (); });
            var centro = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            centro.hexpand = true;
            centro.pack_start (new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0), true, true, 0);
            centro.pack_start (revertir, false, false, 0);
            centro.pack_start (new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0), true, true, 0);
            botones.pack_start (centro, true, true, 0);
            aplicar = boton ("Apply", true);
            aplicar.clicked.connect (confirmar);
            var cancelar = boton ("Cancel");
            cancelar.clicked.connect (() => { destroy (); });
            botones.pack_end (aplicar, false, false, 0);
            botones.pack_end (cancelar, false, false, 0);
            form.pack_start (botones, false, false, 0);
            paginas.add_named (form, "form");

            progreso = new Progreso (Detalle.icono_de (unidad));
            progreso.cerrado.connect (() => { destroy (); });
            paginas.add_named (progreso, "progreso");

            armar ();
            show_all ();
            aplicar.grab_default ();
        }

        static void campo (Gtk.Grid g, int n, string etiqueta, Gtk.Widget control) {
            var l = new Gtk.Label (etiqueta);
            l.halign = Gtk.Align.END;
            l.set_size_request (57, -1);
            l.get_style_context ().add_class ("du-hoja-campo");
            g.attach (l, 0, n, 1, 1);
            g.attach (control, 1, n, 1, 1);
        }

        protected override void al_escapar () {
            if (!corriendo) destroy ();
        }

        /** Lo que hay en el disco: sus particiones y sus huecos libres, en orden. */
        void armar () {
            rebanadas.remove_range (0, rebanadas.length);
            a_borrar.remove_range (0, a_borrar.length);
            foreach (var v in unidad.volumenes.data) {
                if (!v.es_particion) continue;
                var r = new Rebanada ();
                r.volumen = v;
                r.nombre = v.nombre;
                r.formato = v.tipo_fs;
                r.inicio = v.desplazamiento;
                r.tamano = v.tamano;
                rebanadas.add (r);
            }
            Hueco[] hs;
            if (unidad.esquema == "") {
                hs = { Hueco () { inicio = MIB, tamano = ((unidad.tamano - 2 * MIB) / MIB) * MIB } };
            } else {
                hs = Motor.instancia.huecos (unidad);
            }
            foreach (var h in hs) {
                var r = new Rebanada ();
                r.libre = true;
                r.inicio = h.inicio;
                r.tamano = h.tamano;
                rebanadas.add (r);
            }
            ordenar ();
            pastel.elegida = 0;
            poner_campos ();
        }

        void ordenar () {
            rebanadas.sort ((a, b) => a.inicio < b.inicio ? -1 : (a.inicio > b.inicio ? 1 : 0));
            // los libres seguidos se juntan
            for (int i = rebanadas.length - 1; i > 0; i--) {
                var a = rebanadas[i - 1];
                var b = rebanadas[i];
                if (a.libre && b.libre) {
                    a.tamano = b.inicio + b.tamano - a.inicio;
                    rebanadas.remove_index (i);
                }
            }
        }

        Rebanada? actual () {
            return pastel.elegida >= 0 && pastel.elegida < rebanadas.length ? rebanadas[pastel.elegida] : null;
        }

        uint64 divisor () {
            switch (c_unidad.active_id) {
                case "MB": return 1000000;
                case "TB": return 1000000000000;
                default: return 1000000000;
            }
        }

        void poner_campos () {
            poniendo = true;
            var r = actual ();
            bool editable = r != null && r.nueva;
            e_nombre.text = r == null ? "" : (r.libre ? "Free space" : r.nombre);
            c_formato.active_id = r != null && r.formato in Formatos.PARA_BORRAR ? r.formato : null;
            if (r != null && !r.nueva && !r.libre && !(r.formato in Formatos.PARA_BORRAR)) {
                c_formato.remove_all ();
                foreach (var f in Formatos.PARA_BORRAR) c_formato.append (f, Formatos.nombre (f));
                c_formato.append (r.formato, Formatos.nombre (r.formato));
                c_formato.active_id = r.formato;
            }
            e_tamano.text = r == null ? "" : "%.2f".printf ((double) r.tamano / divisor ());
            e_nombre.sensitive = editable;
            c_formato.sensitive = editable;
            e_tamano.sensitive = editable;
            if (r == null || r.libre) usado.label = "This is free space that is not allocated to any partition. You may delete or resize to allocate the space to a partition.";
            else if (r.nueva) usado.label = "This partition will be created.";
            else if (r.volumen != null && r.volumen.montaje_del_sistema () == "/home") usado.label = "This volume contains the user home folder.";
            else if (r.volumen != null && r.volumen.montaje_del_sistema () != "") usado.label = "This volume is in use.";
            else if (r.volumen != null && r.volumen.medido) usado.label = "This volume has %s used space.".printf (Formatos.tamano (r.volumen.usado));
            else usado.label = "";
            usado.wrap = true;
            usado.max_width_chars = 52;
            bool alguna_chica = false;
            foreach (var x in rebanadas.data) if (x.chica) alguna_chica = true;
            nota_chica.visible = alguna_chica;
            mas.sensitive = r != null && (r.libre || (r.nueva && r.tamano >= 2 * MIB));
            menos.sensitive = r != null && !r.libre && !(r.volumen != null && r.volumen.montaje_del_sistema () != "");
            bool cambios = a_borrar.length > 0;
            foreach (var x in rebanadas.data) if (x.nueva) cambios = true;
            aplicar.sensitive = cambios;
            poniendo = false;
        }

        void agregar () {
            var r = actual ();
            if (r == null) return;
            if (r.libre) {
                r.libre = false;
                r.nueva = true;
                r.nombre = "Untitled";
                r.formato = "ext4";
            } else if (r.nueva) {
                // la nueva se parte en dos mitades
                uint64 mitad = (r.tamano / 2 / MIB) * MIB;
                var otra = new Rebanada ();
                otra.nueva = true;
                otra.nombre = "Untitled %d".printf (rebanadas.length + 1);
                otra.formato = r.formato;
                otra.inicio = r.inicio + mitad;
                otra.tamano = r.tamano - mitad;
                r.tamano = mitad;
                rebanadas.add (otra);
                ordenar ();
            }
            poner_campos ();
            pastel.queue_draw ();
        }

        void quitar () {
            var r = actual ();
            if (r == null || r.libre) return;
            if (r.volumen != null) a_borrar.add (r.volumen);
            r.volumen = null;
            r.nueva = false;
            r.libre = true;
            r.nombre = "";
            ordenar ();
            if (pastel.elegida >= rebanadas.length) pastel.elegida = rebanadas.length - 1;
            poner_campos ();
            pastel.queue_draw ();
        }

        /** El tamaño escrito: la nueva crece sobre el libre que le sigue o le deja libre lo que suelta. */
        void cambiar_tamano () {
            var r = actual ();
            if (r == null || !r.nueva || poniendo) return;
            double pedido = double.parse (e_tamano.text.replace (",", ""));
            if (pedido <= 0) { poner_campos (); return; }
            uint64 quiero = (((uint64) (pedido * divisor ())) / MIB) * MIB;
            int i = pastel.elegida;
            uint64 disponible = r.tamano;
            Rebanada? siguiente = i + 1 < rebanadas.length && rebanadas[i + 1].libre ? rebanadas[i + 1] : null;
            if (siguiente != null) disponible += siguiente.tamano;
            if (quiero < MIB) quiero = MIB;
            if (quiero > disponible) quiero = disponible;
            if (siguiente != null) rebanadas.remove_index (i + 1);
            r.tamano = quiero;
            if (disponible - quiero >= MIB) {
                var libre = new Rebanada ();
                libre.libre = true;
                libre.inicio = r.inicio + quiero;
                libre.tamano = disponible - quiero;
                rebanadas.add (libre);
                ordenar ();
            }
            poner_campos ();
            pastel.queue_draw ();
        }

        void confirmar () {
            var texto = new StringBuilder ();
            texto.append (a_borrar.length > 0
                ? "Partitioning this device will permanently erase the data stored on some of the partitions. You can’t undo this action.\n"
                : "Partitioning this device will change some of the partitions. No partitions will be erased.\n");
            if (a_borrar.length > 0) {
                texto.append (a_borrar.length == 1 ? "\nThis partition will be removed:\n" : "\nThese partitions will be removed:\n");
                foreach (var v in a_borrar.data) texto.append ("\t“%s”\n".printf (v.nombre));
            }
            int nuevas = 0;
            foreach (var r in rebanadas.data) if (r.nueva) nuevas++;
            if (nuevas > 0) {
                texto.append (nuevas == 1 ? "\nThis partition will be added:\n" : "\nThese partitions will be added:\n");
                foreach (var r in rebanadas.data) if (r.nueva) texto.append ("\t“%s”\n".printf (r.nombre));
            }
            var aviso = new Aviso (this, Detalle.icono_de (unidad), "Partition device “%s”?".printf (unidad.nombre), texto.str.strip (), "Partition");
            aviso.respondido.connect ((si) => { if (si) correr.begin (); });
        }

        async void correr () {
            var motor = Motor.instancia;
            corriendo = true;
            paginas.visible_child_name = "progreso";
            progreso.empezar ("Applying changes to “%s”".printf (unidad.nombre), "Partitioning “%s” (%s).".printf (unidad.nombre, unidad.nombre_kernel));
            var senal = motor.detalle.connect ((s) => { progreso.linea (s); });
            bool bien = true;
            try {
                if (unidad.esquema == "") yield motor.crear_tabla (unidad, "gpt");
                foreach (var v in a_borrar.data) yield motor.borrar_particion (v);
                yield motor.refrescar ();
                var u = motor.unidad_por_ruta (unidad.ruta_bloque) ?? unidad;
                foreach (var r in rebanadas.data)
                    if (r.nueva) yield motor.crear_particion (u, r.inicio, r.tamano, r.nombre, r.formato);
                progreso.linea ("Operation successful.");
            } catch (Error e) {
                bien = false;
                progreso.linea (e.message);
            }
            motor.disconnect (senal);
            corriendo = false;
            progreso.terminar (bien, bien ? "Partition process is complete. Click Done to continue." : "Partition process has failed. Click Done to continue.");
            motor.refrescar.begin ();
        }
    }
}
