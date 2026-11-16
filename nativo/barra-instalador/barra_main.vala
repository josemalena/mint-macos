/*
 * mac-barra-instalador [--escritorio]: la barra de menús de la Mac en Vala, para donde no está la de Cinnamon
 * (install-sapos/DISENO-INSTALADOR.md, 1.2).
 *
 *   (sin opciones)   la del instalador de sapOS, como la de macOS Recovery: el menú Apple reducido (Startup Disk…,
 *                    Restart, Shut Down; lo pidió José el 11-11-2026), y para el instalador y «sapOS Utilities» los
 *                    menús fijos del Installer de la Mac: Edit, Utilities y Window con Installer Log ⌘L.
 *   --escritorio     la del escritorio de sapOS en Xfce: el menú Apple completo (el de applets/applemenu@macos).
 *
 * Fuentes (verificadas en Catalina 10.15.8): el menú de Installer.app (MainMenu.nib: About Installer, Quit Installer ⌘Q;
 * Edit; Window: Minimize ⌘M, Zoom ⌃⌥⌘Z, Installer Log ⌘L, Bring All to Front) y su InstallerMenuAdditions.plist
 * (Utilities: Startup Disk, Reset Password, Disk Utility, Terminal, System Profiler, Network Utility; van los que
 * sapOS tiene). El orden del menú Apple reducido es hipótesis: no hay captura de Recovery.
 *
 * Las demás apps (Disk Utility, la Terminal, cualquiera de GTK o con DBusMenu) traen sus menús por el servicio de
 * siempre, org.mintmacos.Menu1 (nativo/menu, DBUS.md): esta barra solo dibuja lo que el servicio le da.
 * Los atajos: con keyd, ⌘L y ⌘Q llegan como Ctrl+L y Ctrl+Q, y ⌘M como Super+M (keyd/default.conf). Esta barra los
 * toma solo cuando la app del frente es el instalador (en la Terminal, ⌘L es de la Terminal); ⌘M, siempre.
 */
namespace Barra {

    [DBus (name = "org.mintmacos.Menu1")]
    interface Menu1 : Object {
        public abstract async void barra (uint xid, out uint version, out HashTable<string, Variant>[] items) throws Error;
        public abstract async void abrir (uint xid, string id, out uint version, out HashTable<string, Variant>[] items) throws Error;
        public abstract async void cerrar (uint xid, string id) throws Error;
        public abstract async bool activar (uint xid, uint version, string id) throws Error;
        public abstract async HashTable<string, Variant>[] menu_app (uint xid) throws Error;
        public abstract async HashTable<string, Variant>[] buscar (uint xid, string texto) throws Error;
        public signal void barra_cambio (uint xid);
        public signal void arbol_cambio (uint xid, string id);
    }

    const string DIR = "/usr/share/sapos-instalador";
    const int ALTO = 24;   // Monterey: 24 px a 1x (la captura de la barra mide 25 con su borde)

    const string CSS = """
.mac-barra { background-color: rgba(246, 246, 246, 0.96); box-shadow: inset 0 -1px rgba(0, 0, 0, 0.18); }
.mac-barra.monterey { background-color: transparent; box-shadow: none; }
.mac-barra.monterey menubar > menuitem { color: #000000; font-size: 13px; }
.mac-barra.monterey.oscura menubar > menuitem, .mac-barra.monterey.oscura .mac-reloj { color: #ffffff; }
.mac-barra .mac-reloj { font-family: ".SF NS", "Inter", sans-serif; font-size: 13px; font-weight: normal; color: #000000; }
.mac-barra menubar { background: transparent; border: none; box-shadow: none; padding: 0 0 0 6px; min-height: 0; }
/* La manzana como en Monterey (02-barra-menu-sola-claro, a 1x): el resaltado empieza a 6 px del borde, la manzana a 20
   (12×15 px) y el nombre de la app a 54 (José, 15-11: «la manzana está muy a la derecha»). */
/* José, 16-11: solo el nombre de la app va en negrita; los demás menús en letra normal (antes salían más gruesos que en
   Monterey). Entre palabras, 23 px como en Monterey 12.7.6 a 1x (capturas-20261116/monterey-menu-apple-abierto-claro-1x):
   11 px a cada lado; la manzana sigue a 20 y el nombre de la app a 54. */
.mac-barra menubar > menuitem.mac-apple { padding: 0 9px 0 14px; }
.mac-barra menubar > menuitem { padding: 0 11px; min-height: 0; color: #000000; font-family: ".SF NS"; font-size: 14px; }
.mac-barra menubar > menuitem:hover { background-color: #1a62e0; color: #ffffff; border-radius: 0; }
.mac-barra menubar > menuitem label { font-weight: normal; }
.mac-barra menubar > menuitem.mac-app > label { font-weight: bold; }
/* La misma letra que los applets de Cinnamon (globalmenu@macos, appmenu@macos y .constanza-menu del tema): arriba .SF NS
   a 10pt (la app a 600), y en los menús que se abren «.SF NS Menú» a 10.5pt. Sin esto los menús salían con la letra del
   tema de Xfce (Inter 10) y no se parecían a los de Cinnamon (José, 15-11). */
.mac-barra menubar > menuitem, .mac-barra .mac-reloj { font-family: ".SF NS", "Inter", sans-serif; font-size: 13px; }
/* Los menús largos (View de System Preferences) se pueden desplazar y GTK les guardaba arriba el sitio de la flecha
   aunque estuviera apagada: un hueco de una fila antes del primer ítem (José, 15-11). La flecha apagada no ocupa nada. */
menu > arrow.top:disabled, menu > arrow.bottom:disabled { min-height: 0; padding: 0; margin: 0; border: none; -gtk-icon-source: none; }
/* El mismo tamaño que los títulos de la barra: en Monterey las mayúsculas miden 9 px en los dos (02-barra-menu-go-abierto-claro;
   José, 16-11-2026: «El tamaño de la fuente se ve distinto entre el menú de la barra y el menú que se despliega»). */
menu, menu menuitem, menu menuitem label, menu menuitem accellabel { font-family: ".SF NS Menú", ".SF NS", "Inter", sans-serif; font-size: 13px; }
/* Los atajos de la derecha, como en Monterey: semibold y gris (José, 16-11-2026: «Son pesos distintos, no va sin Bold,
   va semibold»; el gris medido en 02-barra-menu-go-abierto-claro es el mismo de un ítem apagado). */
menu menuitem label.mac-atajo { font-weight: 600; }
""";

