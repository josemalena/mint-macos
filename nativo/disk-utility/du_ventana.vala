/*
 * La ventana de Disk Utility. La de Catalina no tiene nib (se arma en código), así que lo que no sale de un nib ni de
 * Localizable.strings es hipótesis hasta tener una captura (DISENO.md): la barra con la barra lateral y View a la izquierda,
 * y Volume (+ −), First Aid, Partition, Erase, Restore, Mount/Unmount e Info a la derecha, cada botón con su nombre debajo;
 * la barra lateral con «Internal», «External» y «Disk Images»; y el panel de du_detalle.vala a la derecha.
 * Los glifos de la barra salen de ~/.local/share/mint-macos/disk-utility (recursos.sh los copia de la Mac; nunca van al repo).
 * Sin ellos, los íconos simbólicos del tema.
 */
namespace Discos {
    const string CSS = """
window.du-ventana label { font-family: ".SF NS"; }
.du-lateral, .du-lateral.view { background-color: alpha(@theme_fg_color, 0.04); }
.du-lateral.view:selected { background-color: alpha(@theme_selected_bg_color, 0.85); }
.du-boton-barra { padding: 2px 6px; min-width: 52px; }
.du-boton-barra label { font-size: 11px; }
.du-detalle .du-nombre { font-size: 24px; font-weight: bold; }
.du-detalle .du-descripcion { font-size: 13px; }
.du-detalle .du-sistema { font-size: 11px; opacity: 0.8; }
.du-caja-tamano { border: 1px solid alpha(@theme_fg_color, 0.25); border-radius: 4px; }
.du-tamano { font-size: 18px; font-weight: 300; }
.du-compartido { font-size: 9px; }
.du-celda { border-bottom: 1px solid alpha(@theme_fg_color, 0.12); padding: 4px 8px; }
.du-clave { font-size: 11px; font-weight: bold; }
.du-valor { font-size: 11px; }
.du-hoja { background-color: @theme_bg_color; border: 1px solid alpha(@theme_fg_color, 0.30); }
.du-hoja-titulo { font-size: 13px; font-weight: bold; }
.du-hoja-texto { font-size: 11px; }
.du-hoja-seccion { font-size: 13px; font-weight: bold; }
.du-hoja-campo { font-size: 13px; }
.du-particion-caja { border-top: 1px solid alpha(@theme_fg_color, 0.15); border-bottom: 1px solid alpha(@theme_fg_color, 0.15);
  background-color: alpha(@theme_fg_color, 0.03); }
.du-lineas { font-size: 11px; }
""";

    enum Col { ICONO, TEXTO, CLASE, RUTA, EXPULSAR }
    enum Clase { SECCION, UNIDAD, VOLUMEN }

    public class Ventana : Gtk.ApplicationWindow {
        Motor motor = Motor.instancia;
        Gtk.HeaderBar cabecera;
        Gtk.Paned division;
        Gtk.TreeView lateral;
        Gtk.TreeStore arbol;
        Gtk.Stack derecha;
        Detalle detalle;
        bool solo_volumenes = true;
        string elegido = "";              // lo elegido: «u:» + la ruta de udisks del disco, o «v:» + la del volumen
                                          // (un disco con el sistema de archivos sin tabla tiene la misma ruta en las dos filas)
        bool armando = false;
        HashTable<string, Gtk.Button> botones = new HashTable<string, Gtk.Button> (str_hash, str_equal);
        HashTable<string, Gtk.Label> rotulos = new HashTable<string, Gtk.Label> (str_hash, str_equal);
        HashTable<string, SimpleAction> acciones = new HashTable<string, SimpleAction> (str_hash, str_equal);
        public string? elegir_al_abrir = null;

