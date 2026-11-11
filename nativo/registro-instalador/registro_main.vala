/*
 * mac-registro-instalador [--archivo LOG] [--nivel errores|progreso|todo]: Window ▸ Installer Log del instalador de
 * sapOS (install-sapos/DISENO-INSTALADOR.md, 1.4).
 *
 * Las cadenas son las de IASUtilities.framework de Catalina 10.15.8 (LogWindowExtras.strings, verificadas): el título
 * «Installer Log», «Detail Level» con «Show Errors Only», «Show Errors and Progress» y «Show All Logs», «Filter»,
 * «Save», «Print Log…», el archivo «Installer Log <fecha>.txt» y «Couldn’t Save» / «You do not have permission to save
 * the file at that location.». La ventana del nib (LogWindow.nib) es una tabla con las columnas Line y Message.
 * Print Log… no va: en la sesión del instalador no hay impresoras.
 *
 * Sigue en vivo el session.log de Calamares: el lanzador (sapos-instalar) lo pone en
 * /run/sapos-instalador/calamares/session.log; si no está, ~/.cache/calamares/session.log y el del disco instalado
 * (/var/log/sapos-instalacion.log). Cada línea es «AAAA-MM-DD - HH:MM:SS [nivel]: …» (Logger.cpp de Calamares 3.3.5):
 * 1 error, 2 aviso, 6 debug, 8 verbose. «Errors and Progress» suma los avisos, los «Starting job» de la cola de trabajos
 * y las líneas «sapos:» de los guiones del instalador.
 */
namespace Registro {

    const string[] CANDIDATOS = {
        "/run/sapos-instalador/calamares/session.log",
        "/var/log/sapos-instalacion.log"
    };

    public enum Nivel { ERRORES, PROGRESO, TODO }

    /* Lo que dice una línea del registro de Calamares: su nivel (0 si no trae) y si es de progreso. */
    int nivel_de (string linea) {
        int a = linea.index_of (" [");
        if (a < 0 || a > 24) return 0;
        int b = linea.index_of ("]:", a);
        if (b < 0) return 0;
        return int.parse (linea.substring (a + 2, b - a - 2));
    }

    bool se_ve (string linea, Nivel n) {
        if (n == Nivel.TODO) return true;
        int nv = nivel_de (linea);
        if (nv == 1) return true;
        if (n == Nivel.ERRORES) return linea.contains ("sapos: ✗") || linea.contains ("ERROR");
        return nv == 2 || linea.contains ("Starting job") || linea.contains ("Starting EMERGENCY JOB")
            || linea.contains ("sapos:") || linea.contains ("Installation failed");
    }

    public class Ventana : Gtk.ApplicationWindow {
        Gtk.ListStore filas;
        Gtk.TreeModelFilter filtradas;
        Gtk.TreeView tabla;
        Gtk.ComboBoxText detalle;
        Gtk.SearchEntry buscar;
        Nivel nivel = Nivel.PROGRESO;
        string? archivo = null;
        int64 leido = 0;
        int numero = 0;
        FileMonitor? monitor = null;

