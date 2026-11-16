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
        uint reintento = 0;

        /* Hay menús cuando cambia el modelo (llega por partes): la barra los vuelve a pedir. */
        public signal void cambio ();

        public MenuFynder () {
            Bus.watch_name (BusType.SESSION, BUS, BusNameWatcherFlags.NONE, (con, nombre, dueno) => {
                pedir (con, dueno);
                // Fynder toma el nombre del bus un momento antes de publicar la barra: si la pide en ese hueco, el
                // modelo queda vacío y GDBusMenuModel no vuelve a preguntar (c43, 16-11-2026: la barra se quedaba con
                // «Fynder» solo). Se vuelve a pedir cada medio segundo, hasta 15 s, mientras siga vacío.
                if (reintento != 0) Source.remove (reintento);
                int veces = 0;
                reintento = Timeout.add (500, () => {
                    if (modelo != null && modelo.get_n_items () > 0 || ++veces > 30) { reintento = 0; return Source.REMOVE; }
                    pedir (con, dueno);
                    return Source.CONTINUE;
                });
            }, (con, nombre) => {
                if (reintento != 0) { Source.remove (reintento); reintento = 0; }
                modelo = null; grupo = null; al_cambiar (0, 0, 0);
            });
        }

        /* El modelo y las acciones de Fynder. Se suelta el modelo anterior antes de pedirlo: GDBusMenuModel guarda uno
           por (bus, nombre, ruta) y, vacío, no se vuelve a suscribir. */
        void pedir (DBusConnection con, string dueno) {
            if (modelo != null) modelo.items_changed.disconnect (al_cambiar);
            modelo = null;
            vivos = new GenericArray<MenuModel> ();
            modelo = DBusMenuModel.get (con, dueno, "/org/xfce/Thunar/menus/menubar");
            grupo = DBusActionGroup.get (con, dueno, "/org/xfce/Thunar");
            grupo.list_actions ();
            modelo.items_changed.connect (al_cambiar);
            precargar (modelo, 0);
            al_cambiar (0, 0, 0);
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
        public void llenar (Gtk.Menu menu, MenuModel m, int prof = 0, bool sin_colores = false) {
            bool hubo = false;
            for (int i = 0; i < m.get_n_items (); i++) {
                var sec = m.get_item_link (i, "section");
                var sub = m.get_item_link (i, "submenu");
                if (sec != null && sub == null) {
                    if (hubo && sec.get_n_items () > 0) menu.append (new Gtk.SeparatorMenuItem ());
                    int antes = (int) menu.get_children ().length ();
                    // La fila de etiquetas de Fynder (Dev, c220a0d59): los ítems con color en un renglón de círculos, y los
                    // demás de la sección («Tags…») debajo, sin línea en medio, como el Finder.
                    var v_fila = m.get_item_attribute_value (i, "x-sapos-fila-de-colores", VariantType.BOOLEAN);
                    if (v_fila != null && v_fila.get_boolean () && grupo != null) {
                        var fila = new FilaColores (sec, grupo);
                        int pos_fila = (int) menu.get_children ().length ();
                        if (fila.cuantos () > 0) menu.append (fila);
                        llenar (menu, sec, prof, true);
                        var hijos = menu.get_children ();
                        if (fila.cuantos () > 0 && hijos.length () > pos_fila + 1)
                            fila.debajo = hijos.nth_data (pos_fila + 1) as Gtk.MenuItem;
                    } else {
                        llenar (menu, sec, prof);
                    }
                    if (menu.get_children ().length () > antes) hubo = true;
                    continue;
                }
                if (sin_colores && m.get_item_attribute_value (i, "x-sapos-color", VariantType.STRING) != null) continue;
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

    /*
     * El renglón de círculos de colores de las etiquetas, como el Finder de Monterey (capturas de etiquetas del 16-11-2026,
     * etq-*-01-menu-*): círculos de 14 px cada 24 px, a la altura del texto; la marcada lleva ✓. El renglón no se resalta
     * (José, 16-11): bajo el puntero solo crece el círculo (20 px, el mismo color, sin borde) con «+» o «×», y el ítem de
     * debajo («Tags…») dice «Add “Red”» o «Remove “Blue”» en gris (#6B666D claro, #A6A1AF oscuro, medidos). Un clic activa app.fynder-etiqueta con el nombre (pone o quita).
     */
    public class FilaColores : Gtk.MenuItem {
        const int D = 14;
        const int D_ENCIMA = 20;
        const int PASO = 24;
        string[] nombres = {};
        string[] claros = {};
        string[] oscuros = {};
        bool[] marcadas = {};
        string[] acciones = {};
        Variant[] objetivos = {};
        ActionGroup grupo;
        Gtk.DrawingArea dibujo;
        int encima = -1;
        uint vigia = 0;
        public Gtk.MenuItem? debajo = null;
        string? texto_debajo = null;

        public FilaColores (MenuModel sec, ActionGroup grupo) {
            this.grupo = grupo;
            for (int i = 0; i < sec.get_n_items (); i++) {
                var c = sec.get_item_attribute_value (i, "x-sapos-color", VariantType.STRING);
                if (c == null) continue;
                var co = sec.get_item_attribute_value (i, "x-sapos-color-oscuro", VariantType.STRING);
                var l = sec.get_item_attribute_value (i, "label", VariantType.STRING);
                var a = sec.get_item_attribute_value (i, "action", VariantType.STRING);
                var m = sec.get_item_attribute_value (i, "x-sapos-marcada", VariantType.BOOLEAN);
                var o = sec.get_item_attribute_value (i, "target", null);
                nombres += l != null ? l.get_string () : "";
                claros += c.get_string ();
                oscuros += co != null ? co.get_string () : c.get_string ();
                marcadas += m != null && m.get_boolean ();
                acciones += a != null ? a.get_string () : "";
                objetivos += o;
            }
            dibujo = new Gtk.DrawingArea ();
            dibujo.set_size_request (int.max (1, nombres.length * PASO - (PASO - D) + (D_ENCIMA - D)), 24);
            dibujo.halign = Gtk.Align.START;
            dibujo.draw.connect (pintar);
            add (dibujo);
            // El renglón no se resalta entero, como en el Finder: solo cambia el círculo bajo el puntero.
            get_style_context ().add_class ("fila-colores");
            var css = new Gtk.CssProvider ();
            try {
                css.load_from_data ("menuitem.fila-colores, menuitem.fila-colores:hover { background: none; background-color: transparent; box-shadow: none; }", -1);
                get_style_context ().add_provider (css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 20);
            } catch (Error e) {
            }
            show_all ();
            // GtkMenu no le pasa el movimiento al ítem: mientras está escogido se mira el puntero cada 40 ms.
            select.connect (() => {
                if (vigia == 0) vigia = Timeout.add (40, () => { mirar (); return Source.CONTINUE; });
            });
            deselect.connect (() => {
                if (vigia != 0) { Source.remove (vigia); vigia = 0; }
                encima = -1; dibujo.queue_draw (); poner_debajo ();
            });
            activate.connect (() => {
                mirar ();
                if (encima < 0) return;
                var nombre = acciones[encima].has_prefix ("app.") ? acciones[encima].substring (4) : acciones[encima];
                if (nombre != "" && grupo.has_action (nombre)) grupo.activate_action (nombre, objetivos[encima]);
            });
        }

        public int cuantos () { return nombres.length; }

        int indice (int x) {
            if (x < 0) return -1;
            x -= (D_ENCIMA - D) / 2;
            if (x < 0) return -1;
            int k = x / PASO;
            if (k >= nombres.length || x - k * PASO > D + 4) return -1;
            return k;
        }

        void mirar () {
            if (dibujo.get_window () == null) return;
            int x, y;
            dibujo.get_pointer (out x, out y);   // relativo al dibujo
            int k = (y >= -4 && y <= dibujo.get_allocated_height () + 4) ? indice (x) : -1;
            if (k != encima) {
                encima = k;
                poner_debajo ();
                dibujo.queue_draw ();
            }
        }

        /* «Tags…» pasa a «Add “Red”» / «Remove “Blue”» mientras el puntero está en un círculo, y vuelve al salir. */
        void poner_debajo () {
            if (debajo == null) return;
            var l = debajo.get_child () as Gtk.Label;
            if (l == null) {
                var caja = debajo.get_child () as Gtk.Container;
                if (caja != null) foreach (var h in caja.get_children ()) if (h is Gtk.Label) { l = (Gtk.Label) h; break; }
            }
            if (l == null) return;
            if (texto_debajo == null) texto_debajo = l.label;
            if (encima >= 0) {
                var txt = (marcadas[encima] ? "Remove “%s”" : "Add “%s”").printf (nombres[encima]);
                l.set_markup ("<span foreground=\"%s\">%s</span>".printf (oscuro () ? "#A6A1AF" : "#6B666D",
                                                                         Markup.escape_text (txt)));
            } else {
                l.use_markup = false;
                l.label = texto_debajo;
            }
        }

        bool oscuro () {
            var s = Gtk.Settings.get_default ();
            if (s == null) return false;
            var tema = s.gtk_theme_name ?? "";
            return s.gtk_application_prefer_dark_theme || "Oscuro" in tema || "dark" in tema.down ();
        }

        bool pintar (Cairo.Context c) {
            bool negro = oscuro ();
            double cy = dibujo.get_allocated_height () / 2.0, r = D / 2.0;
            for (int k = 0; k < nombres.length; k++) {
                Gdk.RGBA col = Gdk.RGBA ();
                col.parse (negro ? oscuros[k] : claros[k]);
                double cx = k * PASO + D_ENCIMA / 2.0;
                c.arc (cx, cy, k == encima ? D_ENCIMA / 2.0 : r, 0, 2 * Math.PI);
                c.set_source_rgba (col.red, col.green, col.blue, 1);
                c.fill ();
                string? signo = null;
                if (k == encima) signo = marcadas[k] ? "×" : "+";
                else if (marcadas[k]) signo = "✓";
                if (signo == null) continue;
                // el signo blanco, centrado en el círculo
                c.set_source_rgba (1, 1, 1, 1);
                c.set_line_width (1.6);
                c.set_line_cap (Cairo.LineCap.ROUND);
                c.set_line_join (Cairo.LineJoin.ROUND);
                if (signo == "✓") {
                    c.move_to (cx - 3.2, cy + 0.2); c.line_to (cx - 0.8, cy + 2.6); c.line_to (cx + 3.4, cy - 2.6);
                } else if (signo == "+") {
                    c.move_to (cx - 3.5, cy); c.line_to (cx + 3.5, cy); c.move_to (cx, cy - 3.5); c.line_to (cx, cy + 3.5);
                } else {
                    c.move_to (cx - 2.8, cy - 2.8); c.line_to (cx + 2.8, cy + 2.8); c.move_to (cx + 2.8, cy - 2.8); c.line_to (cx - 2.8, cy + 2.8);
                }
                c.stroke ();
            }
            return true;
        }
    }
}