    /* El nombre que la barra enseña para la app del frente. */
    string nombre_app (Wnck.Window w) {
        string clase = (w.get_class_instance_name () ?? w.get_class_group_name () ?? "").down ();
        switch (clase) {
            case "calamares": return "Install sapOS";
            case "mac-utilidades-sapos": return "sapOS Utilities";
            case "mac-registro-instalador": return "Install sapOS";
            case "mac-disk-utility": return "Disk Utility";
            case "gnome-terminal-server": case "xfce4-terminal": case "kitty": case "x-terminal-emulator": return "Terminal";
        }
        var a = w.get_application ();
        string n = a != null ? a.get_name () : w.get_name ();
        // Wnck da a veces el nombre del binario («fynder»): entonces, el Name= de su .desktop («Fynder»), como el
        // nombre de la app en la Mac.
        if (n == null || n == "" || n == clase) n = nombre_del_desktop (clase) ?? n;
        return n != null && n != "" ? n : clase;
    }

    string? nombre_del_desktop (string clase) {
        if (clase == "") return null;
        foreach (var d in Environment.get_system_data_dirs ()) {
            var k = new KeyFile ();
            try {
                k.load_from_file (Path.build_filename (d, "applications", clase + ".desktop"), KeyFileFlags.NONE);
                return k.get_string ("Desktop Entry", "Name");
            } catch (Error e) {}
        }
        return null;
    }

    bool es_del_instalador (Wnck.Window? w) {
        if (w == null) return false;
        string clase = (w.get_class_instance_name () ?? w.get_class_group_name () ?? "").down ();
        return clase == "calamares" || clase == "mac-utilidades-sapos" || clase == "mac-registro-instalador";
    }

    void lanzar (string[] cmd) {
        try {
            Process.spawn_async (null, cmd, null, SpawnFlags.SEARCH_PATH, null, null);
        } catch (SpawnError e) {
            warning ("%s: %s", cmd[0], e.message);
        }
    }

    bool calamares_corriendo () {
        string salida;
        try {
            Process.spawn_command_line_sync ("pgrep -x calamares", out salida, null, null);
            return salida.strip () != "";
        } catch (SpawnError e) { return false; }
    }

    public class Ventana : Gtk.Window {
        Gtk.MenuBar barra;
        bool escritorio;
        Wnck.Screen pantalla;
        Wnck.Window? frente = null;
        Menu1? servicio = null;
        uint version = 0;
        Gtk.Image manzana;
        Teclas teclas;
        MenuFynder? menu_fynder = null;      // los menús del Finder con el escritorio al frente (escritorio_fynder.vala)
        public Cambiador? cambiador = null;   // ⌘Tab (cambiador.vala), solo en el escritorio
        HashTable<string, Gtk.Menu> menus = new HashTable<string, Gtk.Menu> (str_hash, str_equal);
        // La ventana de la que se piden los menús: la del frente o, sin ninguna (recién entrada la sesión), la del
        // escritorio de Fynder, como el Finder de la Mac (lo mismo que globalmenu@macos en Cinnamon).
        ulong xid_menus = 0;
        // Cuántas veces se ha armado la barra: armar () puede venir dos veces seguidas (la ventana del frente y
        // BarraCambio) y los menús del servicio llegan después; solo los pone el último armado (si no, salían dobles).
        uint armado = 0;
        // La entrada a la sesión (--escritorio): la barra sale cuando ya tiene el menú completo, bajando desde arriba
        // (José, 12-11-2026: nunca «Fynder» sin sus menús). Tope de 150 s: nunca se queda sin barra.
        Gdk.Rectangle geo;
        Gdk.Pixbuf? franja = null;   // el fondo de pantalla debajo de la barra (fondo.vala)
        public Derecha? derecha = null;
        bool entro = false;
        double bajada = 1.0;   // 0 = arriba, fuera de la pantalla; 1 = en su sitio
        uint tope = 0;