        public Ventana (Gtk.Application app, string? archivo_pedido, Nivel n) {
            Object (application: app, title: "Installer Log");
            nivel = n;
            set_default_size (760, 420);

            var caja = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            add (caja);

            // La barra: Detail Level a la izquierda; Filter y Save a la derecha, con su nombre debajo como en
            // una barra de herramientas de la Mac.
            var barra = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
            barra.margin = 8;
            caja.pack_start (barra, false, false, 0);

            detalle = new Gtk.ComboBoxText ();
            detalle.append ("errores", "Show Errors Only");
            detalle.append ("progreso", "Show Errors and Progress");
            detalle.append ("todo", "Show All Logs");
            detalle.active = (int) nivel;
            detalle.changed.connect (() => { nivel = (Nivel) detalle.active; refiltrar (); });
            barra.pack_start (con_nombre (detalle, "Detail Level"), false, false, 0);

            var guardar = new Gtk.Button.with_label ("Save");
            guardar.clicked.connect (guardar_como);
            barra.pack_end (con_nombre (guardar, "Save"), false, false, 0);

            buscar = new Gtk.SearchEntry ();
            buscar.placeholder_text = "Filter";
            buscar.width_chars = 22;
            buscar.search_changed.connect (refiltrar);
            barra.pack_end (con_nombre (buscar, "Filter"), false, false, 0);

            filas = new Gtk.ListStore (2, typeof (int), typeof (string));
            filtradas = new Gtk.TreeModelFilter (filas, null);
            filtradas.set_visible_func ((m, it) => {
                string texto; m.get (it, 1, out texto);
                if (texto == null || !se_ve (texto, nivel)) return false;
                string q = buscar.text.strip ().down ();
                return q == "" || texto.down ().contains (q);
            });
            tabla = new Gtk.TreeView.with_model (filtradas);
            tabla.headers_visible = true;
            tabla.enable_search = false;
            var linea = new Gtk.CellRendererText ();
            linea.xalign = 1;
            linea.foreground = "#8E8E93";
            tabla.insert_column_with_attributes (-1, "Line", linea, "text", 0);
            var mensaje = new Gtk.CellRendererText ();
            mensaje.family = "SF Mono";
            tabla.insert_column_with_attributes (-1, "Message", mensaje, "text", 1);
            tabla.get_selection ().mode = Gtk.SelectionMode.MULTIPLE;

            var desliza = new Gtk.ScrolledWindow (null, null);
            desliza.add (tabla);
            caja.pack_start (desliza, true, true, 0);

            // ⌘C copia las líneas escogidas (con keyd, ⌘C llega como Ctrl+C).
            var copiar = new SimpleAction ("copiar", null);
            copiar.activate.connect (copiar_escogidas);
            add_action (copiar);
            var todo = new SimpleAction ("todo", null);
            todo.activate.connect (() => tabla.get_selection ().select_all ());
            add_action (todo);
            var guardar_accion = new SimpleAction ("guardar", null);
            guardar_accion.activate.connect (guardar_como);
            add_action (guardar_accion);

            elegir_archivo (archivo_pedido);
            Timeout.add_seconds (2, () => { if (archivo == null) elegir_archivo (null); leer_lo_nuevo (); return Source.CONTINUE; });
            show_all ();
        }

        static Gtk.Widget con_nombre (Gtk.Widget w, string nombre) {
            var c = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            c.pack_start (w, false, false, 0);
            var l = new Gtk.Label (nombre);
            l.get_style_context ().add_class ("dim-label");
            l.attributes = new Pango.AttrList ();
            l.attributes.insert (Pango.attr_scale_new (0.85));
            c.pack_start (l, false, false, 0);
            return c;
        }

        void elegir_archivo (string? pedido) {
            string[] lista = {};
            if (pedido != null) lista += pedido;
            foreach (var c in CANDIDATOS) lista += c;
            lista += Path.build_filename (Environment.get_user_cache_dir (), "calamares", "session.log");
            foreach (var c in lista) {
                if (FileUtils.test (c, FileTest.IS_REGULAR) && FileUtils.test (c, FileTest.EXISTS)) {
                    if (archivo == c) return;
                    archivo = c;
                    leido = 0; numero = 0; filas.clear ();
                    try {
                        monitor = File.new_for_path (c).monitor_file (FileMonitorFlags.NONE);
                        monitor.changed.connect (() => leer_lo_nuevo ());
                    } catch (Error e) { monitor = null; }
                    leer_lo_nuevo ();
                    return;
                }
            }
        }

        void leer_lo_nuevo () {
            if (archivo == null) return;
            try {
                var f = File.new_for_path (archivo);
                var info = f.query_info (FileAttribute.STANDARD_SIZE, FileQueryInfoFlags.NONE);
                int64 tam = info.get_size ();
                if (tam < leido) { leido = 0; numero = 0; filas.clear (); }   // Calamares rota el registro al arrancar
                if (tam == leido) return;
                var s = f.read ();
                s.seek (leido, SeekType.SET);
                var datos = new DataInputStream (s);
                size_t n;
                string? l;
                bool abajo = esta_abajo ();
                while ((l = datos.read_line_utf8 (out n)) != null) {
                    leido += (int64) n + 1;
                    Gtk.TreeIter it;
                    filas.append (out it);
                    filas.set (it, 0, ++numero, 1, l);
                }
                if (abajo) ir_abajo ();
            } catch (Error e) {
                // El registro cambia de dueño o desaparece entre lecturas: se vuelve a intentar en 2 s.
            }
        }

