/*
 * Las hojas de Disk Utility (las «sheets» de la Mac: bajan del borde de arriba de la ventana, debajo de la barra, y la bloquean):
 *   - Erase (SUEraseSheetController, 485 × 248): ícono de 64, «Erase “X”?» en negrita de 13, el aviso en 11, Name, Format y, para
 *     el disco entero, Scheme; Security Options… (en gris: udisks no tiene borrado seguro), Cancel y Erase;
 *   - First Aid: «Run First Aid on “X”?» con Cancel y Run, y después el progreso (SUFirstAidSheet, 480 × 174);
 *   - el progreso común (SUBaseProgressSheet, 475 de ancho): título, información, barra, estado, «Show Details» y Done;
 *   - Aviso: confirmaciones y errores con la misma forma;
 *   - Info (SUInfoWindowController, 480 × 270): la tabla de propiedades.
 * Los textos son los de Localizable.strings de Disk Utility 10.15.8; los que no tienen fuente están marcados «nuestro».
 */
namespace Discos {
    public class Hoja : Gtk.Window {
        protected unowned Gtk.Window padre;
        protected Gtk.Box cuerpo;

        public Hoja (Gtk.Window padre, int ancho) {
            Object (type: Gtk.WindowType.TOPLEVEL);
            this.padre = padre;
            transient_for = padre;
            modal = true;
            decorated = false;
            resizable = false;
            destroy_with_parent = true;
            skip_taskbar_hint = true;
            skip_pager_hint = true;
            type_hint = Gdk.WindowTypeHint.DIALOG;
            get_style_context ().add_class ("du-hoja");
            cuerpo = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            cuerpo.set_size_request (ancho, -1);
            add (cuerpo);
            size_allocate.connect (() => { colocar (); });
            key_press_event.connect ((e) => {
                if (e.keyval == Gdk.Key.Escape) { al_escapar (); return true; }
                return false;
            });
        }

        protected virtual void al_escapar () { }

        /** Debajo de la barra de la ventana, centrada sobre el contenido. */
        void colocar () {
            var gw = padre.get_window ();
            var hijo = padre.get_child ();
            if (gw == null || hijo == null) return;
            int ox, oy, cx, cy;
            gw.get_origin (out ox, out oy);
            hijo.translate_coordinates (padre, 0, 0, out cx, out cy);
            int w, h;
            get_size (out w, out h);
            move (ox + cx + (hijo.get_allocated_width () - w) / 2, oy + cy);
        }

        public static Gtk.Label texto (string s, string clase, int ancho_chars = 0) {
            var l = new Gtk.Label (s);
            l.halign = Gtk.Align.START;
            l.xalign = 0;
            l.get_style_context ().add_class (clase);
            if (ancho_chars > 0) {
                l.wrap = true;
                l.max_width_chars = ancho_chars;
                l.width_chars = ancho_chars;
            }
            return l;
        }

        protected static Gtk.Button boton (string s, bool por_defecto = false) {
            var b = new Gtk.Button.with_label (s);
            b.get_style_context ().add_class ("du-boton");
            if (por_defecto) {
                b.get_style_context ().add_class ("suggested-action");
                b.can_default = true;
            }
            b.set_size_request (82, -1);
            return b;
        }

        /** La fila de arriba: ícono de 64 y, a su derecha, título y texto. */
        protected Gtk.Box cabeza (string icono, out Gtk.Label titulo, out Gtk.Label info) {
            var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
            fila.margin = 20;
            fila.margin_bottom = 8;
            var img = new Gtk.Image.from_icon_name (icono, Gtk.IconSize.DIALOG);
            img.pixel_size = 64;
            img.valign = Gtk.Align.START;
            fila.pack_start (img, false, false, 0);
            var col = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            titulo = texto ("", "du-hoja-titulo");
            info = texto ("", "du-hoja-texto", 58);
            col.pack_start (titulo, false, false, 0);
            col.pack_start (info, false, false, 0);
            fila.pack_start (col, true, true, 0);
            return fila;
        }
    }