        public Ventana (Gtk.Application app) {
            Object (application: app);
            show_menubar = false;
            title = "Disk Utility";
            set_default_size (870, 560);
            window_position = Gtk.WindowPosition.CENTER;
            get_style_context ().add_class ("du-ventana");
            MacOS.aplicar_css (CSS);

            cabecera = new Gtk.HeaderBar ();
            cabecera.show_close_button = true;
            cabecera.decoration_layout = "close,minimize,maximize:";
            cabecera.title = Guardas.solo_loop ? "Disk Utility (loop only)" : "Disk Utility";
            set_titlebar (cabecera);
            armar_barra ();

            division = new Gtk.Paned (Gtk.Orientation.HORIZONTAL);
            arbol = new Gtk.TreeStore (5, typeof (string), typeof (string), typeof (int), typeof (string), typeof (bool));
            lateral = new Gtk.TreeView.with_model (arbol);
            lateral.get_style_context ().add_class ("du-lateral");
            lateral.headers_visible = false;
            lateral.show_expanders = false;
            lateral.level_indentation = 12;
            lateral.activate_on_single_click = false;
            var col = new Gtk.TreeViewColumn ();
            var r_icono = new Gtk.CellRendererPixbuf ();
            r_icono.stock_size = Gtk.IconSize.LARGE_TOOLBAR;
            col.pack_start (r_icono, false);
            col.add_attribute (r_icono, "icon-name", Col.ICONO);
            var r_texto = new Gtk.CellRendererText ();
            r_texto.ellipsize = Pango.EllipsizeMode.END;
            col.pack_start (r_texto, true);
            col.add_attribute (r_texto, "markup", Col.TEXTO);
            col.expand = true;
            lateral.append_column (col);
            var col_exp = new Gtk.TreeViewColumn ();
            var r_exp = new Gtk.CellRendererPixbuf ();
            r_exp.icon_name = "media-eject-symbolic";
            col_exp.pack_start (r_exp, false);
            col_exp.add_attribute (r_exp, "visible", Col.EXPULSAR);
            lateral.append_column (col_exp);
            lateral.get_selection ().set_select_function ((sel, modelo, ruta, ya) => {
                Gtk.TreeIter it;
                modelo.get_iter (out it, ruta);
                int clase;
                modelo.get (it, Col.CLASE, out clase);
                return clase != Clase.SECCION;
            });
            lateral.get_selection ().changed.connect (al_elegir);
            lateral.button_press_event.connect (al_clic_lateral);
            var sw = new Gtk.ScrolledWindow (null, null);
            sw.hscrollbar_policy = Gtk.PolicyType.NEVER;
            sw.add (lateral);
            sw.set_size_request (220, -1);
            division.pack1 (sw, false, false);

            derecha = new Gtk.Stack ();
            derecha.add_named (new Gtk.Box (Gtk.Orientation.VERTICAL, 0), "vacio");
            detalle = new Detalle ();
            var swd = new Gtk.ScrolledWindow (null, null);
            swd.hscrollbar_policy = Gtk.PolicyType.NEVER;
            swd.add (detalle);
            derecha.add_named (swd, "detalle");
            division.pack2 (derecha, true, false);
            division.position = 220;
            add (division);

            registrar_acciones ();
            string error;
            if (!motor.conectar (out error)) {
                Idle.add (() => { Aviso.error (this, "Disk Utility can’t read the disks.", error); return false; });
            }
            motor.cambiado.connect (rearmar);
            motor.refrescar.begin ();
            show_all ();
            poner_botones ();
        }

        Unidad? sel_unidad () { return elegido.has_prefix ("u:") ? motor.unidad_por_ruta (elegido.substring (2)) : null; }
        Volumen? sel_volumen () { return elegido.has_prefix ("v:") ? motor.volumen_por_ruta (elegido.substring (2)) : null; }

        // ---- la barra -------------------------------------------------------------------------------------------

        /** Un glifo de Disk Utility (si está en ~/.local/share/mint-macos/disk-utility) o el del tema. */
        Gtk.Image glifo (string nombre, string respaldo) {
            int escala = get_scale_factor ();
            var ruta = Path.build_filename (Environment.get_user_data_dir (), "mint-macos", "disk-utility",
                                            "%s_enabled@%dx.png".printf (nombre, escala > 1 ? 2 : 1));
            if (FileUtils.test (ruta, FileTest.EXISTS)) {
                try {
                    var pb = new Gdk.Pixbuf.from_file (ruta);
                    if (!MacOS.tema_es_claro ()) pb = aclarar (pb);
                    var s = Gdk.cairo_surface_create_from_pixbuf (pb, escala > 1 ? 2 : 1, null);
                    return new Gtk.Image.from_surface (s);
                } catch (Error e) {}
            }
            var img = new Gtk.Image.from_icon_name (respaldo, Gtk.IconSize.LARGE_TOOLBAR);
            img.pixel_size = 18;
            return img;
        }

        /** Los glifos de la Mac son negros con transparencia («template»): en el tema oscuro van claros. */
        static Gdk.Pixbuf aclarar (Gdk.Pixbuf pb) {
            var p = pb.add_alpha (false, 0, 0, 0);
            unowned uint8[] px = p.get_pixels_with_length ();
            int n = p.n_channels, fila = p.rowstride;
            for (int y = 0; y < p.height; y++)
                for (int x = 0; x < p.width; x++) {
                    int i = y * fila + x * n;
                    px[i] = px[i + 1] = px[i + 2] = 0xe6;
                }
            return p;
        }