        bool esta_abajo () {
            var adj = tabla.get_vadjustment ();
            return adj == null || adj.value + adj.page_size >= adj.upper - 4;
        }

        void ir_abajo () {
            Idle.add (() => {
                var adj = tabla.get_vadjustment ();
                if (adj != null) adj.value = adj.upper - adj.page_size;
                return Source.REMOVE;
            });
        }

        void refiltrar () { filtradas.refilter (); ir_abajo (); }

        string lo_que_se_ve (bool solo_escogidas) {
            var sb = new StringBuilder ();
            var sel = tabla.get_selection ();
            filtradas.foreach ((m, p, it) => {
                if (solo_escogidas && !sel.iter_is_selected (it)) return false;
                string texto; m.get (it, 1, out texto);
                sb.append (texto); sb.append_c ('\n');
                return false;
            });
            return sb.str;
        }

        void copiar_escogidas () {
            Gtk.Clipboard.get_default (get_display ()).set_text (lo_que_se_ve (true), -1);
        }

        void guardar_como () {
            var d = new Gtk.FileChooserNative ("Save", this, Gtk.FileChooserAction.SAVE, "Save", "Cancel");
            d.do_overwrite_confirmation = true;
            d.set_current_name ("Installer Log %s.txt".printf (new DateTime.now_local ().format ("%d-%b-%Y")));
            d.set_current_folder (Environment.get_home_dir ());
            if (d.run () == Gtk.ResponseType.ACCEPT) {
                try {
                    FileUtils.set_contents (d.get_filename (), lo_que_se_ve (false));
                } catch (Error e) {
                    var a = new Gtk.MessageDialog (this, Gtk.DialogFlags.MODAL, Gtk.MessageType.WARNING, Gtk.ButtonsType.OK,
                                                   "Couldn’t Save");
                    a.secondary_text = "You do not have permission to save the file at that location.";
                    a.run ();
                    a.destroy ();
                }
            }
            d.destroy ();
        }
    }

    public class Aplicacion : Gtk.Application {
        string? archivo = null;
        Nivel nivel = Nivel.PROGRESO;

        public Aplicacion () {
            Object (application_id: "io.github.josemalena.MintMacosRegistroInstalador", flags: ApplicationFlags.HANDLES_COMMAND_LINE);
        }

        protected override void startup () {
            base.startup ();
            // El menú de la app, para la barra de menús (Menu1 lo lee de la ventana): File y Edit.
            var menu = new GLib.Menu ();
            var archivo_m = new GLib.Menu ();
            archivo_m.append ("Save…", "win.guardar");
            var cerrar = new GLib.Menu ();
            cerrar.append ("Close", "app.cerrar");
            archivo_m.append_section (null, cerrar);
            menu.append_submenu ("File", archivo_m);
            var editar = new GLib.Menu ();
            editar.append ("Copy", "win.copiar");
            editar.append ("Select All", "win.todo");
            menu.append_submenu ("Edit", editar);
            set_menubar (menu);
            var c = new SimpleAction ("cerrar", null);
            c.activate.connect (() => { var w = get_active_window (); if (w != null) w.close (); });
            add_action (c);
            set_accels_for_action ("win.guardar", { "<Primary>s" });
            set_accels_for_action ("app.cerrar", { "<Primary>w" });
            set_accels_for_action ("win.copiar", { "<Primary>c" });
            set_accels_for_action ("win.todo", { "<Primary>a" });
        }

        public override int command_line (ApplicationCommandLine cmd) {
            var args = cmd.get_arguments ();
            for (int i = 1; i < args.length; i++) {
                if (args[i] == "--archivo" && i + 1 < args.length) archivo = args[++i];
                else if (args[i] == "--nivel" && i + 1 < args.length) {
                    string n = args[++i];
                    nivel = n == "errores" ? Nivel.ERRORES : (n == "todo" ? Nivel.TODO : Nivel.PROGRESO);
                }
            }
            // Una sola ventana: ⌘L otra vez la trae al frente (Installer.app hace lo mismo).
            var w = get_active_window ();
            if (w == null) w = new Ventana (this, archivo, nivel);
            w.present ();
            return 0;
        }
    }
}

int main (string[] args) {
    Environment.set_prgname ("mac-registro-instalador");
    Environment.set_application_name ("Installer Log");
    return new Registro.Aplicacion ().run (args);
}