    /** La página de progreso (SUBaseProgressSheet). */
    public class Progreso : Gtk.Box {
        Gtk.Label titulo;
        Gtk.Label info;
        Gtk.ProgressBar barra;
        Gtk.Label estado;
        Gtk.Revealer detalles;
        Gtk.TextBuffer lineas;
        Gtk.Button listo;
        Gtk.Label rotulo_detalles;
        Gtk.Image icono_flecha;
        uint pulso = 0;
        public signal void cerrado ();

        public Progreso (string icono) {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
            fila.margin = 20;
            fila.margin_bottom = 6;
            var img = new Gtk.Image.from_icon_name (icono, Gtk.IconSize.DIALOG);
            img.pixel_size = 64;
            img.valign = Gtk.Align.START;
            fila.pack_start (img, false, false, 0);
            var col = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            titulo = Hoja.texto ("", "du-hoja-titulo", 52);
            info = Hoja.texto ("", "du-hoja-texto", 58);
            barra = new Gtk.ProgressBar ();
            barra.margin_top = 4;
            estado = Hoja.texto ("", "du-hoja-texto", 58);
            col.pack_start (titulo, false, false, 0);
            col.pack_start (info, false, false, 0);
            col.pack_start (barra, false, false, 0);
            col.pack_start (estado, false, false, 0);
            fila.pack_start (col, true, true, 0);
            pack_start (fila, false, false, 0);

            var abajo = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
            abajo.margin_start = 20;
            abajo.margin_end = 14;
            abajo.margin_bottom = 14;
            var flecha = new Gtk.Button ();
            flecha.relief = Gtk.ReliefStyle.NONE;
            flecha.get_style_context ().add_class ("du-triangulo");
            icono_flecha = new Gtk.Image.from_icon_name ("pan-end-symbolic", Gtk.IconSize.MENU);
            flecha.add (icono_flecha);
            rotulo_detalles = Hoja.texto ("Show Details", "du-hoja-texto");
            var evento = new Gtk.EventBox ();
            evento.add (rotulo_detalles);
            abajo.pack_start (flecha, false, false, 0);
            abajo.pack_start (evento, false, false, 0);
            listo = new Gtk.Button.with_label ("Done");
            listo.get_style_context ().add_class ("du-boton");
            listo.get_style_context ().add_class ("suggested-action");
            listo.set_size_request (82, -1);
            listo.can_default = true;
            listo.sensitive = false;
            listo.clicked.connect (() => { cerrado (); });
            abajo.pack_end (listo, false, false, 0);
            pack_start (abajo, false, false, 0);

            detalles = new Gtk.Revealer ();
            var sw = new Gtk.ScrolledWindow (null, null);
            sw.set_size_request (435, 150);
            sw.margin_start = 20;
            sw.margin_end = 20;
            sw.margin_bottom = 20;
            sw.shadow_type = Gtk.ShadowType.IN;
            var vista = new Gtk.TextView ();
            vista.editable = false;
            vista.cursor_visible = false;
            vista.monospace = true;
            vista.get_style_context ().add_class ("du-lineas");
            lineas = vista.buffer;
            sw.add (vista);
            detalles.add (sw);
            pack_start (detalles, false, false, 0);

            flecha.clicked.connect (() => { alternar (); });
            evento.button_press_event.connect (() => { alternar (); return true; });
        }

        void alternar () {
            detalles.reveal_child = !detalles.reveal_child;
            rotulo_detalles.label = detalles.reveal_child ? "Hide Details" : "Show Details";
            icono_flecha.icon_name = detalles.reveal_child ? "pan-down-symbolic" : "pan-end-symbolic";
        }

        public void empezar (string titulo, string info) {
            this.titulo.label = titulo;
            this.info.label = info;
            estado.label = "Running…";
            listo.sensitive = false;
            pulso = Timeout.add (120, () => { barra.pulse (); return true; });
        }

        public void linea (string s) {
            Gtk.TextIter fin;
            lineas.get_end_iter (out fin);
            lineas.insert (ref fin, s + "\n", -1);
        }

        public void terminar (bool bien, string mensaje) {
            if (pulso != 0) { Source.remove (pulso); pulso = 0; }
            barra.fraction = bien ? 1.0 : 0.0;
            estado.label = bien ? "Operation successful." : "Operation failed…";
            info.label = mensaje;
            listo.sensitive = true;
            listo.grab_focus ();
            listo.grab_default ();
        }
    }

