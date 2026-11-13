/*
 * El Wi-Fi de la barra (Monterey): el ícono con la intensidad, y el menú con el interruptor, la red de ahora, las demás
 * redes y «Network Preferences…». Habla con NetworkManager por el bus del sistema (nm-applet queda escondido en Xfce:
 * el Wi-Fi es nuestro). Unirse a una red nueva crea una conexión del sistema, como en la Mac; si polkit pide clave de
 * administrador, la pide el agente de la sesión. La clave de la red va directo a NetworkManager y no se guarda en
 * ningún otro lado.
 */
namespace Barra {

    const string NM = "org.freedesktop.NetworkManager";
    const string NM_RUTA = "/org/freedesktop/NetworkManager";

    DBusConnection? bus_sistema = null;

    Variant? nm_llamar (string ruta, string interfaz, string metodo, Variant? args, string? tipo, int ms = 3000,
                        string servicio = NM) {
        try {
            if (bus_sistema == null) bus_sistema = Bus.get_sync (BusType.SYSTEM);
            return bus_sistema.call_sync (servicio, ruta, interfaz, metodo, args, tipo == null ? null : new VariantType (tipo),
                                          DBusCallFlags.ALLOW_INTERACTIVE_AUTHORIZATION, ms);
        } catch (Error e) {
            debug ("%s.%s: %s", interfaz, metodo, e.message);
            return null;
        }
    }

    Variant? nm_prop (string ruta, string interfaz, string nombre, string servicio = NM) {
        var r = nm_llamar (ruta, "org.freedesktop.DBus.Properties", "Get", new Variant ("(ss)", interfaz, nombre), "(v)", 3000, servicio);
        return r == null ? null : r.get_child_value (0).get_variant ();
    }

    bool nm_poner (string ruta, string interfaz, string nombre, Variant valor, string servicio = NM) {
        return nm_llamar (ruta, "org.freedesktop.DBus.Properties", "Set", new Variant ("(ssv)", interfaz, nombre, valor), null, 5000, servicio) != null;
    }

    string texto_bytes (uint8[] b) {
        var s = new StringBuilder ();
        foreach (var c in b) s.append_c ((char) c);
        return s.str.validate () ? s.str : "(?)";
    }

    bool mismos_bytes (uint8[]? a, uint8[]? b) {
        if (a == null || b == null || a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) if (a[i] != b[i]) return false;
        return true;
    }

    public class Red : Object {
        public uint8[] bytes;
        public string nombre;
        public int fuerza;
        public string ap;
        public string seguridad;   // "" abierta, "wpa-psk", "sae"; "otra" (WEP, empresa): no se ofrece
        public int barras { get { return fuerza > 66 ? 3 : (fuerza > 33 ? 2 : 1); } }
    }

    public class Redes : Object {
        public bool hay { get; private set; default = false; }
        public bool prendido { get; private set; default = false; }
        public int barras { get; private set; default = 0; }
        public uint8[]? actual = null;
        public string? dispositivo = null;
        public signal void cambio ();

        public Redes () {
            leer ();
            Timeout.add_seconds (5, () => { leer (); return Source.CONTINUE; });
        }

        public void leer () {
            dispositivo = null;
            var r = nm_llamar (NM_RUTA, NM, "GetDevices", null, "(ao)", 1000);
            if (r != null) {
                var it = r.get_child_value (0).iterator ();
                Variant? d;
                while ((d = it.next_value ()) != null) {
                    var t = nm_prop (d.get_string (), NM + ".Device", "DeviceType");
                    if (t != null && t.get_uint32 () == 2) { dispositivo = d.get_string (); break; }
                }
            }
            var antes = "%s %s %d".printf (hay.to_string (), prendido.to_string (), barras);
            hay = dispositivo != null;
            var p = nm_prop (NM_RUTA, NM, "WirelessEnabled");
            prendido = p != null && p.get_boolean ();
            actual = null;
            int nb = 0;
            if (hay) {
                var ap = nm_prop (dispositivo, NM + ".Device.Wireless", "ActiveAccessPoint");
                if (ap != null && ap.get_string () != "/") {
                    var v = nm_prop (ap.get_string (), NM + ".AccessPoint", "Ssid");
                    if (v != null) actual = v.get_data_as_bytes ().get_data ().copy ();
                    var f = nm_prop (ap.get_string (), NM + ".AccessPoint", "Strength");
                    int fz = f == null ? 0 : f.get_byte ();
                    nb = fz > 66 ? 3 : (fz > 33 ? 2 : 1);
                }
            }
            barras = nb;
            if (antes != "%s %s %d".printf (hay.to_string (), prendido.to_string (), barras)) cambio ();
        }