        Gtk.Button boton_barra (string clave, string rotulo, string glifo_nombre, string respaldo, string tip) {
            var b = new Gtk.Button ();
            b.relief = Gtk.ReliefStyle.NONE;
            b.get_style_context ().add_class ("du-boton-barra");
            b.tooltip_text = tip;
            var caja = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            caja.pack_start (glifo (glifo_nombre, respaldo), false, false, 0);
            var l = new Gtk.Label (rotulo);
            caja.pack_start (l, false, false, 0);
            b.add (caja);
            botones.insert (clave, b);
            rotulos.insert (clave, l);
            return b;
        }

        void armar_barra () {
            var lat = boton_barra ("lateral", "", "sidebar", "view-dual-symbolic", "Show or hide the sidebar");
            lat.clicked.connect (() => { activar ("barra-lateral"); });
            cabecera.pack_start (lat);

            var ver = new Gtk.MenuButton ();
            ver.relief = Gtk.ReliefStyle.NONE;
            ver.get_style_context ().add_class ("du-boton-barra");
            var caja_ver = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var img_ver = new Gtk.Image.from_icon_name ("view-list-symbolic", Gtk.IconSize.LARGE_TOOLBAR);
            img_ver.pixel_size = 18;
            caja_ver.pack_start (img_ver, false, false, 0);
            caja_ver.pack_start (new Gtk.Label ("View"), false, false, 0);
            ver.add (caja_ver);
            var menu_ver = new Menu ();
            menu_ver.append ("Show Only Volumes", "win.ver::volumenes");
            menu_ver.append ("Show All Devices", "win.ver::dispositivos");
            ver.menu_model = menu_ver;
            cabecera.pack_start (ver);

            // de derecha a izquierda (pack_end)
            var info = boton_barra ("info", "Info", "info", "dialog-information-symbolic", "See information about the selected item");
            info.clicked.connect (() => { activar ("info"); });
            cabecera.pack_end (info);
            var montar = boton_barra ("montar", "Mount", "mountUnmount", "media-eject-symbolic", "Mount the selected volume");
            montar.clicked.connect (() => { activar ("montar"); });
            cabecera.pack_end (montar);
            var restaurar = boton_barra ("restaurar", "Restore", "restore", "edit-undo-symbolic", "Restore");
            restaurar.sensitive = false;
            cabecera.pack_end (restaurar);
            var borrar = boton_barra ("borrar", "Erase", "erase", "edit-clear-all-symbolic", "Erase and reformat the selected volume, container, or device partition map");
            borrar.clicked.connect (() => { activar ("borrar"); });
            cabecera.pack_end (borrar);
            var particion = boton_barra ("particion", "Partition", "partition", "drive-multidisk-symbolic", "Divide a device into multiple partitions/volumes");
            particion.clicked.connect (() => { activar ("particion"); });
            cabecera.pack_end (particion);
            var auxilios = boton_barra ("auxilios", "First Aid", "firstaid", "emblem-system-symbolic", "Detect and repair errors in the selected volume, container, or device partition map");
            auxilios.clicked.connect (() => { activar ("auxilios"); });
            cabecera.pack_end (auxilios);

            // Volume (+ −): solo para APFS en la Mac; aquí no hay contenedores APFS que se puedan escribir.
            var vol = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var mm = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            mm.get_style_context ().add_class ("linked");
            var vmas = new Gtk.Button.from_icon_name ("list-add-symbolic", Gtk.IconSize.MENU);
            var vmenos = new Gtk.Button.from_icon_name ("list-remove-symbolic", Gtk.IconSize.MENU);
            vmas.sensitive = vmenos.sensitive = false;
            vmas.tooltip_text = "Add/Delete APFS Volume";
            mm.pack_start (vmas, false, false, 0);
            mm.pack_start (vmenos, false, false, 0);
            vol.pack_start (mm, false, false, 0);
            var lv = new Gtk.Label ("Volume");
            lv.sensitive = false;
            vol.pack_start (lv, false, false, 0);
            vol.get_style_context ().add_class ("du-boton-barra");
            vol.valign = Gtk.Align.CENTER;
            cabecera.pack_end (vol);
        }