    /** Confirmación o error, con la forma de las hojas. Devuelve por respondido (true = el botón de la acción). */
    public class Aviso : Hoja {
        public signal void respondido (bool si);

        public Aviso (Gtk.Window padre, string icono, string titulo, string texto_largo, string? accion, string cancelar = "Cancel") {
            base (padre, 440);
            Gtk.Label t, i;
            cuerpo.pack_start (cabeza (icono, out t, out i), false, false, 0);
            t.label = titulo;
            i.label = texto_largo;
            var botones = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            botones.margin = 14;
            botones.margin_top = 6;
            Gtk.Button? b_accion = null;
            if (accion != null) {
                b_accion = boton (accion, true);
                b_accion.clicked.connect (() => { respondido (true); destroy (); });
                botones.pack_end (b_accion, false, false, 0);
            }
            var b_cancelar = boton (cancelar, accion == null);
            b_cancelar.clicked.connect (() => { respondido (false); destroy (); });
            botones.pack_end (b_cancelar, false, false, 0);
            cuerpo.pack_start (botones, false, false, 0);
            show_all ();
            var d = b_accion ?? b_cancelar;
            d.grab_default ();
            d.grab_focus ();
        }

        protected override void al_escapar () {
            respondido (false);
            destroy ();
        }

        public static void error (Gtk.Window padre, string titulo, string texto) {
            new Aviso (padre, "dialog-warning", titulo, texto, null, "OK");
        }
    }

    /** Erase: el volumen (mismo lugar, otro formato) o el disco entero (tabla nueva y una sola partición). */
    public class HojaBorrar : Hoja {
        Gtk.Stack paginas;
        Gtk.Entry e_nombre;
        Gtk.ComboBoxText c_formato;
        Gtk.ComboBoxText? c_esquema = null;
        Progreso progreso;
        Volumen? volumen;
        Unidad unidad;
        bool corriendo = false;

        public HojaBorrar (Gtk.Window padre, Unidad unidad, Volumen? volumen) {
            base (padre, 485);
            this.unidad = unidad;
            this.volumen = volumen;
            var nombre = volumen != null ? volumen.nombre : unidad.nombre;
            var icono = Detalle.icono_de (unidad);
            paginas = new Gtk.Stack ();
            paginas.vhomogeneous = false;      // el progreso es más bajo que el formulario: la hoja se encoge
            paginas.transition_type = Gtk.StackTransitionType.CROSSFADE;
            cuerpo.pack_start (paginas, false, false, 0);

            var form = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            Gtk.Label t, i;
            form.pack_start (cabeza (icono, out t, out i), false, false, 0);
            t.label = "Erase “%s”?".printf (nombre);
            i.label = volumen != null
                ? "Erasing “%s” will permanently erase all data stored on it. You can’t undo this action.".printf (nombre)
                : "Erasing “%s” will permanently erase all data stored on it. You can’t undo this action.".printf (nombre);

            var rejilla = new Gtk.Grid ();
            rejilla.column_spacing = 8;
            rejilla.row_spacing = 6;
            rejilla.margin_start = 84;
            rejilla.margin_top = 8;
            rejilla.margin_bottom = 16;
            e_nombre = new Gtk.Entry ();
            e_nombre.set_size_request (261, -1);
            e_nombre.activates_default = true;
            e_nombre.text = volumen != null && volumen.nombre != "Untitled" ? volumen.nombre : "Untitled";
            c_formato = new Gtk.ComboBoxText ();
            foreach (var f in Formatos.PARA_BORRAR) c_formato.append (f, Formatos.nombre (f));
            c_formato.active_id = volumen != null && volumen.tipo_fs in Formatos.PARA_BORRAR ? volumen.tipo_fs : "ext4";
            c_formato.changed.connect (al_cambiar_formato);
            fila (rejilla, 0, "Name:", e_nombre);
            fila (rejilla, 1, "Format:", c_formato);
            if (volumen == null) {
                c_esquema = new Gtk.ComboBoxText ();
                foreach (var s in Formatos.ESQUEMAS) c_esquema.append (s, Formatos.nombre_esquema (s));
                c_esquema.active_id = "gpt";
                fila (rejilla, 2, "Scheme:", c_esquema);
            }
            form.pack_start (rejilla, false, false, 0);

            var botones = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            botones.margin_start = 14;
            botones.margin_end = 14;
            botones.margin_bottom = 14;
            var seguridad = new Gtk.Button.with_label ("Security Options...");
            seguridad.get_style_context ().add_class ("du-boton");
            seguridad.sensitive = false;            // udisks no hace el borrado de varias pasadas de la Mac
            botones.pack_start (seguridad, false, false, 0);
            var borrar = boton ("Erase", true);
            borrar.clicked.connect (() => { empezar (); });
            var cancelar = boton ("Cancel");
            cancelar.clicked.connect (() => { destroy (); });
            botones.pack_end (borrar, false, false, 0);
            botones.pack_end (cancelar, false, false, 0);
            form.pack_start (botones, false, false, 0);
            paginas.add_named (form, "form");

            progreso = new Progreso (icono);
            progreso.cerrado.connect (() => { destroy (); });
            paginas.add_named (progreso, "progreso");

            show_all ();
            al_cambiar_formato ();
            borrar.grab_default ();
            e_nombre.grab_focus ();
        }