        public void prender (bool si) {
            nm_poner (NM_RUTA, NM, "WirelessEnabled", new Variant.boolean (si));
            leer ();
            cambio ();
        }

        public void buscar () {
            if (dispositivo == null) return;
            nm_llamar (dispositivo, NM + ".Device.Wireless", "RequestScan",
                       new Variant ("(a{sv})", new VariantBuilder (new VariantType ("a{sv}"))), null, 1000);
        }

        /* Las redes que ve la tarjeta, una por SSID (la del punto de acceso más fuerte), de la más fuerte a la más débil. */
        public List<Red> redes () {
            var lista = new List<Red> ();
            if (dispositivo == null) return lista;
            var r = nm_llamar (dispositivo, NM + ".Device.Wireless", "GetAllAccessPoints", null, "(ao)");
            if (r == null) return lista;
            var it = r.get_child_value (0).iterator ();
            Variant? a;
            while ((a = it.next_value ()) != null) {
                var ruta = a.get_string ();
                var v = nm_prop (ruta, NM + ".AccessPoint", "Ssid");
                if (v == null || v.n_children () == 0) continue;
                var red = new Red ();
                red.bytes = v.get_data_as_bytes ().get_data ().copy ();
                red.nombre = texto_bytes (red.bytes);
                red.ap = ruta;
                var f = nm_prop (ruta, NM + ".AccessPoint", "Strength");
                red.fuerza = f == null ? 0 : f.get_byte ();
                var priv = nm_prop (ruta, NM + ".AccessPoint", "Flags");
                var wpa = nm_prop (ruta, NM + ".AccessPoint", "WpaFlags");
                var rsn = nm_prop (ruta, NM + ".AccessPoint", "RsnFlags");
                uint32 g = (wpa == null ? 0 : wpa.get_uint32 ()) | (rsn == null ? 0 : rsn.get_uint32 ());
                if (g == 0) red.seguridad = (priv != null && (priv.get_uint32 () & 1) != 0) ? "otra" : "";
                else if ((g & 0x100) != 0) red.seguridad = "wpa-psk";
                else if ((g & 0x400) != 0) red.seguridad = "sae";
                else red.seguridad = "otra";
                bool repetida = false;
                foreach (var otra in lista) {
                    if (mismos_bytes (otra.bytes, red.bytes)) {
                        repetida = true;
                        if (red.fuerza > otra.fuerza) { otra.fuerza = red.fuerza; otra.ap = red.ap; }
                        break;
                    }
                }
                if (!repetida) lista.append (red);
            }
            lista.sort ((x, y) => y.fuerza - x.fuerza);
            return lista;
        }

        /* La conexión guardada para ese SSID, o null. */
        public string? guardada (uint8[] ssid) {
            var r = nm_llamar (NM_RUTA + "/Settings", NM + ".Settings", "ListConnections", null, "(ao)");
            if (r == null) return null;
            var it = r.get_child_value (0).iterator ();
            Variant? c;
            while ((c = it.next_value ()) != null) {
                var s = nm_llamar (c.get_string (), NM + ".Settings.Connection", "GetSettings", null, "(a{sa{sv}})");
                if (s == null) continue;
                var inal = s.get_child_value (0).lookup_value ("802-11-wireless", new VariantType ("a{sv}"));
                if (inal == null) continue;
                var v = inal.lookup_value ("ssid", new VariantType ("ay"));
                if (v != null && mismos_bytes (v.get_data_as_bytes ().get_data (), ssid)) return c.get_string ();
            }
            return null;
        }

