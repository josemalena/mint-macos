/*
 * mac-disk-utility: Disk Utility. Una sola ventana; si ya está abierta se trae al frente.
 *   mac-disk-utility [--solo-loop] [--elegir sdb1]   la ventana (--solo-loop: solo los dispositivos loop, para probar)
 *   mac-disk-utility --lista                          lo que ve, en JSON, sin ventana (solo lee)
 *   mac-disk-utility --hacer ORDEN DISPOSITIVO …      una orden sin ventana, para las pruebas: solo con
 *                                                     MINT_MACOS_DU_SOLO_LOOP=1 o con un bus de prueba (MINT_MACOS_DU_BUS)
 * Órdenes: montar, desmontar, expulsar, first-aid, borrar-volumen FORMATO NOMBRE, borrar-disco FORMATO ESQUEMA NOMBRE,
 *          crear-tabla ESQUEMA, crear-particion INICIO_MIB TAMANO_MIB FORMATO NOMBRE, borrar-particion, huecos.
 */
public class Aplicacion : Gtk.Application {
    Discos.Ventana? ventana = null;

    public Aplicacion () {
        Object (application_id: "io.github.josemalena.MintMacosDiskUtility", flags: ApplicationFlags.HANDLES_COMMAND_LINE);
    }

    protected override void startup () {
        base.startup ();
        set_menubar (Discos.Menus.construir ());
        MacOS.agregar_accion_acerca (this, "Disk Utility", null, null, "org.gnome.DiskUtility");
    }

    public override int command_line (ApplicationCommandLine cmd) {
        var args = cmd.get_arguments ();
        string? elegir = null;
        for (int i = 1; i < args.length; i++) {
            if (args[i] == "--elegir" && i + 1 < args.length) elegir = args[++i];
        }
        if (ventana == null) {
            ventana = new Discos.Ventana (this);
            ventana.elegir_al_abrir = elegir;
            add_window (ventana);
            ventana.destroy.connect (() => { ventana = null; });
        } else if (elegir != null) {
            ventana.elegir (elegir);
        }
        ventana.present ();
        return 0;
    }
}

namespace Discos {
    /** --lista: el modelo en JSON (lo que la ventana enseñaría). */
    string lista_json () {
        var b = new Json.Builder ();
        b.begin_object ();
        b.set_member_name ("solo_loop").add_boolean_value (Guardas.solo_loop);
        b.set_member_name ("unidades").begin_array ();
        foreach (var u in Motor.instancia.unidades.data) {
            b.begin_object ();
            b.set_member_name ("dispositivo").add_string_value (u.dispositivo);
            b.set_member_name ("nombre").add_string_value (u.nombre);
            b.set_member_name ("seccion").add_string_value (u.seccion == Seccion.INTERNO ? "Internal" : (u.seccion == Seccion.EXTERNO ? "External" : "Disk Images"));
            b.set_member_name ("conexion").add_string_value (u.conexion);
            b.set_member_name ("tamano").add_int_value ((int64) u.tamano);
            b.set_member_name ("esquema").add_string_value (Formatos.nombre_esquema (u.esquema));
            b.set_member_name ("del_sistema").add_boolean_value (u.del_sistema);
            if (u.del_sistema) b.set_member_name ("por_que").add_string_value (u.por_que_del_sistema);
            b.set_member_name ("volumenes").begin_array ();
            foreach (var v in u.volumenes.data) {
                b.begin_object ();
                b.set_member_name ("dispositivo").add_string_value (v.dispositivo);
                b.set_member_name ("nombre").add_string_value (v.nombre);
                b.set_member_name ("formato").add_string_value (Formatos.nombre (v.tipo_fs));
                b.set_member_name ("tamano").add_int_value ((int64) v.tamano);
                b.set_member_name ("inicio").add_int_value ((int64) v.desplazamiento);
                b.set_member_name ("montaje").add_string_value (v.punto);
                b.end_object ();
            }
            b.end_array ();
            b.end_object ();
        }
        b.end_array ();
        b.end_object ();
        var g = new Json.Generator ();
        g.pretty = true;
        g.root = b.get_root ();
        return g.to_data (null);
    }

