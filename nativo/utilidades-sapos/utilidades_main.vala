/*
 * mac-utilidades-sapos [--sin-fondo]: la ventana «sapOS Utilities» de la sesión del instalador, como la de macOS
 * Recovery (install-sapos/DISENO-INSTALADOR.md, 1.2), y el fondo de la pantalla detrás.
 *
 * Recovery (Intel) abre una ventana con las utilidades: Restore From Time Machine, Reinstall macOS y Disk Utility,
 * entre otras (verificado: support.apple.com/en-us/102518 y la guía de Recovery para Mac con Intel). En sapOS:
 *   Install sapOS     sapos-instalar (Calamares)
 *   Get Help Online   solo si la imagen trae /usr/share/sapos-instalador/ayuda.url (la URL la decide José)
 *   Disk Utility      mac-disk-utility
 * Time Machine no va: sapOS no lo tiene. Las descripciones de cada fila y el dibujo (ícono, título en negrita y una
 * línea debajo, Continue abajo a la derecha) son hipótesis: no hay captura de Recovery de Catalina.
 *
 * Como en la Mac, al abrir una utilidad la ventana se esconde, y vuelve cuando esa utilidad se cierra.
 * Íconos: los de /usr/share/sapos-instalador/iconos/<nombre>.png si la imagen los trae (la personal, sacados de la
 * Mac); si no, los del tema del sistema. Nada de Apple en el repo.
 */
namespace Utilidades {

    const string DIR = "/usr/share/sapos-instalador";

    struct Opcion {
        string titulo;
        string texto;
        string icono_archivo;
        string icono_tema;
        string[] comando;
    }

    Gdk.Pixbuf? icono (string archivo, string tema, int tam) {
        try {
            var p = Path.build_filename (DIR, "iconos", archivo);
            if (FileUtils.test (p, FileTest.EXISTS)) return new Gdk.Pixbuf.from_file_at_scale (p, tam, tam, true);
            return Gtk.IconTheme.get_default ().load_icon (tema, tam, Gtk.IconLookupFlags.FORCE_SIZE);
        } catch (Error e) {
            return null;
        }
    }

    /* El fondo de la pantalla: una ventana de escritorio con /usr/share/sapos-instalador/fondo.jpg (la imagen
       personal lo trae de la Mac; la pública, sin él, un gris oscuro). */
    public class Fondo : Gtk.Window {
        Gdk.Pixbuf? imagen = null;

        public Fondo () {
            type_hint = Gdk.WindowTypeHint.DESKTOP;
            decorated = false;
            skip_taskbar_hint = true;
            skip_pager_hint = true;
            var g = get_display ().get_primary_monitor ()?.get_geometry () ?? Gdk.Rectangle () { width = 1280, height = 800 };
            move (g.x, g.y);
            set_default_size (g.width, g.height);
            try {
                var p = Path.build_filename (DIR, "fondo.jpg");
                if (FileUtils.test (p, FileTest.EXISTS)) imagen = new Gdk.Pixbuf.from_file (p);
            } catch (Error e) { imagen = null; }
            app_paintable = true;
            draw.connect ((cr) => {
                int w = get_allocated_width (), h = get_allocated_height ();
                if (imagen == null) {
                    cr.set_source_rgb (0.17, 0.18, 0.20);
                    cr.paint ();
                    return true;
                }
                double s = double.max ((double) w / imagen.width, (double) h / imagen.height);
                cr.scale (s, s);
                Gdk.cairo_set_source_pixbuf (cr, imagen, (w / s - imagen.width) / 2, (h / s - imagen.height) / 2);
                cr.paint ();
                return true;
            });
        }
    }

    public class Ventana : Gtk.ApplicationWindow {
        Gtk.ListBox lista;
        Opcion[] opciones = {};
        Gtk.Button seguir;