        static void fila (Gtk.Grid g, int n, string etiqueta, Gtk.Widget control) {
            var l = new Gtk.Label (etiqueta);
            l.halign = Gtk.Align.END;
            l.get_style_context ().add_class ("du-hoja-campo");
            l.set_size_request (55, -1);
            g.attach (l, 0, n, 1, 1);
            g.attach (control, 1, n, 1, 1);
        }

        void al_cambiar_formato () {
            var f = c_formato.active_id ?? "ext4";
            e_nombre.max_length = Formatos.largo_maximo (f);
            if (f == "vfat") e_nombre.text = e_nombre.text.up ();
        }

        protected override void al_escapar () {
            if (!corriendo) destroy ();
        }

        void empezar () {
            var motor = Motor.instancia;
            var formato = c_formato.active_id ?? "ext4";
            var nombre_nuevo = Formatos.ajustar_nombre (formato, e_nombre.text);
            var viejo = volumen != null ? volumen.nombre : unidad.nombre;
            corriendo = true;
            paginas.visible_child_name = "progreso";
            progreso.empezar ("Erasing “%s” and creating “%s”".printf (viejo, nombre_nuevo),
                              "Erasing “%s” (%s) and creating “%s”".printf (viejo, volumen != null ? volumen.nombre_kernel : unidad.nombre_kernel, nombre_nuevo));
            senal = motor.detalle.connect ((s) => { progreso.linea (s); });
            // las lambdas van directo en begin(): guardada en una variable local, la de fin moría al salir de aquí (se caía)
            if (volumen != null) {
                motor.borrar_volumen.begin (volumen, nombre_nuevo, formato, (o, res) => {
                    Error? error = null;
                    try { motor.borrar_volumen.end (res); } catch (Error e) { error = e; }
                    al_terminar (error);
                });
            } else {
                motor.borrar_disco.begin (unidad, nombre_nuevo, formato, c_esquema.active_id ?? "gpt", (o, res) => {
                    Error? error = null;
                    try { motor.borrar_disco.end (res); } catch (Error e) { error = e; }
                    al_terminar (error);
                });
            }
        }

        ulong senal = 0;

        void al_terminar (Error? error) {
            var motor = Motor.instancia;
            if (error != null) progreso.linea (error.message);
            motor.disconnect (senal);
            corriendo = false;
            progreso.terminar (error == null, error == null ? "Erase process is complete. Click Done to continue."
                                                            : "Erase process has failed. Click Done to continue.");
            motor.refrescar.begin ();
        }
    }

    /** First Aid: la pregunta y, con Run, el progreso. */
    public class HojaPrimerosAuxilios : Hoja {
        Gtk.Stack paginas;
        Progreso progreso;
        Volumen volumen;
        bool corriendo = false;