    async int hacer (string[] a) {
        var m = Motor.instancia;
        yield m.refrescar ();
        if (a.length < 2) { stderr.printf ("falta ORDEN DISPOSITIVO\n"); return 2; }
        var o = m.buscar (a[1]);
        if (o == null) { stderr.printf ("no encuentro %s\n", a[1]); return 3; }
        var v = o as Volumen;
        Unidad? u = (o is Unidad) ? (Unidad) o : (v != null ? v.unidad : null);
        // un disco con el sistema de archivos sin tabla: las órdenes de volumen van a su único volumen
        if (v == null && u != null && u.sin_tabla_con_fs) v = u.volumenes[0];
        string[] de_volumen = { "montar", "desmontar", "first-aid", "borrar-volumen", "borrar-particion" };
        if (v == null && a[0] in de_volumen) { stderr.printf ("%s no es un volumen\n", a[1]); return 2; }
        m.detalle.connect ((s) => { print ("  %s\n", s); });
        try {
            switch (a[0]) {
                case "montar": print ("%s\n", yield m.montar (v)); break;
                case "desmontar": yield m.desmontar (v); break;
                case "expulsar": yield m.expulsar (u); break;
                case "first-aid": print ("sano: %s\n", (yield m.primeros_auxilios (v)).to_string ()); break;
                case "borrar-volumen": yield m.borrar_volumen (v, a[3], a[2]); break;
                case "borrar-disco": yield m.borrar_disco (u, a[4], a[2], a[3]); break;
                case "crear-tabla": yield m.crear_tabla (u, a[2]); break;
                case "crear-particion":
                    print ("%s\n", yield m.crear_particion (u, uint64.parse (a[2]) * MIB, uint64.parse (a[3]) * MIB, a[5], a[4]));
                    break;
                case "borrar-particion": yield m.borrar_particion (v); break;
                case "huecos":
                    foreach (var h in m.huecos (u)) print ("%llu %llu\n", h.inicio / MIB, h.tamano / MIB);
                    break;
                default: stderr.printf ("orden desconocida: %s\n", a[0]); return 2;
            }
        } catch (Error e) {
            stderr.printf ("✗ %s\n", e.message);
            return 1;
        }
        return 0;
    }
}

int main (string[] args) {
    Environment.set_prgname ("mac-disk-utility");
    Discos.Guardas.leer_entorno ();
    foreach (var a in args) if (a == "--solo-loop") Discos.Guardas.solo_loop = true;

    if ("--lista" in args || "--hacer" in args) {
        var m = Discos.Motor.instancia;
        string e;
        if (!m.conectar (out e)) { stderr.printf ("udisks: %s\n", e); return 1; }
        var bucle = new MainLoop ();
        int salida = 0;
        string[] resto = {};        // aquí y no dentro del else: la orden asíncrona lo usa después de que el bloque termina
        if ("--lista" in args) {
            m.refrescar.begin ((o, r) => { m.refrescar.end (r); print ("%s\n", Discos.lista_json ()); bucle.quit (); });
        } else {
            var prueba = Discos.Guardas.solo_loop || (Environment.get_variable ("MINT_MACOS_DU_BUS") ?? "") != "";
            if (!prueba) {
                stderr.printf ("--hacer es para las pruebas: hace falta MINT_MACOS_DU_SOLO_LOOP=1 o MINT_MACOS_DU_BUS\n");
                return 2;
            }
            bool tras = false;
            foreach (var a in args) { if (tras) resto += a; if (a == "--hacer") tras = true; }
            Discos.hacer.begin (resto, (o, r) => { salida = Discos.hacer.end (r); bucle.quit (); });
        }
        bucle.run ();
        return salida;
    }
    return new Aplicacion ().run (args);
}