        public Ventana (Gtk.Application app) {
            Object (application: app, title: "sapOS Utilities");
            resizable = false;
            set_default_size (560, -1);
            window_position = Gtk.WindowPosition.CENTER_ALWAYS;

            opciones += Opcion () {
                titulo = "Install sapOS", texto = "Install sapOS on a disk of this computer.",
                icono_archivo = "instalar.png", icono_tema = "system-software-install",
                comando = { "sapos-instalar" }
            };
            string url;
            try {
                if (FileUtils.get_contents (Path.build_filename (DIR, "ayuda.url"), out url) && url.strip () != "")
                    opciones += Opcion () {
                        titulo = "Get Help Online", texto = "Browse the sapOS help to find help for your Mac.",
                        icono_archivo = "ayuda.png", icono_tema = "help-browser",
                        comando = { "xdg-open", url.strip () }
                    };
            } catch (Error e) {}
            opciones += Opcion () {
                titulo = "Disk Utility", texto = "Repair or erase a disk using Disk Utility.",
                icono_archivo = "disk-utility.png", icono_tema = "gnome-disks",
                comando = { "mac-disk-utility" }
            };

            var caja = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            caja.margin = 20;
            add (caja);

            lista = new Gtk.ListBox ();
            lista.selection_mode = Gtk.SelectionMode.SINGLE;
            lista.activate_on_single_click = false;
            foreach (var o in opciones) lista.add (fila (o));
            lista.row_activated.connect ((r) => abrir (r.get_index ()));
            lista.row_selected.connect ((r) => seguir.sensitive = r != null);
            var marco = new Gtk.Frame (null);
            marco.add (lista);
            caja.pack_start (marco, true, true, 0);

            seguir = new Gtk.Button.with_label ("Continue");
            seguir.get_style_context ().add_class ("suggested-action");
            seguir.sensitive = false;
            seguir.halign = Gtk.Align.END;
            seguir.margin_top = 16;
            seguir.clicked.connect (() => {
                var r = lista.get_selected_row ();
                if (r != null) abrir (r.get_index ());
            });
            caja.pack_start (seguir, false, false, 0);
            lista.select_row (lista.get_row_at_index (0));
            show_all ();
        }

        Gtk.Widget fila (Opcion o) {
            var b = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 14);
            b.margin = 10;
            var img = new Gtk.Image.from_pixbuf (icono (o.icono_archivo, o.icono_tema, 48));
            img.set_size_request (48, 48);
            b.pack_start (img, false, false, 0);
            var t = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            t.valign = Gtk.Align.CENTER;
            var titulo = new Gtk.Label (null);
            titulo.set_markup ("<b>%s</b>".printf (Markup.escape_text (o.titulo)));
            titulo.xalign = 0;
            var texto = new Gtk.Label (o.texto);
            texto.xalign = 0;
            texto.get_style_context ().add_class ("dim-label");
            t.pack_start (titulo, false, false, 0);
            t.pack_start (texto, false, false, 0);
            b.pack_start (t, true, true, 0);
            return b;
        }

        void abrir (int i) {
            if (i < 0 || i >= opciones.length) return;
            Pid pid;
            try {
                Process.spawn_async (null, opciones[i].comando, null,
                                     SpawnFlags.SEARCH_PATH | SpawnFlags.DO_NOT_REAP_CHILD, null, out pid);
            } catch (SpawnError e) {
                var a = new Gtk.MessageDialog (this, Gtk.DialogFlags.MODAL, Gtk.MessageType.WARNING, Gtk.ButtonsType.OK,
                                               "%s can’t be opened.", opciones[i].titulo);
                a.secondary_text = e.message;
                a.run ();
                a.destroy ();
                return;
            }
            hide ();
            ChildWatch.add (pid, (p, estado) => {
                Process.close_pid (p);
                show_all ();
                present ();
            });
        }
    }

    public class Aplicacion : Gtk.Application {
        bool sin_fondo = false;

        public Aplicacion () {
            Object (application_id: "io.github.josemalena.MintMacosUtilidadesSapos", flags: ApplicationFlags.HANDLES_COMMAND_LINE);
        }

        public override int command_line (ApplicationCommandLine cmd) {
            foreach (var a in cmd.get_arguments ()) if (a == "--sin-fondo") sin_fondo = true;
            if (get_windows () == null) {
                if (!sin_fondo) {
                    var f = new Fondo ();
                    add_window (f);
                    f.show_all ();
                }
                new Ventana (this);
            }
            foreach (var w in get_windows ()) if (w is Ventana) w.present ();
            return 0;
        }
    }
}

int main (string[] args) {
    Environment.set_prgname ("mac-utilidades-sapos");
    Environment.set_application_name ("sapOS Utilities");
    return new Utilidades.Aplicacion ().run (args);
}