        public void desconectar () {
            if (dispositivo != null) nm_llamar (dispositivo, NM + ".Device", "Disconnect", null, null);
            leer ();
        }

        /* Entrar a una red: la guardada, o una conexión nueva del sistema (con la clave si la pide). */
        public void unir (Red red, string? clave, Gtk.Window? padre) {
            if (dispositivo == null) return;
            var guardada_ = guardada (red.bytes);
            if (guardada_ != null && clave == null) {
                nm_llamar (NM_RUTA, NM, "ActivateConnection", new Variant ("(ooo)", guardada_, dispositivo, red.ap), "(o)");
                return;
            }
            if (red.seguridad != "" && clave == null) { pedir_clave (red, null, padre); return; }
            var bytes = new VariantBuilder (new VariantType ("ay"));
            foreach (var b in red.bytes) bytes.add ("y", b);
            var con = new VariantBuilder (new VariantType ("a{sv}"));
            con.add ("{sv}", "type", new Variant.string ("802-11-wireless"));
            con.add ("{sv}", "id", new Variant.string (red.nombre));
            var inal = new VariantBuilder (new VariantType ("a{sv}"));
            inal.add ("{sv}", "ssid", bytes.end ());
            var todo = new VariantBuilder (new VariantType ("a{sa{sv}}"));
            todo.add ("{s@a{sv}}", "connection", con.end ());
            todo.add ("{s@a{sv}}", "802-11-wireless", inal.end ());
            if (clave != null) {
                var seg = new VariantBuilder (new VariantType ("a{sv}"));
                seg.add ("{sv}", "key-mgmt", new Variant.string (red.seguridad));
                seg.add ("{sv}", "psk", new Variant.string (clave));
                todo.add ("{s@a{sv}}", "802-11-wireless-security", seg.end ());
            }
            var r = nm_llamar (NM_RUTA, NM, "AddAndActivateConnection", new Variant ("(@a{sa{sv}}oo)", todo.end (), dispositivo, red.ap), "(oo)", 60000);
            if (r == null) { if (red.seguridad != "") pedir_clave (red, "Could not join this network.", padre); return; }
            vigilar (r.get_child_value (1).get_string (), r.get_child_value (0).get_string (), red, padre);
        }

        /* Si la conexión nueva se cae (clave mala), se borra (para no dejar guardada una clave mala) y se vuelve a pedir. */
        void vigilar (string activa, string nueva, Red red, Gtk.Window? padre) {
            var vueltas = 0;
            Timeout.add (500, () => {
                vueltas++;
                var e = nm_prop (activa, NM + ".Connection.Active", "State");
                var estado = e == null ? 4u : e.get_uint32 ();
                if (estado == 2) { leer (); return Source.REMOVE; }
                if (estado == 4 || vueltas > 80) {
                    nm_llamar (nueva, NM + ".Settings.Connection", "Delete", null, null);
                    if (red.seguridad != "") pedir_clave (red, "The password you entered is incorrect.", padre);
                    return Source.REMOVE;
                }
                return Source.CONTINUE;
            });
        }

