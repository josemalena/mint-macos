/*
 * Bluetooth en la barra (Monterey): la runa, y el menú con el interruptor, los dispositivos emparejados (conectar o
 * desconectar con un clic) y «Bluetooth Preferences…». Habla con BlueZ (org.bluez) por el bus del sistema; blueman
 * queda escondido en Xfce. Sin adaptador no sale.
 */
namespace Barra {

    const string BLUEZ = "org.bluez";

    public class Dispositivo : Object {
        public string ruta;
        public string nombre;
        public bool conectado;
        public string icono;
    }

    public class Bluetooth : Object {
        public bool hay { get; private set; default = false; }
        public bool prendido { get; private set; default = false; }
        public string? adaptador = null;
        public signal void cambio ();

        public Bluetooth () {
            leer ();
            Timeout.add_seconds (5, () => { leer (); return Source.CONTINUE; });
        }

        Variant? objetos () {
            return nm_llamar ("/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", null, "(a{oa{sa{sv}}})", 2000, BLUEZ);
        }

        public void leer () {
            var antes = "%s %s".printf (hay.to_string (), prendido.to_string ());
            adaptador = null;
            bool p = false;
            var o = objetos ();
            if (o != null) {
                var it = o.get_child_value (0).iterator ();
                string ruta; Variant ifaces;
                while (it.next ("{o@a{sa{sv}}}", out ruta, out ifaces)) {
                    var a = ifaces.lookup_value ("org.bluez.Adapter1", new VariantType ("a{sv}"));
                    if (a == null) continue;
                    adaptador = ruta;
                    var pw = a.lookup_value ("Powered", VariantType.BOOLEAN);
                    p = pw != null && pw.get_boolean ();
                    break;
                }
            }
            hay = adaptador != null;
            prendido = p;
            if (antes != "%s %s".printf (hay.to_string (), prendido.to_string ())) cambio ();
        }

        public void prender (bool si) {
            if (adaptador == null) return;
            nm_poner (adaptador, "org.bluez.Adapter1", "Powered", new Variant.boolean (si), BLUEZ);
            leer ();
            cambio ();
        }

        /* Los emparejados, primero los conectados. */
        public List<Dispositivo> dispositivos () {
            var lista = new List<Dispositivo> ();
            var o = objetos ();
            if (o == null) return lista;
            var it = o.get_child_value (0).iterator ();
            string ruta; Variant ifaces;
            while (it.next ("{o@a{sa{sv}}}", out ruta, out ifaces)) {
                var d = ifaces.lookup_value ("org.bluez.Device1", new VariantType ("a{sv}"));
                if (d == null) continue;
                var emp = d.lookup_value ("Paired", VariantType.BOOLEAN);
                if (emp == null || !emp.get_boolean ()) continue;
                var x = new Dispositivo ();
                x.ruta = ruta;
                var n = d.lookup_value ("Alias", VariantType.STRING) ?? d.lookup_value ("Name", VariantType.STRING);
                x.nombre = n != null ? n.get_string () : ruta;
                var c = d.lookup_value ("Connected", VariantType.BOOLEAN);
                x.conectado = c != null && c.get_boolean ();
                var i = d.lookup_value ("Icon", VariantType.STRING);
                x.icono = i != null ? i.get_string () : "";
                lista.append (x);
            }
            lista.sort ((a, b) => (a.conectado == b.conectado) ? strcmp (a.nombre, b.nombre) : (a.conectado ? -1 : 1));
            return lista;
        }

        /* Conectar o desconectar sin trabar la barra (Connect puede tardar varios segundos). */
        public void alternar (Dispositivo d) {
            try {
                if (bus_sistema == null) bus_sistema = Bus.get_sync (BusType.SYSTEM);
                bus_sistema.call.begin (BLUEZ, d.ruta, "org.bluez.Device1", d.conectado ? "Disconnect" : "Connect", null, null,
                                        DBusCallFlags.NONE, 30000, null, () => leer ());
            } catch (Error e) { debug ("bluetooth: %s", e.message); }
        }
    }

    public class MenuBluetooth : Desplegable {
        Bluetooth bt;
        public MenuBluetooth (Bluetooth bt) {
            base (280);
            this.bt = bt;
        }
        public override void antes_de_mostrar () {
            limpiar ();
            bt.leer ();
            var s = titulo ("Bluetooth", true, bt.prendido);
            s.notify["active"].connect (() => { bt.prender (s.active); cerrar (); });
            if (bt.prendido) {
                var lista = bt.dispositivos ();
                if (lista.length () > 0) {
                    separador ();
                    seccion ("Devices");
                    foreach (var d in lista) {
                        var este = d;
                        fila (d.nombre, () => bt.alternar (este), redondo_bt (d.conectado), d.conectado ? "Connected" : null);
                    }
                }
            }
            separador ();
            fila ("Bluetooth Preferences…", () => lanzar ({ "mac-settings", "bluetooth" }));
        }

        Gtk.Widget redondo_bt (bool conectado) {
            return new Dibujito (26, (c, w, h) => {
                double r, g, b, a;
                c.get_source ().get_rgba (out r, out g, out b, out a);
                if (conectado) c.set_source_rgba (0.04, 0.39, 0.85, 1); else c.set_source_rgba (r, g, b, 0.18);
                c.arc (w / 2, h / 2, 13, 0, 2 * Math.PI);
                c.fill ();
                if (conectado) c.set_source_rgba (1, 1, 1, 1); else c.set_source_rgba (r, g, b, a);
                dibujo_bluetooth (c, w, h, true);
            });
        }
    }
}