        public HojaPrimerosAuxilios (Gtk.Window padre, Volumen volumen) {
            base (padre, 480);
            this.volumen = volumen;
            var icono = Detalle.icono_de (volumen.unidad);
            paginas = new Gtk.Stack ();
            paginas.vhomogeneous = false;      // el progreso es más bajo que el formulario: la hoja se encoge
            cuerpo.pack_start (paginas, false, false, 0);

            var pregunta = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            Gtk.Label t, i;
            pregunta.pack_start (cabeza (icono, out t, out i), false, false, 0);
            t.label = "Run First Aid on “%s”?".printf (volumen.nombre);
            i.label = "First Aid will check the volume for errors. It will then repair the volume if necessary.";
            var botones = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            botones.margin = 14;
            botones.margin_top = 8;
            var correr = boton ("Run", true);
            correr.clicked.connect (() => { empezar (); });
            var cancelar = boton ("Cancel");
            cancelar.clicked.connect (() => { destroy (); });
            botones.pack_end (correr, false, false, 0);
            botones.pack_end (cancelar, false, false, 0);
            pregunta.pack_start (botones, false, false, 0);
            paginas.add_named (pregunta, "pregunta");

            progreso = new Progreso (icono);
            progreso.cerrado.connect (() => { destroy (); });
            paginas.add_named (progreso, "progreso");
            show_all ();
            correr.grab_default ();
            correr.grab_focus ();
        }

        protected override void al_escapar () {
            if (!corriendo) destroy ();
        }

        void empezar () {
            var motor = Motor.instancia;
            corriendo = true;
            paginas.visible_child_name = "progreso";
            progreso.empezar ("Running First Aid on “%s”".printf (volumen.nombre),
                              "Checking “%s” (%s).".printf (volumen.nombre, volumen.nombre_kernel));
            var senal = motor.detalle.connect ((s) => { progreso.linea (s); });
            motor.primeros_auxilios.begin (volumen, (o, res) => {
                bool bien;
                string msj;
                try {
                    bien = motor.primeros_auxilios.end (res);
                    msj = bien ? "First Aid process is complete. Click Done to continue."
                               : "First Aid process has failed. If possible back up the data on this volume. Click Done to continue.";
                } catch (Error e) {
                    bien = false;
                    msj = e.message.has_prefix ("This disk") || e.message.has_prefix ("First Aid") ? e.message
                          : "First Aid process has failed. If possible back up the data on this volume. Click Done to continue.";
                    progreso.linea (e.message);
                }
                motor.disconnect (senal);
                corriendo = false;
                progreso.terminar (bien, msj);
                motor.refrescar.begin ();
            });
        }
    }

    /** Info (⌘I): todas las propiedades del volumen o del disco, en dos columnas (la clave a la derecha, en negrita). */
    public class VentanaInfo : Gtk.Window {
        public VentanaInfo (Gtk.Window padre, string titulo, string[,] datos) {
            Object (title: titulo, transient_for: padre, destroy_with_parent: true);
            window_position = Gtk.WindowPosition.CENTER_ON_PARENT;
            set_default_size (480, 270);
            var cabecera = new Gtk.HeaderBar ();
            cabecera.show_close_button = true;
            cabecera.decoration_layout = "close,minimize,maximize:";
            cabecera.title = titulo;
            set_titlebar (cabecera);
            var rejilla = new Gtk.Grid ();
            rejilla.column_spacing = 10;
            rejilla.row_spacing = 4;
            rejilla.margin = 14;
            for (int i = 0; i < datos.length[0]; i++) {
                var k = new Gtk.Label (datos[i, 0] + ":");
                k.halign = Gtk.Align.END;
                k.get_style_context ().add_class ("du-clave");
                var v = new Gtk.Label (datos[i, 1]);
                v.halign = Gtk.Align.START;
                v.selectable = true;
                v.ellipsize = Pango.EllipsizeMode.MIDDLE;
                v.hexpand = true;
                v.xalign = 0;
                v.get_style_context ().add_class ("du-valor");
                rejilla.attach (k, 0, i, 1, 1);
                rejilla.attach (v, 1, i, 1, 1);
            }
            var sw = new Gtk.ScrolledWindow (null, null);
            sw.hscrollbar_policy = Gtk.PolicyType.NEVER;
            sw.add (rejilla);
            add (sw);
            show_all ();
        }
    }
}