        public Ventana (bool escritorio) {
            Object (type: Gtk.WindowType.TOPLEVEL);
            this.escritorio = escritorio;
            type_hint = Gdk.WindowTypeHint.DOCK;
            decorated = false;
            skip_taskbar_hint = true;
            skip_pager_hint = true;
            stick ();
            set_keep_above (true);
            get_style_context ().add_class ("mac-barra");

            var css = new Gtk.CssProvider ();
            try { css.load_from_data (CSS); } catch (Error e) {}
            Gtk.StyleContext.add_provider_for_screen (get_screen (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

            barra = new Gtk.MenuBar ();
            if (escritorio) {
                // En el escritorio: la barra de Monterey, con el fondo de pantalla debajo (fondo.vala) y la derecha
                // (estado.vala: la batería, el sonido, Bluetooth, Wi-Fi, el usuario, Spotlyte, Control Center y la hora).
                get_style_context ().add_class ("monterey");
                // El tema puede llegar después que la barra (xfsettingsd lo pone cuando ya arrancó): con la clase
                // puesta una sola vez al empezar, la barra quedaba oscura con el texto negro (José, 15-11).
                poner_oscura ();
                var ajustes = Gtk.Settings.get_default ();
                ajustes.notify["gtk-theme-name"].connect (poner_oscura);
                ajustes.notify["gtk-application-prefer-dark-theme"].connect (poner_oscura);
                app_paintable = true;
                var fila = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
                fila.pack_start (barra, true, true, 0);
                derecha = new Derecha (this);
                fila.pack_end (derecha, false, false, 0);
                add (fila);
            } else {
                add (barra);
            }
            manzana = new Gtk.Image.from_pixbuf (icono_manzana ());

            var g = get_display ().get_primary_monitor ()?.get_geometry () ?? Gdk.Rectangle () { width = 1280, height = 800 };
            geo = g;
            if (escritorio) {
                franja = franja_del_fondo (g.width, g.height, ALTO);
                // Cuando cambia el fondo de pantalla, la barra cambia con él.
                if (SettingsSchemaSource.get_default ().lookup ("org.cinnamon.desktop.background", true) != null) {
                    var ajustes_fondo = new Settings ("org.cinnamon.desktop.background");
                    ajustes_fondo.changed["picture-uri"].connect (() => { franja = franja_del_fondo (geo.width, geo.height, ALTO); queue_draw (); });
                    ajustes_fondo.set_data ("ventana", this);
                    this.set_data ("ajustes-fondo", ajustes_fondo);
                }
            }
            move (g.x, g.y);
            set_size_request (g.width, ALTO);
            realize.connect (() => reservar (g));

            Bus.get_proxy.begin<Menu1> (BusType.SESSION, "org.mintmacos.Menu1", "/org/mintmacos/Menu1", 0, null, (o, r) => {
                try {
                    servicio = Bus.get_proxy.end<Menu1> (r);
                    servicio.barra_cambio.connect ((xid) => { if (xid_menus == xid) armar (); });
                    servicio.arbol_cambio.connect ((xid, id) => {
                        var m = menus[id];
                        if (xid_menus == xid && m != null) llenar_menu.begin (xid, id, m);
                    });
                } catch (Error e) { servicio = null; }
            });

            pantalla = Wnck.Screen.get_default ();
            pantalla.force_update ();
            pantalla.active_window_changed.connect (() => cambio_de_frente ());
            // El escritorio de Fynder puede abrir después que la barra: entonces se piden sus menús.
            pantalla.window_opened.connect ((w) => {
                var c = w.get_class_instance_name ();
                if (escritorio && frente == null && c != null && c.down () == "nemo-desktop") armar ();
            });
            if (escritorio) cambiador = new Cambiador (pantalla);
            if (escritorio) {
                menu_fynder = new MenuFynder ();
                menu_fynder.cambio.connect (() => { if (frente == null) armar (); });
            }
            teclas = new Teclas (this, escritorio);
            cambio_de_frente ();
            if (!escritorio) { show_all (); return; }
            // En el escritorio la barra espera su menú; el espacio de arriba se reserva desde ya, para que nada se
            // acomode debajo y salte después.
            realize ();
            tope = Timeout.add_seconds (150, () => { tope = 0; entrar (); return Source.REMOVE; });
            // En Xfce el escritorio es xfdesktop y los menús del Finder llegan por D-Bus del daemon de Fynder (a ~+4 s de
            // la sesión): la barra los espera para entrar completa, con la manzana, Fynder y sus menús y los íconos de la
            // derecha (José, 16-11-2026: «debe llegar con la manzana y Fynder, la hora, wifi…, y deslizarse de arriba
            // abajo»). Antes buscaba el escritorio de Cinnamon (nemo-desktop), no lo hallaba y entraba a los 2 s, sin
            // menús. Tope: 6 s desde que arranca la barra, para que nunca se quede sin barra si Fynder no llega.
            Timeout.add_seconds (6, () => { entrar (); return Source.REMOVE; });
        }

        public override bool draw (Cairo.Context c) {
            if (!escritorio) return base.draw (c);
            if (bajada >= 1.0) {
                pintar_fondo_barra (c, franja, get_allocated_width (), get_allocated_height ());
                return base.draw (c);
            }
            // Bajando: el fondo de pantalla queda quieto y lo que baja es la barra (el velo, los menús y la derecha).
            pintar_fondo_barra (c, franja, get_allocated_width (), get_allocated_height (), false);
            c.save ();
            c.translate (0, -ALTO * (1.0 - bajada));
            pintar_velo_barra (c, get_allocated_width (), get_allocated_height ());
            var r = base.draw (c);
            c.restore ();
            return r;
        }

        /* La entrada: la barra baja desde arriba en 0,4 s y avisa al Dock con $XDG_RUNTIME_DIR/mint-macos-entrada, el
           mismo marcador que escribe entrada@macos en Cinnamon. La ventana se enseña ya en su sitio y lo que baja es su
           dibujo (draw, con el reloj de cuadros): antes se movía la ventana desde y=-24 subiendo la opacidad, pero
           xfwm4 deja quieta una ventana DOCK con strut, así que solo se veía el fundido, con la franja del fondo
           descuadrada encima del fondo real, y al final la barra de golpe (José, 16-11-2026: «sale transparente… la
           imagen está distorsionada donde sale la barra, y luego aparece de golpe»). */
        void entrar () {
            if (entro) return;
            entro = true;
            if (tope != 0) { Source.remove (tope); tope = 0; }
            bajada = 0.0;
            move (geo.x, geo.y);
            show_all ();
            int64 t0 = -1, antes = -1;
            // Con la bajada se apunta cada cuadro (ms desde el primero y el salto con el anterior) en
            // $XDG_RUNTIME_DIR/mac-barra-bajada.log, para medir los tirones como el Genie (José, 16-11-2026: «bajó pero
            // con saltos»). Es poco: unos 25 renglones por entrada.
            var cuadros = new StringBuilder ();
            add_tick_callback ((w, reloj) => {
                int64 ahora = reloj.get_frame_time ();
                if (t0 < 0) t0 = ahora;
                double f = double.min (1.0, (ahora - t0) / 400000.0);
                bajada = 1 - (1 - f) * (1 - f);   // EASE_OUT_QUAD, como la de Cinnamon
                cuadros.append_printf ("%lld %lld %.3f\n", (ahora - t0) / 1000, antes < 0 ? 0 : (ahora - antes) / 1000, bajada);
                antes = ahora;
                queue_draw ();
                if (f < 1.0) return Source.CONTINUE;
                try {
                    FileUtils.set_contents (Path.build_filename (Environment.get_user_runtime_dir (), "mac-barra-bajada.log"), cuadros.str);
                } catch (Error e) {}
                return Source.REMOVE;
            });
            var sesion = Environment.get_variable ("XDG_SESSION_ID") ?? "sin-sesion";
            try {
                FileUtils.set_contents (Path.build_filename (Environment.get_user_runtime_dir (), "mint-macos-entrada"), sesion);
            } catch (Error e) {}
        }

        /* La ventana del escritorio de Fynder (la que pinta los íconos sobre el fondo). */
        Wnck.Window? escritorio_de_fynder () {
            foreach (var w in pantalla.get_windows ()) {
                var c = w.get_class_instance_name ();
                if (c != null && c.down () == "nemo-desktop") return w;
            }
            return null;
        }

        /* Los 22 px de arriba son de la barra: _NET_WM_STRUT_PARTIAL, para que nadie se maximice debajo. */
        void reservar (Gdk.Rectangle g) {
            var w = get_window ();
            if (w == null) return;
            long[] strut = { 0, 0, g.y + ALTO, 0, 0, 0, 0, 0, g.x, g.x + g.width - 1, 0, 0 };
            Gdk.property_change (w, Gdk.Atom.intern ("_NET_WM_STRUT_PARTIAL", false), Gdk.Atom.intern ("CARDINAL", false),
                                 32, Gdk.PropMode.REPLACE, (uint8[]) strut, 12);
        }

        /* La manzana del menú Apple. Ningún dibujo va en el repo ni en un .deb (es de Apple): se busca, en orden,
           (1) /usr/local/share/mint-macos/manzana/, la que trae la imagen personal de los recursos de la Mac
               (MINT_MACOS_RECURSOS, install-sapos/imagen/en-chroot.sh);
           (2) ~/.local/share/constanza/manzana/, la que saca tema/manzana/desde-fuente.py de la fuente de la Mac;
           (3) /usr/share/sapos-instalador/manzana.png, la del vivo (en la pública, el logo de sapOS);
           (4) /usr/local/share/mint-macos/logo-sapos.png, el logo de sapOS del paquete (a color);
           y si no hay ninguna, el ícono del tema. Viene blanca: con la barra clara se pinta de negro. */
        static Gdk.Pixbuf? icono_manzana () {
            var casa = Path.build_filename (Environment.get_home_dir (), ".local/share/constanza/manzana");
            string[] rutas = {
                "/usr/local/share/mint-macos/manzana/apple-menu.svg", "/usr/local/share/mint-macos/manzana/apple-menu@2x.png",
                "/usr/local/share/mint-macos/manzana/apple-menu.png",
                Path.build_filename (casa, "apple-menu.svg"), Path.build_filename (casa, "apple-menu@2x.png"),
                Path.build_filename (casa, "apple-menu.png"), Path.build_filename (DIR, "manzana.png"),
                "/usr/local/share/mint-macos/logo-sapos.png"   // el logo de sapOS (tema/logo, mint-macos-escritorio)
            };
            foreach (var p in rutas) {
                if (!FileUtils.test (p, FileTest.EXISTS)) continue;
                try {
                    var pb = new Gdk.Pixbuf.from_file_at_scale (p, -1, 16, true);
                    return oscuro () || p.has_prefix (DIR) || p.has_suffix ("logo-sapos.png") ? pb : en_negro (pb);
                } catch (Error e) {}
            }
            try {
                return Gtk.IconTheme.get_default ().load_icon ("start-here-symbolic", 14, Gtk.IconLookupFlags.FORCE_SIZE);
            } catch (Error e) { return null; }
        }

        /* La misma figura en negro (para la barra clara): se deja el alfa y se apagan los colores. */
        static Gdk.Pixbuf en_negro (Gdk.Pixbuf pb) {
            var c = pb.add_alpha (false, 0, 0, 0);
            unowned uint8[] px = c.get_pixels_with_length ();
            for (int y = 0; y < c.height; y++)
                for (int x = 0; x < c.width; x++) {
                    var k = y * c.rowstride + x * 4;
                    px[k] = 0; px[k + 1] = 0; px[k + 2] = 0;
                }
            return c;
        }

        void cambio_de_frente () {
            var w = pantalla.get_active_window ();
            // La barra, el fondo y el escritorio no cambian la app del frente (lo mismo que hace globalmenu@macos).
            if (w != null) {
                var t = w.get_window_type ();
                if (t == Wnck.WindowType.DOCK) return;
                // Las ventanas de sistema (Log Out, Restart, Shut Down, Force Quit, el bloqueo, Gatekeeper…) son de
                // loginwindow en la Mac: la barra se queda con la app que estaba al frente (José, 15-11).
                if (es_de_sistema (w)) return;
                // Clic en el escritorio: el Finder pasa al frente, con sus menús (como en la Mac).
                if (t == Wnck.WindowType.DESKTOP) {
                    if (escritorio && frente != null) { frente = null; teclas.instalador = false; armar (); }
                    return;
                }
                if (w.get_pid () == Posix.getpid ()) return;
            }
            frente = w;
            teclas.instalador = es_del_instalador (w);
            // Launchpad tapa la pantalla entera, la barra incluida, como en la Mac (José, 15-11: «launchpad deja el menubar
            // visible»): mientras está al frente, la barra se esconde.
            if (escritorio) {
                string clase = w != null ? (w.get_class_instance_name () ?? w.get_class_group_name () ?? "").down () : "";
                if (clase.has_prefix ("mac-launchpad") || clase == "launchpad") { hide (); return; }
                // Antes de su entrada la barra no se enseña: salía vacía y de golpe al cambiar la ventana del frente,
                // y después bajaba otra vez (José, 16-11-2026: «La barra aparece vacía»).
                if (!visible && entro) show ();
            }
            armar ();
        }

        /* La barra entera: Apple, el nombre de la app y sus menús. */
        public static bool es_de_sistema (Wnck.Window w) {
            string c = (w.get_class_instance_name () ?? w.get_class_group_name () ?? "").down ();
            // About This Mac (mac-acerca) también: en Monterey, con esa ventana al frente la barra sigue con la app de
            // antes (en la iMac, «Finder» con sus menús; José, 16-11-2026: salía «mac-acerca»).
            foreach (var p in new string[] { "mac-sesion", "mac-bloqueo", "mac-forcequit", "mac-gatekeeper", "mac-ventanas", "mac-acerca" })
                if (c.has_prefix (p)) return true;
            return false;
        }

        /* La clase «oscura» según el tema de ahora, y la barra repintada (el velo del fondo y la derecha). */
        void poner_oscura () {
            if (oscuro ()) get_style_context ().add_class ("oscura"); else get_style_context ().remove_class ("oscura");
            queue_draw ();
            if (derecha != null) derecha.queue_draw ();
            if (manzana != null) manzana.set_from_pixbuf (icono_manzana ());   // negra en claro, tal cual en oscuro
        }

        /* Los menús de la ventana anterior se quedan hasta que llegan los de la nueva (o 400 ms): antes se borraban al
           cambiar de ventana y la barra se quedaba vacía un momento (José, 15-11). */
        GenericArray<Gtk.Widget> viejos = new GenericArray<Gtk.Widget> ();
        uint espera_viejos = 0;

        void quitar_viejos () {
            if (espera_viejos != 0) { Source.remove (espera_viejos); espera_viejos = 0; }
            for (int i = 0; i < viejos.length; i++) viejos[i].destroy ();
            viejos = new GenericArray<Gtk.Widget> ();
            barra.show_all ();
        }

        void armar () {
            quitar_viejos ();
            foreach (var h in barra.get_children ()) viejos.add (h);
            menus.remove_all ();
            armado++;

            var apple = new Gtk.MenuItem ();
            apple.get_style_context ().add_class ("mac-apple");
            apple.add (new Gtk.Image.from_pixbuf (manzana.pixbuf));
            apple.submenu = escritorio ? menu_apple () : menu_apple_instalador ();
            barra.append (apple);

            string nombre = frente != null ? nombre_app (frente) : (escritorio ? "Fynder" : "sapOS Utilities");
            var app = new Gtk.MenuItem.with_label (nombre);
            app.get_style_context ().add_class ("mac-app");
            barra.append (app);

            // Sin ventana al frente, en el escritorio: los menús del Finder que publica fynder-thunar sin ventana.
            var fynder = (frente == null && escritorio) ? escritorio_de_fynder () : null;
            if (frente == null && escritorio && menu_fynder != null && menu_fynder.hay ()) {
                xid_menus = 0;
                var tops = menu_fynder.arriba ();
                var m_app = new MenuMac ();
                for (int i = 0; i < tops.length; i++) {
                    if (tops[i].de_app) { menu_fynder.llenar (m_app, tops[i].sub); continue; }
                    var m = new MenuMac ();
                    menu_fynder.llenar (m, tops[i].sub);
                    barra.append (titulo (tops[i].etiqueta, m));
                }
                // Lo de la Mac debajo del menú propio del Finder; el Finder no tiene Quit.
                if (m_app.get_children ().length () > 0) m_app.append (new Gtk.SeparatorMenuItem ());
                m_app.append (item ("Services", "▸", null, false));
                m_app.append (new Gtk.SeparatorMenuItem ());
                m_app.append (item ("Hide Fynder", "⌘H", null, false));
                m_app.append (item ("Hide Others", "⌥⌘H", () => ocultar_otras ()));
                m_app.append (item ("Show All", null, () => mostrar_todas ()));
                app.submenu = m_app;
                // Con los menús del Finder ya está la barra completa: entra, y con ella el Dock (antes esperaba 3 s y el
                // Dock salía 7 s después del escritorio; José, 15-11).
                if (tops.length >= 2) Idle.add (() => { entrar (); return Source.REMOVE; });
            } else if (fynder != null) {
                app.submenu = menu_app_generico (nombre, (uint) fynder.get_xid ());
                xid_menus = fynder.get_xid ();
                menus_del_servicio.begin (xid_menus, app);
            } else if (frente == null && escritorio) {
                // Todavía no hay escritorio de Fynder: solo Apple y «Fynder» (la barra aún no ha entrado).
                xid_menus = 0;
                app.submenu = menu_app_generico (nombre);
            } else if (frente == null || es_del_instalador (frente)) {
                xid_menus = 0;
                app.submenu = menu_app_instalador (nombre);
                barra.append (titulo ("Edit", menu_editar ()));
                barra.append (titulo ("Utilities", menu_utilidades ()));
                barra.append (titulo ("Window", menu_ventana ()));
            } else {
                app.submenu = menu_app_generico (nombre, (uint) frente.get_xid ());
                xid_menus = frente.get_xid ();
                menus_del_servicio.begin (xid_menus, app);
            }
            if (xid_menus == 0) { quitar_viejos (); return; }
            // Lo nuevo se arma escondido detrás de lo viejo; si el servicio tarda, se cambia igual.
            for (int i = 0; i < viejos.length; i++) viejos[i].show_all ();
            espera_viejos = Timeout.add (400, () => { espera_viejos = 0; quitar_viejos (); return Source.REMOVE; });
        }

        static Gtk.MenuItem titulo (string t, Gtk.Menu m) {
            var i = new Gtk.MenuItem.with_label (t);
            i.submenu = m;
            return i;
        }

        /* Un ítem con su atajo a la derecha, en la forma de la Mac («⌘L»). */
        public static Gtk.MenuItem item_publico (string texto, string? atajo, owned Func0? hacer, bool activo = true) {
            return item (texto, atajo, (owned) hacer, activo);
        }

        static Gtk.MenuItem item (string texto, string? atajo, owned Func0? hacer, bool activo = true) {
            var i = new Gtk.MenuItem ();
            var b = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 24);
            var l = new Gtk.Label (texto);
            l.xalign = 0;
            b.pack_start (l, true, true, 0);
            if (atajo != null) {
                var a = new Gtk.Label (atajo);
                a.get_style_context ().add_class ("dim-label");
                a.get_style_context ().add_class ("mac-atajo");
                b.pack_end (a, false, false, 0);
            }
            i.add (b);
            i.sensitive = activo && hacer != null;
            if (hacer != null) i.activate.connect (() => hacer ());
            return i;
        }

        public delegate void Func0 ();

        Gtk.Menu menu_apple_instalador () {
            var m = new MenuMac ();
            m.append (item ("Startup Disk…", null, () => lanzar ({ "mac-preferencias", "com.apple.preference.startupdisk" })));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Restart", null, () => apagar ("reboot")));
            m.append (item ("Shut Down", null, () => apagar ("poweroff")));
            return m;
        }

        /* El de applets/applemenu@macos (sin Recent Items, que en Xfce no tiene de dónde salir). */
        /* Recent Items: «Documents» con los últimos 10 de GTK (RecentManager), y Clear Menu. Las apps y los servidores
           recientes de la Mac no tienen fuente en Linux todavía: no se inventan. */
        Gtk.Menu menu_recientes () {
            var m = new MenuMac ();
            var rm = Gtk.RecentManager.get_default ();
            var lista = rm.get_items ();
            lista.sort ((a, b) => (int) (b.get_modified () - a.get_modified ()));
            m.append (item ("Documents", null, null, false));
            int n = 0;
            foreach (var r in lista) {
                if (n >= 10 || !r.exists ()) continue;
                string uri = r.get_uri ();
                m.append (item (r.get_display_name (), null, () => lanzar ({ "xdg-open", uri })));
                n++;
            }
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Clear Menu", null, () => { try { rm.purge_items (); } catch (Error e) {} }, n > 0));
            return m;
        }

        Gtk.Menu menu_apple () {
            var m = new MenuMac ();
            m.append (item ("About This Mac", null, () => lanzar ({ "mac-acerca" })));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("System Preferences…", null, () => lanzar ({ "mac-preferencias" })));
            m.append (item ("App Store…", null, () => lanzar ({ "mac-tienda" })));
            m.append (new Gtk.SeparatorMenuItem ());
            // Recent Items ▸, como en Monterey (02-barra-menu-apple-abierto): los documentos recientes de GTK y Clear Menu.
            var recientes = new Gtk.MenuItem.with_label ("Recent Items");
            recientes.submenu = menu_recientes ();
            m.append (recientes);
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Force Quit…", "⌥⌘⎋", () => lanzar ({ "mac-forcequit" })));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Sleep", null, () => lanzar ({ "systemctl", "suspend" })));
            m.append (item ("Restart…", null, () => lanzar ({ "mac-sesion", "--mode", "restart" })));
            m.append (item ("Shut Down…", null, () => lanzar ({ "mac-sesion", "--mode", "shutdown" })));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Lock Screen", "⌃⌘Q", () => lanzar ({ "loginctl", "lock-session" })));
            string nombre = Environment.get_real_name ();
            if (nombre == null || nombre == "Unknown") nombre = Environment.get_user_name ();
            // mac-sesion no conoce «logout» (es «logoff»): Log Out salía con error y no hacía nada (José, 15-11).
            m.append (item ("Log Out %s…".printf (nombre), "⇧⌘Q", () => lanzar ({ "mac-sesion", "--mode", "logoff" })));
            return m;
        }

        /* Restart y Shut Down del instalador: sin diálogo (como Recovery), salvo si Calamares está abierto. */
        void apagar (string que) {
            if (calamares_corriendo ()) {
                var a = new Gtk.MessageDialog (null, Gtk.DialogFlags.MODAL, Gtk.MessageType.WARNING, Gtk.ButtonsType.NONE,
                    que == "reboot" ? "Are you sure you want to restart your computer now?" : "Are you sure you want to shut down your computer now?");
                a.secondary_text = "The installation of sapOS isn’t finished.";
                a.add_button ("Cancel", Gtk.ResponseType.CANCEL);
                a.add_button (que == "reboot" ? "Restart" : "Shut Down", Gtk.ResponseType.ACCEPT);
                int r = a.run ();
                a.destroy ();
                if (r != Gtk.ResponseType.ACCEPT) return;
            }
            lanzar ({ "systemctl", que });
        }

        Gtk.Menu menu_app_instalador (string nombre) {
            var m = new MenuMac ();
            m.append (item ("About %s".printf (nombre), null, () => acerca ()));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Quit %s".printf (nombre), "⌘Q", () => cerrar_frente ()));
            return m;
        }

        /* El menú de la app como en la Mac y en el applet de Cinnamon (appmenu@macos): About <App>, Preferences… (solo
           si la app lo tiene), Services (apagado: Linux no tiene), Hide <App>, Hide Others, Show All y Quit <App>. Si la
           app trae su menú propio (x-constanza-app-menu: About, Preferences…, Empty Trash…), va ese en lugar de About y
           Preferences. El Finder no tiene Quit (José, 15-11: salía solo «Quit Fynder»). */
        Gtk.Menu menu_app_generico (string nombre, uint xid = 0, HashTable<string, Variant>[]? propio = null) {
            var m = new MenuMac ();
            if (propio != null && propio.length > 0) {
                llenar (m, xid, propio);
            } else {
                m.append (item ("About %s".printf (nombre), null, () => acerca_de_app.begin (xid, nombre)));
                var sep_prefs = new Gtk.SeparatorMenuItem ();
                var prefs = item ("Preferences…", "⌘,", () => {});
                m.append (sep_prefs);
                m.append (prefs);
                sep_prefs.no_show_all = prefs.no_show_all = true;
                if (xid != 0) buscar_prefs.begin (xid, m, sep_prefs, prefs);
            }
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Services", "▸", null, false));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Hide %s".printf (nombre), "⌘H", () => ocultar_app (), frente != null));
            m.append (item ("Hide Others", "⌥⌘H", () => ocultar_otras ()));
            m.append (item ("Show All", null, () => mostrar_todas ()));
            if (nombre != "Fynder" && nombre != "Finder") {
                m.append (new Gtk.SeparatorMenuItem ());
                m.append (item ("Quit %s".printf (nombre), "⌘Q", () => cerrar_frente ()));
            }
            return m;
        }

        /* Activar un ítem del servicio. Los menús se llenan antes de abrirse y la app puede cambiarlos después (Back y
           Forward se prenden al navegar en System Preferences): la versión guardada queda vieja, Menu1 contesta Vencido y
           no pasaba nada (José, 15-11: «el menú View de System Preferences no funciona»). Con Vencido se pide la versión
           de ahora y se activa el mismo ítem. */
        async void activar_item (uint xid, uint version, string id) {
            if (servicio == null) return;
            try {
                yield servicio.activar (xid, version, id);
            } catch (Error e) {
                if (!(e.message.contains ("Vencido") || (e is DBusError && DBusError.get_remote_error (e) == "org.mintmacos.Menu1.Error.Vencido"))) {
                    warning ("Activar %s: %s", id, e.message);
                    return;
                }
                try {
                    uint v; HashTable<string, Variant>[] arriba;
                    yield servicio.barra (xid, out v, out arriba);
                    yield servicio.activar (xid, v, id);
                } catch (Error e2) { warning ("Activar %s otra vez: %s", id, e2.message); }
            }
        }

        /* El ítem del menú de la app (por Menu1.Buscar) cuya etiqueta empieza con alguno de los textos. */
        async HashTable<string, Variant>? buscar_item (uint xid, string[] textos) {
            if (servicio == null || xid == 0) return null;
            foreach (var texto in textos) {
                try {
                    foreach (var it in yield servicio.buscar (xid, texto)) {
                        if (cadena (it, "etiqueta").down ().has_prefix (texto.down ()) && booleano (it, "activo", true)) return it;
                    }
                } catch (Error e) {}
            }
            return null;
        }

        /* Preferences… solo si la app lo publica en su menú; mientras se pregunta, no se ve. */
        async void buscar_prefs (uint xid, Gtk.Menu m, Gtk.Widget sep, Gtk.MenuItem prefs) {
            var it = yield buscar_item (xid, { "Preferences", "Settings" });
            if (it == null) return;
            uint v = it.lookup ("version").get_uint32 ();
            string id = cadena (it, "id");
            prefs.activate.connect (() => { activar_item.begin (xid, v, id); });
            sep.no_show_all = prefs.no_show_all = false;
            sep.show_all ();
            prefs.show_all ();
        }

        /* About <App>: el About de la propia app si lo tiene en su menú; si no, uno con su nombre y su ícono. */
        async void acerca_de_app (uint xid, string nombre) {
            var it = yield buscar_item (xid, { "About" });
            if (it != null) {
                try { yield servicio.activar (xid, it.lookup ("version").get_uint32 (), cadena (it, "id")); return; } catch (Error e) {}
            }
            var d = new Gtk.AboutDialog ();
            d.program_name = nombre;
            if (frente != null && frente.get_icon () != null) d.logo = frente.get_icon ();
            d.response.connect (() => d.destroy ());
            d.present ();
        }

        /* Hide, Hide Others y Show All: las ventanas normales se minimizan o se restauran, como en el applet de Cinnamon. */
        bool normal (Wnck.Window w) {
            var t = w.get_window_type ();
            return (t == Wnck.WindowType.NORMAL || t == Wnck.WindowType.DIALOG) && !w.is_skip_tasklist ();
        }

        void ocultar_app () {
            if (frente == null) return;
            var a = frente.get_application ();
            if (a == null) { frente.minimize (); return; }
            foreach (unowned Wnck.Window w in a.get_windows ()) if (normal (w)) w.minimize ();
        }

        void ocultar_otras () {
            var a = frente != null ? frente.get_application () : null;
            foreach (unowned Wnck.Window w in pantalla.get_windows ()) {
                if (normal (w) && (a == null || w.get_application () != a)) w.minimize ();
            }
        }

        void mostrar_todas () {
            foreach (unowned Wnck.Window w in pantalla.get_windows ()) if (normal (w) && w.is_minimized ()) w.unminimize (Gtk.get_current_event_time ());
        }

        void acerca () {
            var d = new Gtk.AboutDialog ();
            d.program_name = "sapOS";
            string v = "";
            try {
                string os;
                FileUtils.get_contents ("/etc/os-release", out os);
                foreach (var l in os.split ("\n")) if (l.has_prefix ("VERSION=")) v = l.substring (8).replace ("\"", "");
            } catch (Error e) {}
            d.version = v;
            d.comments = "Linux Mint with mint-macos";
            d.license_type = Gtk.License.GPL_3_0;
            d.run ();
            d.destroy ();
        }

        Gtk.Menu menu_editar () {
            var m = new MenuMac ();
            m.append (item ("Cut", "⌘X", () => tecla ("ctrl+x")));
            m.append (item ("Copy", "⌘C", () => tecla ("ctrl+c")));
            m.append (item ("Paste", "⌘V", () => tecla ("ctrl+v")));
            m.append (item ("Select All", "⌘A", () => tecla ("ctrl+a")));
            return m;
        }

        /* Edit en el instalador: la tecla a la ventana del frente (con keyd, ⌘C ya es Ctrl+C). */
        void tecla (string k) {
            Timeout.add (120, () => { lanzar ({ "xdotool", "key", "--clearmodifiers", k }); return Source.REMOVE; });
        }

        Gtk.Menu menu_utilidades () {
            var m = new MenuMac ();
            m.append (item ("Startup Disk", null, () => lanzar ({ "mac-preferencias", "com.apple.preference.startupdisk" })));
            m.append (item ("Disk Utility", null, () => lanzar ({ "mac-disk-utility" })));
            m.append (item ("Terminal", null, () => lanzar ({ "x-terminal-emulator" })));
            return m;
        }

        Gtk.Menu menu_ventana () {
            var m = new MenuMac ();
            m.append (item ("Minimize", "⌘M", () => { if (frente != null) frente.minimize (); }, frente != null));
            m.append (item ("Zoom", "⌃⌥⌘Z", () => {
                if (frente == null) return;
                if (frente.is_maximized ()) frente.unmaximize (); else frente.maximize ();
            }, frente != null));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Installer Log", "⌘L", () => registro ()));
            m.append (new Gtk.SeparatorMenuItem ());
            m.append (item ("Bring All to Front", null, () => {
                if (frente == null) return;
                foreach (var w in frente.get_application ().get_windows ()) w.activate (Gtk.get_current_event_time ());
            }, frente != null));
            return m;
        }

        public void registro () { lanzar ({ "mac-registro-instalador" }); }

        public void cerrar_frente () {
            if (frente == null) return;
            var a = frente.get_application ();
            if (a == null) { frente.close (Gtk.get_current_event_time ()); return; }
            foreach (var w in a.get_windows ()) w.close (Gtk.get_current_event_time ());
        }

        public void minimizar_frente () { if (frente != null) frente.minimize (); }

        /* Las demás apps: los menús de Menu1. Cada menú de arriba se llena al abrirse (Abrir) y se suelta al
           cerrarse (Cerrar), como pide DBUS.md para las apps de DBusMenu. */
        async void menus_del_servicio (ulong xid, Gtk.MenuItem app) {
            if (servicio == null) return;
            uint mio = armado;
            try {
                HashTable<string, Variant>[] propio = yield servicio.menu_app ((uint) xid);
                if (mio != armado) return;
                if (propio.length > 0) {
                    app.submenu = menu_app_generico (app.label, (uint) xid, propio);
                    if (viejos.length == 0) app.show_all ();   // si no, sale al quitar los viejos
                }
            } catch (Error e) {}
            HashTable<string, Variant>[] arriba;
            try {
                yield servicio.barra ((uint) xid, out version, out arriba);
            } catch (Error e) { return; }
            if (xid_menus != xid || mio != armado) return;
            foreach (var t in arriba) {
                string id = cadena (t, "id");
                var i = new Gtk.MenuItem.with_label (cadena (t, "etiqueta"));
                i.sensitive = booleano (t, "activo", true);
                var m = new MenuMac ();
                i.submenu = m;
                menus[id] = m;
                barra.append (i);
                // Se llena antes de que se abra: un menú de GTK que cambia de tamaño ya abierto se dibuja mal
                // (pixman: «Invalid rectangle»). Abrir y Cerrar de una vez; si la app lo cambia, ArbolCambio.
                llenar_menu.begin ((uint) xid, id, m);
            }
            quitar_viejos ();
            if (escritorio && arriba.length >= 2) entrar ();
        }

        async void llenar_menu (uint xid, string id, Gtk.Menu m) {
            HashTable<string, Variant>[] items;
            uint v;
            try {
                yield servicio.abrir (xid, id, out v, out items);
                yield servicio.cerrar (xid, id);
            } catch (Error e) { return; }
            if (m.visible) return;   // abierto: se queda como está hasta que se cierre
            version = v;
            foreach (var h in m.get_children ()) h.destroy ();
            llenar (m, xid, items);
            m.show_all ();
        }

        void llenar (Gtk.Menu m, uint xid, HashTable<string, Variant>[] items) {
            foreach (var it in items) {
                string tipo = cadena (it, "tipo");
                if (booleano (it, "alterno", false)) continue;
                if (tipo == "separador") { m.append (new Gtk.SeparatorMenuItem ()); continue; }
                string id = cadena (it, "id");
                string etiqueta = cadena (it, "etiqueta");
                if (cadena (it, "marca") != "" && booleano (it, "marcado", false)) etiqueta = "✓ " + etiqueta;
                string? atajo = cadena (it, "atajo");
                Gtk.MenuItem i;
                if (tipo == "submenu") {
                    i = new Gtk.MenuItem.with_label (etiqueta);
                    var sub = new MenuMac ();
                    var hijos = it.lookup ("hijos");
                    if (hijos != null) llenar (sub, xid, hijos_de (hijos));
                    i.submenu = sub;
                } else {
                    // MenuApp llega antes que barra (): con la versión de la barra, que aún es la de la ventana anterior,
                    // Activar daba Vencido y About y Preferences de Fynder no hacían nada (15-11). Cada ítem trae la suya.
                    var vi = it.lookup ("version");
                    uint v = vi != null && vi.is_of_type (VariantType.UINT32) ? vi.get_uint32 () : version;
                    i = item (etiqueta, atajo != "" ? atajo : null, () => { activar_item.begin (xid, v, id); },
                              booleano (it, "activo", true));
                }
                i.sensitive = booleano (it, "activo", true);
                m.append (i);
            }
        }

        static HashTable<string, Variant>[] hijos_de (Variant v) {
            HashTable<string, Variant>[] r = {};
            foreach (var h in v) {
                var t = new HashTable<string, Variant> (str_hash, str_equal);
                var it = h.iterator ();
                string k; Variant val;
                while (it.next ("{sv}", out k, out val)) t.insert (k, val);
                r += t;
            }
            return r;
        }

        static string cadena (HashTable<string, Variant> t, string k) {
            var v = t.lookup (k);
            return v != null && v.is_of_type (VariantType.STRING) ? v.get_string () : "";
        }

        static bool booleano (HashTable<string, Variant> t, string k, bool si_no) {
            var v = t.lookup (k);
            return v != null && v.is_of_type (VariantType.BOOLEAN) ? v.get_boolean () : si_no;
        }
    }

    /* Los menús de la barra. Al elegir con el ratón, el ítem parpadea como en la Mac: se apaga y se vuelve a encender una
       vez (80 ms cada paso) y después se cierra el menú y corre la acción (José, 15-11: «el parpadeo al seleccionar»). */
    public class MenuMac : Gtk.Menu {
        bool parpadeando = false;

        public override bool button_release_event (Gdk.EventButton e) {
            if (parpadeando) return true;
            var it = get_selected_item () as Gtk.MenuItem;
            if (it == null || !it.sensitive || it.get_submenu () != null || it is Gtk.SeparatorMenuItem)
                return base.button_release_event (e);
            parpadeando = true;
            it.deselect ();
            Timeout.add (80, () => {
                it.select ();
                Timeout.add (80, () => { parpadeando = false; activate_item (it, true); return Source.REMOVE; });
                return Source.REMOVE;
            });
            return true;
        }
    }

    /* ⌘L, ⌘Q (Ctrl+L, Ctrl+Q con keyd) mientras el instalador está al frente, y ⌘M (Super+M) siempre: XGrabKey sobre
       la raíz, con y sin Bloq Num y Bloq Mayús. */
    public class Teclas : Object {
        unowned Ventana barra;
        bool _instalador = false;
        unowned X.Display? x = null;
        X.Window raiz;
        int kc_l; int kc_q; int kc_m;
        // Las teclas de volumen (en Xfce nadie las toma: en Cinnamon lo hacía su sesión). La Mac sube y baja de a 1/16.
        int kc_sube = 0; int kc_baja = 0; int kc_mudo = 0;
        int kc_tab = 0;   // ⌘Tab y ⇧⌘Tab: el cambiador de apps (cambiador.vala)
        const uint[] EXTRAS = { 0, X.KeyMask.LockMask, X.KeyMask.Mod2Mask, X.KeyMask.LockMask | X.KeyMask.Mod2Mask };

        public bool instalador {
            get { return _instalador; }
            set {
                if (value == _instalador) return;
                _instalador = value;
                tomar (kc_l, X.KeyMask.ControlMask, value);
                tomar (kc_q, X.KeyMask.ControlMask, value);
            }
        }

        public Teclas (Ventana barra, bool escritorio = false) {
            this.barra = barra;
            var d = Gdk.Display.get_default () as Gdk.X11.Display;
            if (d == null) return;
            x = d.get_xdisplay ();
            raiz = x.default_root_window ();
            kc_l = x.keysym_to_keycode (X.string_to_keysym ("l"));
            kc_q = x.keysym_to_keycode (X.string_to_keysym ("q"));
            kc_m = x.keysym_to_keycode (X.string_to_keysym ("m"));
            tomar (kc_m, X.KeyMask.Mod4Mask, true);
            if (escritorio) {
                kc_sube = x.keysym_to_keycode (X.string_to_keysym ("XF86AudioRaiseVolume"));
                kc_baja = x.keysym_to_keycode (X.string_to_keysym ("XF86AudioLowerVolume"));
                kc_mudo = x.keysym_to_keycode (X.string_to_keysym ("XF86AudioMute"));
                foreach (var kc in new int[] { kc_sube, kc_baja, kc_mudo }) if (kc != 0) tomar (kc, 0, true);
                kc_tab = x.keysym_to_keycode (X.string_to_keysym ("Tab"));
                tomar (kc_tab, X.KeyMask.Mod4Mask, true);
                tomar (kc_tab, X.KeyMask.Mod4Mask | X.KeyMask.ShiftMask, true);
            }
            Gdk.get_default_root_window ().add_filter (filtro);
        }

        void tomar (int kc, uint mods, bool si) {
            if (x == null) return;
            Gdk.error_trap_push ();
            foreach (var e in EXTRAS) {
                if (si) x.grab_key (kc, mods | e, raiz, false, X.GrabMode.Async, X.GrabMode.Async);
                else x.ungrab_key (kc, mods | e, raiz);
            }
            x.flush ();
            Gdk.error_trap_pop_ignored ();
        }

        Gdk.FilterReturn filtro (Gdk.XEvent xev, Gdk.Event ev) {
            X.Event* e = (X.Event*) xev;
            if (e->type != X.EventType.KeyPress) return Gdk.FilterReturn.CONTINUE;
            uint estado = e->xkey.state & (X.KeyMask.ControlMask | X.KeyMask.Mod4Mask | X.KeyMask.ShiftMask | X.KeyMask.Mod1Mask);
            int kc = (int) e->xkey.keycode;
            if (kc == kc_m && estado == X.KeyMask.Mod4Mask) { barra.minimizar_frente (); return Gdk.FilterReturn.REMOVE; }
            if (kc_tab != 0 && kc == kc_tab && barra.cambiador != null
                && (estado == X.KeyMask.Mod4Mask || estado == (X.KeyMask.Mod4Mask | X.KeyMask.ShiftMask))) {
                barra.cambiador.abrir ((estado & X.KeyMask.ShiftMask) != 0);
                return Gdk.FilterReturn.REMOVE;
            }
            if (barra.derecha != null && kc != 0 && estado == 0) {
                if (kc == kc_sube) { barra.derecha.sonido.paso (1); return Gdk.FilterReturn.REMOVE; }
                if (kc == kc_baja) { barra.derecha.sonido.paso (-1); return Gdk.FilterReturn.REMOVE; }
                if (kc == kc_mudo) { barra.derecha.sonido.paso (0); return Gdk.FilterReturn.REMOVE; }
            }
            if (_instalador && estado == X.KeyMask.ControlMask) {
                if (kc == kc_l) { barra.registro (); return Gdk.FilterReturn.REMOVE; }
                if (kc == kc_q) { barra.cerrar_frente (); return Gdk.FilterReturn.REMOVE; }
            }
            return Gdk.FilterReturn.CONTINUE;
        }
    }
}

int main (string[] args) {
    // appmenu-gtk-module (de la sesión) se lleva la barra de menús de cualquier ventana GTK para publicarla
    // por D-Bus: también la de esta barra, que se queda en 0×0. Aquí no se carga.
    var modulos = Environment.get_variable ("GTK_MODULES");
    if (modulos != null) {
        string[] quedan = {};
        foreach (var m in modulos.split (":")) if (m != "" && m != "appmenu-gtk-module") quedan += m;
        Environment.set_variable ("GTK_MODULES", string.joinv (":", quedan), true);
    }
    Environment.unset_variable ("UBUNTU_MENUPROXY");
    Gtk.init (ref args);
    Environment.set_prgname ("mac-barra-instalador");
    bool escritorio = false;
    foreach (var a in args) if (a == "--escritorio") escritorio = true;
    new Barra.Ventana (escritorio);
    Gtk.main ();
    return 0;
}