        void activar (string accion) {
            var a = acciones.lookup (accion);
            if (a != null && a.enabled) a.activate (null);
        }

        // ---- las acciones (la barra, los menús y los atajos) ----------------------------------------------------

        void accion (string nombre, owned SimpleActionActivateCallback hacer) {
            var a = new SimpleAction (nombre, null);
            a.activate.connect ((p) => { hacer (p); });
            add_action (a);
            acciones.insert (nombre, a);
        }

        delegate void SimpleActionActivateCallback (Variant? p);

        void registrar_acciones () {
            accion ("cerrar", (p) => { close (); });
            accion ("minimizar", (p) => { iconify (); });
            accion ("principal", (p) => { present (); });
            accion ("info", (p) => { abrir_info (); });
            accion ("mostrar-en-finder", (p) => { mostrar_en_finder (); });
            accion ("auxilios", (p) => { primeros_auxilios (); });
            accion ("montar", (p) => { montar_o_desmontar (); });
            accion ("expulsar", (p) => { expulsar (); });
            accion ("borrar", (p) => { borrar (); });
            accion ("particion", (p) => { partir (); });
            accion ("barra-lateral", (p) => {
                var sw = division.get_child1 ();
                sw.visible = !sw.visible;
            });
            var ver = new SimpleAction.stateful ("ver", VariantType.STRING, new Variant.string ("volumenes"));
            ver.activate.connect ((p) => {
                ver.set_state (p);
                solo_volumenes = p.get_string () == "volumenes";
                rearmar ();
            });
            add_action (ver);
            accion ("ver-volumenes", (p) => { ver.activate (new Variant.string ("volumenes")); });
            accion ("ver-dispositivos", (p) => { ver.activate (new Variant.string ("dispositivos")); });

            string[,] atajos = {
                { "win.cerrar", "<Primary>w" }, { "win.minimizar", "<Primary>m" }, { "win.principal", "<Primary>d" },
                { "win.info", "<Primary>i" }, { "win.expulsar", "<Primary>e" }, { "win.particion", "<Primary><Shift>p" },
                { "win.borrar", "<Primary><Shift>e" }, { "win.ver-volumenes", "<Primary>1" }, { "win.ver-dispositivos", "<Primary>2" },
                { "win.barra-lateral", "<Primary><Alt>s" }
            };
            for (int i = 0; i < atajos.length[0]; i++) application.set_accels_for_action (atajos[i, 0], { atajos[i, 1] });
        }

        // ---- la barra lateral -----------------------------------------------------------------------------------

        void rearmar () {
            armando = true;
            arbol.clear ();
            string[] titulos = { "Internal", "External", "Disk Images" };
            Gtk.TreeIter? elegir = null;
            for (int s = 0; s < 3; s++) {
                bool hay = false;
                foreach (var u in motor.unidades.data) if ((int) u.seccion == s) hay = true;
                if (!hay) continue;
                Gtk.TreeIter sec;
                arbol.append (out sec, null);
                arbol.set (sec, Col.ICONO, null, Col.TEXTO, "<span size='small' weight='bold' alpha='60%'>%s</span>".printf (titulos[s]),
                           Col.CLASE, Clase.SECCION, Col.RUTA, "", Col.EXPULSAR, false);
                foreach (var u in motor.unidades.data) {
                    if ((int) u.seccion != s) continue;
                    var padre = sec;
                    bool mostrar_disco = !solo_volumenes || u.volumenes.length == 0;
                    if (mostrar_disco) {
                        Gtk.TreeIter it;
                        arbol.append (out it, sec);
                        arbol.set (it, Col.ICONO, Detalle.icono_de (u), Col.TEXTO, Markup.escape_text (u.nombre), Col.CLASE, Clase.UNIDAD,
                                   Col.RUTA, "u:" + u.ruta_bloque, Col.EXPULSAR, u.expulsable && !u.del_sistema && solo_volumenes == false && u.seccion != Seccion.INTERNO);
                        if ("u:" + u.ruta_bloque == elegido) elegir = it;
                        padre = it;
                    }
                    foreach (var v in u.volumenes.data) {
                        Gtk.TreeIter it;
                        arbol.append (out it, padre);
                        var texto = Markup.escape_text (v.nombre);
                        if (!v.montado && v.tiene_fs) texto = "<span alpha='55%'>%s</span>".printf (texto);
                        arbol.set (it, Col.ICONO, Detalle.icono_de (u), Col.TEXTO, texto, Col.CLASE, Clase.VOLUMEN,
                                   Col.RUTA, "v:" + v.ruta, Col.EXPULSAR, v.montado && u.seccion != Seccion.INTERNO && v.montaje_del_sistema () == "");
                        if ("v:" + v.ruta == elegido) elegir = it;
                    }
                }
            }
            lateral.expand_all ();
            armando = false;
            if (elegir_al_abrir != null) {
                var o = motor.buscar (elegir_al_abrir);
                if (o != null) {
                    elegido = (o is Unidad) ? "u:" + ((Unidad) o).ruta_bloque : "v:" + ((Volumen) o).ruta;
                    elegir_al_abrir = null;
                    rearmar ();
                    return;
                }
            }
            if (elegir == null) elegir = primera_fila ();
            if (elegir != null) lateral.get_selection ().select_iter (elegir);
            else al_elegir ();
        }

