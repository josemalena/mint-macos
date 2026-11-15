/*
 * La batería (UPower: el DisplayDevice, que junta todas) y el menú del usuario (el cambio rápido de la Mac: las cuentas,
 * «Login Window…», que lleva al login sin cerrar la sesión, y «Users & Groups Preferences…»).
 */
namespace Barra {

    const string UPOWER = "org.freedesktop.UPower";

    /* ¿Es una portátil? El tipo de chasis de la DMI (8 portable, 9 laptop, 10 notebook, 14 sub notebook, 31 convertible,
       32 detachable) o el modelo de la Mac (MacBook…). Una portátil sin batería enseña la pila tachada, como la Mac. */
    bool es_portatil () {
        string t;
        try {
            FileUtils.get_contents ("/sys/class/dmi/id/chassis_type", out t);
            if (int.parse (t.strip ()) in new int[] { 8, 9, 10, 14, 31, 32 }) return true;
        } catch (FileError e) {}
        try {
            FileUtils.get_contents ("/sys/class/dmi/id/product_name", out t);
            if (t.strip ().has_prefix ("MacBook")) return true;
        } catch (FileError e) {}
        return false;
    }

    public class Bateria : Object {
        public bool hay { get; private set; default = false; }
        /* Una portátil a la que el firmware no le encuentra batería (la MacBook5,1 de José): la Mac enseña el contorno
           de la pila con una X (battery-missing del Control Center de Monterey) y «No Batteries Available». */
        public bool falta { get; private set; default = false; }
        public double porcentaje { get; private set; default = 0; }
        public bool cargando { get; private set; default = false; }
        public bool en_corriente { get; private set; default = false; }
        public signal void cambio ();

        public Bateria () {
            leer ();
            Timeout.add_seconds (30, () => { leer (); return Source.CONTINUE; });
        }

        public void leer () {
            const string D = "/org/freedesktop/UPower/devices/DisplayDevice";
            var antes = "%s %.0f %s".printf (hay.to_string (), porcentaje, cargando.to_string ());
            var p = nm_prop (D, UPOWER + ".Device", "IsPresent", UPOWER);
            var t = nm_prop (D, UPOWER + ".Device", "Type", UPOWER);
            hay = p != null && p.get_boolean () && t != null && t.get_uint32 () == 2;   /* 2: batería */
            falta = !hay && es_portatil ();
            var pc = nm_prop (D, UPOWER + ".Device", "Percentage", UPOWER);
            porcentaje = pc != null ? pc.get_double () : 0;
            var st = nm_prop (D, UPOWER + ".Device", "State", UPOWER);
            uint estado = st != null ? st.get_uint32 () : 0;   /* 1 cargando, 2 descargando, 4 llena */
            cargando = estado == 1;
            var ob = nm_prop ("/org/freedesktop/UPower", UPOWER, "OnBattery", UPOWER);
            en_corriente = ob == null || !ob.get_boolean ();
            if (antes != "%s %.0f %s".printf (hay.to_string (), porcentaje, cargando.to_string ())) cambio ();
        }
    }

    /* La foto de una cuenta (AccountsService), en círculo de 26 px; sin foto, la silueta. */
    Gtk.Widget foto_cuenta (string cuenta) {
        Gdk.Pixbuf? pb = null;
        var ruta = "/var/lib/AccountsService/icons/" + cuenta;
        try { if (FileUtils.test (ruta, FileTest.IS_REGULAR)) pb = new Gdk.Pixbuf.from_file_at_scale (ruta, 26, 26, false); }
        catch (Error e) {}
        return new Dibujito (26, (c, w, h) => {
            if (pb == null) { dibujo_persona (c, w, h); return; }
            c.save ();
            c.arc (w / 2, h / 2, 13, 0, 2 * Math.PI);
            c.clip ();
            Gdk.cairo_set_source_pixbuf (c, pb, w / 2 - 13, h / 2 - 13);
            c.paint ();
            c.restore ();
        });
    }

    public class MenuUsuario : Desplegable {
        public MenuUsuario () { base (240); }

        public override void antes_de_mostrar () {
            limpiar ();
            var yo = Environment.get_user_name ();
            string real = Environment.get_real_name ();
            // La cuenta de ahora, con su foto y su ✓ (como el menú de Fast User Switching de Monterey): legible, no en gris.
            fila (real != null && real != "" && real != "Unknown" ? real : yo, () => {}, foto_cuenta (yo), "✓");
            separador ();
            // Las demás cuentas de personas (AccountsService), como la lista del cambio rápido de la Mac.
            var r = nm_llamar ("/org/freedesktop/Accounts", "org.freedesktop.Accounts", "ListCachedUsers", null, "(ao)", 2000,
                               "org.freedesktop.Accounts");
            if (r != null) {
                var it = r.get_child_value (0).iterator ();
                Variant? u;
                while ((u = it.next_value ()) != null) {
                    var n = nm_prop (u.get_string (), "org.freedesktop.Accounts.User", "UserName", "org.freedesktop.Accounts");
                    var rn = nm_prop (u.get_string (), "org.freedesktop.Accounts.User", "RealName", "org.freedesktop.Accounts");
                    if (n == null || n.get_string () == yo) continue;
                    var cuenta = n.get_string ();
                    var nombre = rn != null && rn.get_string () != "" ? rn.get_string () : cuenta;
                    fila (nombre, () => lanzar ({ "dm-tool", "switch-to-user", cuenta }), foto_cuenta (cuenta));
                }
            }
            fila ("Login Window…", () => lanzar ({ "dm-tool", "switch-to-greeter" }));
            separador ();
            fila ("Users & Groups Preferences…", () => lanzar ({ "mac-settings", "user" }));
        }
    }
}
