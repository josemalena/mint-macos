/*
 * Los menús del Finder con el escritorio al frente (José, 15-11-2026: «Fynder debe cargarse desde el login y quedarse el
 * menú, pero sin ventanas»; «no está el menú completo de Fynder»). fynder-thunar publica su barra desde que arranca el
 * daemon, sin ventana: el GMenuModel en /org/xfce/Thunar/menus/menubar y las acciones (app.) en /org/xfce/Thunar, del
 * dueño de org.xfce.Thunar. Aquí se leen directo (Menu1 trabaja por ventana) y se arman con los menús de la barra
 * (MenuMac, con el parpadeo), los atajos de x-constanza-accel y el menú «Fynder» (x-constanza-app-menu) con lo de la Mac.
 */
namespace Barra {

    public class MenuFynder : Object {
        const string BUS = "org.xfce.Thunar";
        DBusMenuModel? modelo = null;
        DBusActionGroup? grupo = null;
        GenericArray<MenuModel> vivos = new GenericArray<MenuModel> ();
        uint aviso = 0;

        /* Hay menús cuando cambia el modelo (llega por partes): la barra los vuelve a pedir. */
        public signal void cambio ();

        public MenuFynder () {
            Bus.watch_name (BusType.SESSION, BUS, BusNameWatcherFlags.NONE, (con, nombre, dueno) => {
                modelo = DBusMenuModel.get (con, dueno, "/org/xfce/Thunar/menus/menubar");
                grupo = DBusActionGroup.get (con, dueno, "/org/xfce/Thunar");
                grupo.list_actions ();
                vivos = new GenericArray<MenuModel> ();
                modelo.items_changed.connect (al_cambiar);
                precargar (modelo, 0);
                al_cambiar (0, 0, 0);
            }, (con, nombre) => { modelo = null; grupo = null; al_cambiar (0, 0, 0); });
        }

        public bool hay () { return modelo != null && modelo.get_n_items () > 0; }

        void al_cambiar (int p, int r, int a) {
            if (modelo != null) precargar (modelo, 0);
            if (aviso != 0) Source.remove (aviso);
            aviso = Timeout.add (120, () => { aviso = 0; cambio (); return Source.REMOVE; });
        }

        /* GDBusMenuModel pide cada submenú cuando alguien lo mira: se recorren todos para que lleguen. */
        void precargar (MenuModel m, int prof) {
            if (prof > 5) return;
            for (int i = 0; i < m.get_n_items (); i++) {
                foreach (var enlace in new string[] { "submenu", "section" }) {
                    var sub = m.get_item_link (i, enlace);
                    if (sub == null) continue;
                    bool nuevo = true;
                    for (int k = 0; k < vivos.length; k++) if (vivos[k] == sub) { nuevo = false; break; }
                    if (nuevo) { vivos.add (sub); sub.items_changed.connect (al_cambiar); }
                    precargar (sub, prof + 1);
                }
            }
        }

        static string? texto (MenuModel m, int i, string clave) {
            var v = m.get_item_attribute_value (i, clave, VariantType.STRING);
            return v != null ? v.get_string () : null;
        }

        /* Los menús de arriba, con su submenú y si es el de la app (x-constanza-app-menu). */
        public class Arriba { public string etiqueta; public MenuModel sub; public bool de_app; }

        public GenericArray<Arriba> arriba () {
            var r = new GenericArray<Arriba> ();
            if (modelo != null) llenar_arriba (modelo, r);
            return r;
        }

        void llenar_arriba (MenuModel m, GenericArray<Arriba> r) {
            for (int i = 0; i < m.get_n_items (); i++) {
                var sec = m.get_item_link (i, "section");
                var sub = m.get_item_link (i, "submenu");
                if (sec != null && sub == null) { llenar_arriba (sec, r); continue; }
                if (sub == null) continue;
                var v = m.get_item_attribute_value (i, "x-constanza-app-menu", VariantType.BOOLEAN);
                var a = new Arriba ();
                a.etiqueta = (texto (m, i, "label") ?? "").replace ("_", "");
                a.sub = sub;
                a.de_app = v != null && v.get_boolean ();
                r.add (a);
            }
        }

        /* Un submenú del modelo en un menú de la barra: las secciones con su separador, los ítems con su atajo de la Mac,
           apagados si su acción lo está, y los submenús anidados. */
        public void llenar (Gtk.Menu menu, MenuModel m, int prof = 0) {
            bool hubo = false;
            for (int i = 0; i < m.get_n_items (); i++) {
                var sec = m.get_item_link (i, "section");
                var sub = m.get_item_link (i, "submenu");
                if (sec != null && sub == null) {
                    if (hubo && sec.get_n_items () > 0) menu.append (new Gtk.SeparatorMenuItem ());
                    int antes = (int) menu.get_children ().length ();
                    llenar (menu, sec, prof);
                    if (menu.get_children ().length () > antes) hubo = true;
                    continue;
                }
                var v_alt = m.get_item_attribute_value (i, "x-constanza-alternate", VariantType.BOOLEAN);
                if (v_alt != null && v_alt.get_boolean ()) continue;   // los alternos de ⌥ van en otra pasada
                var etiqueta = (texto (m, i, "label") ?? "").replace ("_", "");
                if (sub != null) {
                    var it = new Gtk.MenuItem.with_label (etiqueta);
                    var sm = new MenuMac ();
                    if (prof < 4) llenar (sm, sub, prof + 1);
                    it.submenu = sm;
                    menu.append (it);
                    hubo = true;
                    continue;
                }
                string accion = texto (m, i, "action") ?? "";
                var objetivo = m.get_item_attribute_value (i, "target", null);
                string nombre = accion.has_prefix ("app.") ? accion.substring (4) : accion;
                bool activo = grupo != null && nombre != "" && grupo.has_action (nombre) && grupo.get_action_enabled (nombre);
                var estado = activo ? grupo.get_action_state (nombre) : null;
                if (estado != null && estado.get_type_string () == "b" && objetivo == null && estado.get_boolean ()) etiqueta = "✓ " + etiqueta;
                else if (estado != null && objetivo != null && estado.equal (objetivo)) etiqueta = "✓ " + etiqueta;
                var it = Ventana.item_publico (etiqueta, texto (m, i, "x-constanza-accel"), () => {
                    if (grupo != null && nombre != "") grupo.activate_action (nombre, objetivo);
                }, activo);
                menu.append (it);
                hubo = true;
            }
        }
    }
}