        /** --elegir con la ventana ya abierta. */
        public void elegir (string quien) {
            elegir_al_abrir = quien;
            rearmar ();
        }

        Gtk.TreeIter? primera_fila () {
            Gtk.TreeIter sec, hijo;
            if (!arbol.get_iter_first (out sec)) return null;
            do {
                if (arbol.iter_children (out hijo, sec)) return hijo;
            } while (arbol.iter_next (ref sec));
            return null;
        }

        void al_elegir () {
            if (armando) return;
            Gtk.TreeModel m;
            Gtk.TreeIter it;
            if (lateral.get_selection ().get_selected (out m, out it)) {
                string ruta;
                m.get (it, Col.RUTA, out ruta);
                elegido = ruta;
            }
            var u = sel_unidad ();
            var v = sel_volumen ();
            if (v != null) {
                detalle.mostrar_volumen (v);
                derecha.visible_child_name = "detalle";
            } else if (u != null) {
                detalle.mostrar_unidad (u);
                derecha.visible_child_name = "detalle";
            } else {
                derecha.visible_child_name = "vacio";
            }
            poner_botones ();
        }

        /** El clic en el ⏏ de una fila desmonta (o expulsa el disco). */
        bool al_clic_lateral (Gdk.EventButton e) {
            Gtk.TreePath? ruta = null;
            Gtk.TreeViewColumn? col = null;
            if (e.button != 1 || !lateral.get_path_at_pos ((int) e.x, (int) e.y, out ruta, out col, null, null)) return false;
            if (ruta == null || col != lateral.get_column (1)) return false;
            Gtk.TreeIter it;
            arbol.get_iter (out it, ruta);
            bool exp;
            string r;
            arbol.get (it, Col.EXPULSAR, out exp, Col.RUTA, out r);
            if (!exp) return false;
            var v = r.has_prefix ("v:") ? motor.volumen_por_ruta (r.substring (2)) : null;
            var u = r.has_prefix ("u:") ? motor.unidad_por_ruta (r.substring (2)) : null;
            if (v != null) {
                motor.desmontar.begin (v, (o, res) => {
                    try { motor.desmontar.end (res); } catch (Error err) { Aviso.error (this, "Could not unmount “%s”.".printf (v.nombre), err.message); }
                    motor.refrescar.begin ();
                });
            } else if (u != null) {
                elegido = "u:" + u.ruta_bloque;
                expulsar ();
            }
            return true;
        }

        void poner_botones () {
            var u = sel_unidad ();
            var v = sel_volumen ();
            var disco = v != null ? v.unidad : u;
            bool del_sistema_v = v != null && v.montaje_del_sistema () != "";
            bool auxilios = v != null && v.tiene_fs && !del_sistema_v;
            bool montar = v != null && v.tiene_fs && !del_sistema_v;
            bool borrar = disco != null && !disco.solo_lectura && (v != null ? !del_sistema_v : !disco.del_sistema);
            bool partir = disco != null && !disco.solo_lectura && !disco.del_sistema && !disco.sin_tabla_con_fs;
            bool expulsar = disco != null && disco.expulsable && !disco.del_sistema;
            habilitar ("auxilios", auxilios);
            habilitar ("montar", montar);
            habilitar ("borrar", borrar);
            habilitar ("particion", partir);
            habilitar ("expulsar", expulsar);
            habilitar ("info", disco != null);
            habilitar ("mostrar-en-finder", v != null && v.montado);
            var r = rotulos.lookup ("montar");
            if (r != null) r.label = v != null && v.montado ? "Unmount" : "Mount";
            var b = botones.lookup ("montar");
            if (b != null) b.tooltip_text = v != null && v.montado ? "Unmount the selected volume" : "Mount the selected volume";
        }