        /* El aviso de la Mac: «The Wi-Fi network “X” requires a WPA2 password.», el campo, Show password, Cancel y Join. */
        public void pedir_clave (Red red, string? error, Gtk.Window? padre) {
            var d = new Gtk.Dialog ();
            d.title = "Wi-Fi";
            if (padre != null) d.set_transient_for (padre);
            d.modal = true;
            d.resizable = false;
            d.set_keep_above (true);
            var caja = d.get_content_area ();
            caja.margin = 18;
            caja.spacing = 10;
            var titulo = new Gtk.Label (null);
            titulo.set_markup ("<b>%s</b>".printf (Markup.escape_text ("The Wi-Fi network “%s” requires a %s password.".printf (red.nombre, red.seguridad == "sae" ? "WPA3" : "WPA2"))));
            titulo.wrap = true;
            titulo.max_width_chars = 40;
            titulo.xalign = 0;
            caja.add (titulo);
            if (error != null) {
                var aviso = new Gtk.Label (error);
                aviso.xalign = 0;
                caja.add (aviso);
            }
            var campo = new Gtk.Entry ();
            campo.visibility = false;
            campo.placeholder_text = "Password";
            campo.activates_default = true;
            caja.add (campo);
            var ver = new Gtk.CheckButton.with_label ("Show password");
            ver.toggled.connect (() => { campo.visibility = ver.active; });
            caja.add (ver);
            d.add_button ("Cancel", Gtk.ResponseType.CANCEL);
            var unirse = d.add_button ("Join", Gtk.ResponseType.OK);
            unirse.can_default = true;
            d.set_default_response (Gtk.ResponseType.OK);
            d.set_response_sensitive (Gtk.ResponseType.OK, false);
            campo.changed.connect (() => { d.set_response_sensitive (Gtk.ResponseType.OK, campo.text.length >= 8); });
            d.response.connect ((resp) => {
                var clave = resp == Gtk.ResponseType.OK ? campo.text : null;
                campo.text = "";
                d.destroy ();
                if (clave != null) unir (red, clave, padre);
            });
            d.show_all ();
            d.present ();
            campo.grab_focus ();
        }
    }

    public class MenuWifi : Desplegable {
        Redes redes;
        Gtk.Window barra;

        public MenuWifi (Redes redes, Gtk.Window barra) {
            base (300);
            this.redes = redes;
            this.barra = barra;
        }

        public override void antes_de_mostrar () {
            limpiar ();
            redes.leer ();
            var s = titulo ("Wi-Fi", true, redes.prendido);
            s.notify["active"].connect (() => { redes.prender (s.active); cerrar (); });
            if (redes.prendido) {
                redes.buscar ();
                var lista = redes.redes ();
                Red? actual = null;
                foreach (var r in lista) if (mismos_bytes (r.bytes, redes.actual)) actual = r;
                if (actual != null) {
                    var a = actual;
                    fila (a.nombre, () => redes.desconectar (), icono_red (a, true), a.seguridad != "" ? "🔒" : null);
                }
                separador ();
                seccion (lista.length () == 0 ? "No networks found" : "Other Networks");
                foreach (var r in lista) {
                    if (actual != null && r == actual) continue;
                    var esta = r;
                    fila (r.nombre, () => redes.unir (esta, null, barra), icono_red (r, false),
                          r.seguridad != "" ? "🔒" : null, r.seguridad != "otra");
                }
            }
            separador ();
            fila ("Network Preferences…", () => lanzar ({ "mac-settings", "network" }));
        }

        /* El círculo con el abanico de la red: azul si es la de ahora (como Monterey), gris si no. */
        Gtk.Widget icono_red (Red r, bool actual) {
            return new Dibujito (26, (c, w, h) => {
                double cr, cg, cb, ca;
                c.get_source ().get_rgba (out cr, out cg, out cb, out ca);
                if (actual) c.set_source_rgba (0.04, 0.39, 0.85, 1); else c.set_source_rgba (cr, cg, cb, 0.18);
                c.arc (w / 2, h / 2, 13, 0, 2 * Math.PI);
                c.fill ();
                if (actual) c.set_source_rgba (1, 1, 1, 1); else c.set_source_rgba (cr, cg, cb, ca);
                c.save ();
                c.translate (w / 2 - 9, h / 2 - 12);
                dibujo_wifi (c, 18, 22, r.barras);
                c.restore ();
            });
        }
    }
}