        void habilitar (string accion, bool si) {
            var a = acciones.lookup (accion);
            if (a != null) a.set_enabled (si);
            var b = botones.lookup (accion);
            if (b != null) b.sensitive = si;
        }

        // ---- lo que hace cada botón -----------------------------------------------------------------------------

        void primeros_auxilios () {
            var v = sel_volumen ();
            if (v != null) new HojaPrimerosAuxilios (this, v);
        }

        void montar_o_desmontar () {
            var v = sel_volumen ();
            if (v == null) return;
            if (v.montado) {
                motor.desmontar.begin (v, (o, res) => {
                    try { motor.desmontar.end (res); } catch (Error e) { Aviso.error (this, "Could not unmount “%s”.".printf (v.nombre), e.message); }
                    motor.refrescar.begin ();
                });
            } else {
                motor.montar.begin (v, (o, res) => {
                    try { motor.montar.end (res); } catch (Error e) { Aviso.error (this, "Could not mount “%s”.".printf (v.nombre), e.message); }
                    motor.refrescar.begin ();
                });
            }
        }

        void expulsar () {
            var u = sel_unidad ();
            var v = sel_volumen ();
            var disco = v != null ? v.unidad : u;
            if (disco == null) return;
            motor.expulsar.begin (disco, (o, res) => {
                try {
                    motor.expulsar.end (res);
                } catch (Error e) {
                    Aviso.error (this, "Failed to eject “%s” because an error occurred: %s".printf (disco.nombre, e.message), "");
                }
                motor.refrescar.begin ();
            });
        }

        void borrar () {
            var u = sel_unidad ();
            var v = sel_volumen ();
            if (v != null) new HojaBorrar (this, v.unidad, v);
            else if (u != null) new HojaBorrar (this, u, null);
        }

        void partir () {
            var u = sel_unidad ();
            var v = sel_volumen ();
            var disco = v != null ? v.unidad : u;
            if (disco == null) return;
            if (disco.esquema == "dos") {
                Aviso.error (this, "Partition device “%s”?".printf (disco.nombre), "Disks with Master Boot Record partition maps can’t be partitioned.");
                return;
            }
            new HojaParticion (this, disco);
        }

        void mostrar_en_finder () {
            var v = sel_volumen ();
            if (v == null || !v.montado) return;
            try {
                AppInfo.launch_default_for_uri (File.new_for_path (v.punto).get_uri (), null);
            } catch (Error e) {
                warning ("%s", e.message);
            }
        }

        void abrir_info () {
            var u = sel_unidad ();
            var v = sel_volumen ();
            if (v != null) {
                string[,] d = {
                    { "Name", v.nombre }, { "Mount point", v.montado ? v.punto : "Not Mounted" },
                    { "File system", Formatos.nombre (v.tipo_fs) }, { "File system UUID", v.uuid },
                    { "Device", v.dispositivo }, { "Partition type", v.tipo_particion },
                    { "Partition number", v.numero.to_string () }, { "Size", Formatos.bytes (v.tamano) },
                    { "Used space", v.medido ? Formatos.bytes (v.usado) : "—" }, { "Free space", v.medido ? Formatos.bytes (v.libre) : "—" },
                    { "Owners enabled", Formatos.con_duenos (v.tipo_fs) ? "Yes" : "No" }, { "Writable", v.unidad.solo_lectura ? "No" : "Yes" },
                    { "Connection", v.unidad.conexion }, { "Location", v.unidad.seccion == Seccion.INTERNO ? "Internal" : "External" }
                };
                new VentanaInfo (this, v.nombre, d);
            } else if (u != null) {
                string[,] d = {
                    { "Name", u.nombre }, { "Device", u.dispositivo }, { "Size", Formatos.bytes (u.tamano) },
                    { "Partition map", Formatos.nombre_esquema (u.esquema) }, { "Child count", u.volumenes.length.to_string () },
                    { "Connection", u.conexion }, { "Solid state", u.estado_solido ? "Yes" : "No" },
                    { "S.M.A.R.T. status", u.es_loop ? "Not Supported" : u.smart }, { "Ejectable", u.expulsable ? "Yes" : "No" },
                    { "Writable", u.solo_lectura ? "No" : "Yes" }, { "Disk image", u.archivo_loop != "" ? u.archivo_loop : "—" }
                };
                new VentanaInfo (this, u.nombre, d);
            }
        }
    }
}
