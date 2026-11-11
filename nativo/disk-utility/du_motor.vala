/*
 * El motor de Disk Utility: lo que udisks2 sabe de los discos, por D-Bus (org.freedesktop.UDisks2), sin libudisks2 (no hace
 * falta libudisks2-dev). GetManagedObjects una vez y, con cada señal (InterfacesAdded/Removed, PropertiesChanged), otra vez,
 * con 250 ms de espera. Las órdenes son los métodos de udisks; la clave la pide polkit (mac-polkit), como en la Mac.
 * Cada orden destructiva pasa por revisar(): el disco del sistema no se toca, y en el modo de prueba solo los loop.
 * MINT_MACOS_DU_BUS=<dirección> apunta a otro bus (las pruebas, con pruebas/udisks-falso.py).
 */
namespace Discos {
    public const string UD = "org.freedesktop.UDisks2";
    const string UD_RAIZ = "/org/freedesktop/UDisks2";
    const string UD_GESTOR = "/org/freedesktop/UDisks2/Manager";
    public const uint64 MIB = 1048576;

    public enum Seccion { INTERNO, EXTERNO, IMAGENES }

    /** Lo que udisks dice de un objeto: interfaz → propiedad → valor. */
    class Objeto {
        public string ruta;
        public HashTable<string, HashTable<string, Variant>> ifaces = new HashTable<string, HashTable<string, Variant>> (str_hash, str_equal);

        public Objeto (string ruta) { this.ruta = ruta; }

        public bool tiene (string iface) { return ifaces.contains (UD + "." + iface); }

        public Variant? prop (string iface, string nombre) {
            var t = ifaces.lookup (UD + "." + iface);
            return t == null ? null : t.lookup (nombre);
        }

        public string texto (string iface, string nombre) {
            var v = prop (iface, nombre);
            if (v == null) return "";
            if (v.is_of_type (VariantType.STRING) || v.is_of_type (VariantType.OBJECT_PATH)) return v.get_string ();
            if (v.is_of_type (VariantType.BYTESTRING)) return v.get_bytestring ();
            return "";
        }

        public uint64 entero (string iface, string nombre) {
            var v = prop (iface, nombre);
            if (v == null) return 0;
            if (v.is_of_type (VariantType.UINT64)) return v.get_uint64 ();
            if (v.is_of_type (VariantType.UINT32)) return v.get_uint32 ();
            if (v.is_of_type (VariantType.INT32)) return v.get_int32 () < 0 ? 0 : v.get_int32 ();
            return 0;
        }

        public int entero_con_signo (string iface, string nombre) {
            var v = prop (iface, nombre);
            return v != null && v.is_of_type (VariantType.INT32) ? v.get_int32 () : -1;
        }

        public bool booleano (string iface, string nombre) {
            var v = prop (iface, nombre);
            return v != null && v.is_of_type (VariantType.BOOLEAN) && v.get_boolean ();
        }

        /** aay (MountPoints, Symlinks) → cadenas. */
        public string[] cadenas (string iface, string nombre) {
            string[] res = {};
            var v = prop (iface, nombre);
            if (v == null || !v.is_of_type (new VariantType ("aay"))) return res;
            for (size_t i = 0; i < v.n_children (); i++) res += v.get_child_value (i).get_bytestring ();
            return res;
        }
    }

    public class Volumen : Object {
        public string ruta = "";              // el objeto de udisks (Block)
        public string dispositivo = "";       // /dev/sda1
        public string nombre_kernel = "";     // sda1
        public string nombre = "";
        public string etiqueta = "";
        public string tipo_fs = "";           // IdType: ext4, vfat, exfat, hfsplus, apfs, swap…
        public string version_fs = "";
        public string uso = "";               // IdUsage: filesystem, crypto, other, raid
        public string uuid = "";
        public uint64 tamano = 0;
        public uint64 desplazamiento = 0;     // Partition.Offset
        public uint numero = 0;
        public string tipo_particion = "";
        public string nombre_particion = "";
        public bool es_particion = false;
        public bool tiene_fs = false;
        public string[] montajes = {};
        public uint64 usado = 0;
        public uint64 libre = 0;
        public bool medido = false;           // usado/libre salen del sistema de archivos montado
        public unowned Unidad unidad;

        public bool montado { get { return montajes.length > 0; } }
        public string punto { get { return montajes.length > 0 ? montajes[0] : ""; } }

        /** El montaje que lo hace del sistema («/», «/home»…), o "". */
        public string montaje_del_sistema () {
            foreach (var m in montajes) if (m in Guardas.MONTAJES_DEL_SISTEMA) return m;
            return "";
        }
    }

    public class Unidad : Object {
        public string ruta_bloque = "";
        public string ruta_drive = "/";
        public string dispositivo = "";
        public string nombre_kernel = "";
        public string nombre = "";
        public uint64 tamano = 0;
        public Seccion seccion = Seccion.INTERNO;
        public string conexion = "";          // USB, SATA, PCI, Disk Image…
        public string esquema = "";           // gpt, dos o "" (sin tabla)
        public bool es_loop = false;
        public string archivo_loop = "";
        public bool expulsable = false;
        public bool puede_apagar = false;
        public bool optica = false;
        public bool estado_solido = false;
        public string smart = "";
        public bool del_sistema = false;
        public string por_que_del_sistema = "";
        public bool solo_lectura = false;
        public GenericArray<Volumen> volumenes = new GenericArray<Volumen> ();
        /** Un sistema de archivos en el disco entero, sin tabla (memorias viejas, discos ópticos): su volumen es él mismo. */
        public bool sin_tabla_con_fs = false;

        public bool tiene_montados () {
            foreach (var v in volumenes.data) if (v.montado) return true;
            return false;
        }
    }

    /** Un hueco libre en la tabla de particiones (para Partition). */
    public struct Hueco {
        public uint64 inicio;
        public uint64 tamano;
    }

    public class Motor : Object {
        static Motor? _instancia = null;
        public static Motor instancia {
            get {
                if (_instancia == null) _instancia = new Motor ();
                return _instancia;
            }
        }

        DBusConnection? bus = null;
        HashTable<string, Objeto> objetos = new HashTable<string, Objeto> (str_hash, str_equal);
        HashTable<string, bool> capacidades = new HashTable<string, bool> (str_hash, str_equal);
        public GenericArray<Unidad> unidades = new GenericArray<Unidad> ();
        uint espera = 0;

        /** El modelo cambió (otra lectura de udisks). */
        public signal void cambiado ();
        /** Una línea para «Show Details» de la hoja de progreso. */
        public signal void detalle (string linea);

        public bool conectar (out string error) {
            error = "";
            try {
                var dir = Environment.get_variable ("MINT_MACOS_DU_BUS");
                if (dir != null && dir != "")
                    bus = new DBusConnection.for_address_sync (dir, DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
                else
                    bus = Bus.get_sync (BusType.SYSTEM);
                bus.signal_subscribe (UD, "org.freedesktop.DBus.ObjectManager", null, UD_RAIZ, null, DBusSignalFlags.NONE, al_cambiar);
                bus.signal_subscribe (UD, "org.freedesktop.DBus.Properties", "PropertiesChanged", null, null, DBusSignalFlags.NONE, al_cambiar);
                return true;
            } catch (Error e) {
                error = e.message;
                return false;
            }
        }

        void al_cambiar (DBusConnection c, string? remitente, string ruta, string iface, string senal, Variant p) {
            if (espera != 0) Source.remove (espera);
            espera = Timeout.add (250, () => {
                espera = 0;
                refrescar.begin ();
                return false;
            });
        }

        public async void refrescar () {
            if (bus == null) return;
            try {
                var r = yield bus.call (UD, UD_RAIZ, "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", null,
                                        new VariantType ("(a{oa{sa{sv}}})"), DBusCallFlags.NONE, -1, null);
                leer_objetos (r.get_child_value (0));
                armar ();
                cambiado ();
            } catch (Error e) {
                warning ("udisks: %s", e.message);
            }
        }

        void leer_objetos (Variant objs) {
            objetos = new HashTable<string, Objeto> (str_hash, str_equal);
            var it = objs.iterator ();
            string ruta;
            Variant ifaces;
            while (it.next ("{o@a{sa{sv}}}", out ruta, out ifaces)) {
                var o = new Objeto (ruta);
                var it2 = ifaces.iterator ();
                string iface;
                Variant props;
                while (it2.next ("{s@a{sv}}", out iface, out props)) {
                    var t = new HashTable<string, Variant> (str_hash, str_equal);
                    var it3 = props.iterator ();
                    string clave;
                    Variant valor;
                    while (it3.next ("{sv}", out clave, out valor)) t.insert (clave, valor);
                    o.ifaces.insert (iface, t);
                }
                objetos.insert (ruta, o);
            }
        }

        void armar () {
            var del_sistema = Guardas.discos_del_sistema ();
            var nuevas = new GenericArray<Unidad> ();
            var por_bloque = new HashTable<string, Unidad> (str_hash, str_equal);

            objetos.foreach ((ruta, o) => {
                if (!o.tiene ("Block") || o.tiene ("Partition")) return;
                bool loop = o.tiene ("Loop");
                var drive_ruta = o.texto ("Block", "Drive");
                if ((drive_ruta == "/" || drive_ruta == "") && !loop) return;     // zram, dm, md: sin disco físico
                if (o.booleano ("Block", "HintIgnore")) return;
                var tam = o.entero ("Block", "Size");
                if (tam == 0) return;                                             // loop vacío, lector sin disco
                if (Guardas.solo_loop && !loop) return;

                var u = new Unidad ();
                u.ruta_bloque = ruta;
                u.ruta_drive = drive_ruta;
                u.dispositivo = o.texto ("Block", "PreferredDevice");
                if (u.dispositivo == "") u.dispositivo = o.texto ("Block", "Device");
                u.nombre_kernel = Path.get_basename (o.texto ("Block", "Device"));
                u.tamano = tam;
                u.es_loop = loop;
                u.solo_lectura = o.booleano ("Block", "ReadOnly");
                if (o.tiene ("PartitionTable")) u.esquema = o.texto ("PartitionTable", "Type");

                var d = objetos.lookup (drive_ruta);
                if (loop) {
                    u.archivo_loop = o.texto ("Loop", "BackingFile");
                    u.nombre = u.archivo_loop != "" ? Path.get_basename (u.archivo_loop) : u.nombre_kernel;
                    u.seccion = Seccion.IMAGENES;
                    u.conexion = "Disk Image";
                    u.expulsable = true;
                } else if (d != null) {
                    var modelo = (d.texto ("Drive", "Vendor").strip () + " " + d.texto ("Drive", "Model").strip ()).strip ();
                    u.nombre = (modelo != "" ? modelo : u.nombre_kernel) + " Media";
                    var conexion = d.texto ("Drive", "ConnectionBus");
                    bool externo = d.booleano ("Drive", "Removable") || d.booleano ("Drive", "MediaRemovable")
                                   || conexion == "usb" || conexion == "sdio" || conexion == "ieee1394";
                    u.seccion = externo ? Seccion.EXTERNO : Seccion.INTERNO;
                    u.expulsable = d.booleano ("Drive", "Ejectable") || externo;
                    u.puede_apagar = d.booleano ("Drive", "CanPowerOff");
                    u.optica = d.booleano ("Drive", "Optical");
                    u.estado_solido = d.entero_con_signo ("Drive", "RotationRate") == 0;
                    switch (conexion) {
                        case "usb": u.conexion = "USB"; break;
                        case "ieee1394": u.conexion = "FireWire"; break;
                        case "sdio": u.conexion = "Secure Digital"; break;
                        default:
                            if (d.tiene ("NVMe.Controller")) u.conexion = "PCI";
                            else if (d.tiene ("Drive.Ata")) u.conexion = "SATA";
                            else u.conexion = "Unknown";
                            break;
                    }
                    if (d.tiene ("Drive.Ata") && d.booleano ("Drive.Ata", "SmartSupported"))
                        u.smart = d.booleano ("Drive.Ata", "SmartFailing") ? "Failing" : "Verified";
                    else
                        u.smart = "Not Supported";
                }
                var motivo = del_sistema.lookup (u.nombre_kernel);
                if (motivo != null) {
                    u.del_sistema = true;
                    u.por_que_del_sistema = motivo;
                }
                // Un sistema de archivos en el disco entero, sin tabla: el volumen es el mismo bloque.
                if (!o.tiene ("PartitionTable") && (o.tiene ("Filesystem") || o.texto ("Block", "IdUsage") != "")) {
                    u.sin_tabla_con_fs = true;
                    var v = volumen_de (o, u);
                    v.es_particion = false;
                    u.volumenes.add (v);
                }
                nuevas.add (u);
                por_bloque.insert (ruta, u);
            });

            objetos.foreach ((ruta, o) => {
                if (!o.tiene ("Block") || !o.tiene ("Partition")) return;
                if (o.booleano ("Partition", "IsContainer")) return;              // la extendida de MBR
                var u = por_bloque.lookup (o.texto ("Partition", "Table"));
                if (u == null) return;
                var v = volumen_de (o, u);
                v.es_particion = true;
                v.numero = (uint) o.entero ("Partition", "Number");
                v.desplazamiento = o.entero ("Partition", "Offset");
                v.tipo_particion = o.texto ("Partition", "Type");
                v.nombre_particion = o.texto ("Partition", "Name");
                if (v.nombre == "Untitled" && v.nombre_particion != "") v.nombre = v.nombre_particion;
                u.volumenes.add (v);
            });

            foreach (var u in nuevas.data)
                u.volumenes.sort ((a, b) => a.desplazamiento < b.desplazamiento ? -1 : (a.desplazamiento > b.desplazamiento ? 1 : 0));
            nuevas.sort ((a, b) => {
                if (a.seccion != b.seccion) return (int) a.seccion - (int) b.seccion;
                return strcmp (a.nombre_kernel, b.nombre_kernel);
            });
            unidades = nuevas;
        }

        Volumen volumen_de (Objeto o, Unidad u) {
            var v = new Volumen ();
            v.ruta = o.ruta;
            v.unidad = u;
            v.dispositivo = o.texto ("Block", "PreferredDevice");
            if (v.dispositivo == "") v.dispositivo = o.texto ("Block", "Device");
            v.nombre_kernel = Path.get_basename (o.texto ("Block", "Device"));
            v.tamano = o.entero ("Block", "Size");
            v.etiqueta = o.texto ("Block", "IdLabel");
            v.tipo_fs = o.texto ("Block", "IdType");
            v.version_fs = o.texto ("Block", "IdVersion");
            v.uso = o.texto ("Block", "IdUsage");
            v.uuid = o.texto ("Block", "IdUUID");
            v.tiene_fs = o.tiene ("Filesystem");
            if (v.tiene_fs) v.montajes = o.cadenas ("Filesystem", "MountPoints");
            if (v.etiqueta != "") v.nombre = v.etiqueta;
            else if (v.tipo_fs == "swap") v.nombre = "Linux Swap";
            else v.nombre = "Untitled";
            if (v.montado) {
                try {
                    var info = File.new_for_path (v.punto).query_filesystem_info ("filesystem::size,filesystem::free");
                    var total = info.get_attribute_uint64 (FileAttribute.FILESYSTEM_SIZE);
                    v.libre = info.get_attribute_uint64 (FileAttribute.FILESYSTEM_FREE);
                    v.usado = total > v.libre ? total - v.libre : 0;
                    v.medido = total > 0;
                } catch (Error e) {}
            }
            return v;
        }

        public Unidad? unidad_por_ruta (string ruta) {
            foreach (var u in unidades.data) if (u.ruta_bloque == ruta) return u;
            return null;
        }

        public Volumen? volumen_por_ruta (string ruta) {
            foreach (var u in unidades.data) foreach (var v in u.volumenes.data) if (v.ruta == ruta) return v;
            return null;
        }

        /** Por /dev/sdb1, sdb1 o la ruta de udisks: para las órdenes de prueba. */
        public Object? buscar (string quien) {
            var k = Path.get_basename (quien);
            foreach (var u in unidades.data) {
                if (u.nombre_kernel == k || u.ruta_bloque == quien) return u;
                foreach (var v in u.volumenes.data) if (v.nombre_kernel == k || v.ruta == quien) return v;
            }
            return null;
        }

        // ---- las órdenes -----------------------------------------------------------------------------------------

        Variant opciones (HashTable<string, Variant>? extra = null) {
            var b = new VariantBuilder (new VariantType ("a{sv}"));
            if (Guardas.solo_loop) b.add ("{sv}", "auth.no_user_interaction", new Variant.boolean (true));
            if (extra != null) extra.foreach ((k, v) => { b.add ("{sv}", k, v); });
            return b.end ();
        }

        async Variant llamar (string ruta, string iface, string metodo, Variant? args, string? tipo) throws Error {
            if (bus == null) throw new IOError.NOT_CONNECTED ("Sin conexión con udisks.");
            var banderas = Guardas.solo_loop ? DBusCallFlags.NONE : DBusCallFlags.ALLOW_INTERACTIVE_AUTHORIZATION;
            return yield bus.call (UD, ruta, UD + "." + iface, metodo, args, tipo == null ? null : new VariantType (tipo),
                                   banderas, int.MAX, null);
        }

        /** La guarda de todas las órdenes. destructiva: borra datos (Erase, Partition) o los toca (First Aid). */
        public void revisar (Unidad u, bool destructiva) throws Error {
            if (Guardas.solo_loop && !u.es_loop)
                throw new IOError.PERMISSION_DENIED ("Modo de prueba (MINT_MACOS_DU_SOLO_LOOP): solo dispositivos loop, y %s no lo es.", u.dispositivo);
            if (destructiva && u.del_sistema)
                throw new IOError.PERMISSION_DENIED ("This operation can’t be performed, because “%s” holds the running system (%s).",
                                                     u.nombre, u.por_que_del_sistema);
        }

        /** El texto de la Mac cuando no se puede desmontar: el volumen de arranque o el de la carpeta de inicio. */
        public static string? no_se_desmonta (Volumen v) {
            var m = v.montaje_del_sistema ();
            if (m == "") return null;
            if (m == "/home") return "This operation can’t be performed, because you can’t unmount the volume your home folder is on.";
            return "This operation can’t be performed, because you can’t unmount the startup volume.";
        }

        public async string montar (Volumen v) throws Error {
            revisar (v.unidad, false);
            detalle ("Mounting “%s”.".printf (v.nombre));
            var r = yield llamar (v.ruta, "Filesystem", "Mount", new Variant.tuple ({ opciones () }), "(s)");
            return r.get_child_value (0).get_string ();
        }

        public async void desmontar (Volumen v) throws Error {
            revisar (v.unidad, false);
            var no = no_se_desmonta (v);
            if (no != null) throw new IOError.BUSY ("%s", no);
            detalle ("Unmounting “%s”.".printf (v.nombre));
            yield llamar (v.ruta, "Filesystem", "Unmount", new Variant.tuple ({ opciones () }), null);
        }

        async void desmontar_todo (Unidad u) throws Error {
            foreach (var v in u.volumenes.data) if (v.montado) yield desmontar (v);
        }

        public async void expulsar (Unidad u) throws Error {
            revisar (u, false);
            if (u.del_sistema) throw new IOError.BUSY ("This operation can’t be performed, because you can’t unmount the startup volume.");
            yield desmontar_todo (u);
            if (u.es_loop) {
                yield llamar (u.ruta_bloque, "Loop", "Delete", new Variant.tuple ({ opciones () }), null);
                return;
            }
            if (u.ruta_drive == "/") return;
            if (u.expulsable) {
                try {
                    yield llamar (u.ruta_drive, "Drive", "Eject", new Variant.tuple ({ opciones () }), null);
                } catch (Error e) {
                    if (!u.puede_apagar) throw e;
                }
            }
            if (u.puede_apagar) yield llamar (u.ruta_drive, "Drive", "PowerOff", new Variant.tuple ({ opciones () }), null);
        }

        public async bool puede (string metodo, string tipo) {
            var clave = metodo + ":" + tipo;
            if (capacidades.contains (clave)) return capacidades.lookup (clave);
            bool si = false;
            try {
                var r = yield llamar (UD_GESTOR, "Manager", metodo, new Variant.tuple ({ new Variant.string (tipo) }), "((bs))");
                si = r.get_child_value (0).get_child_value (0).get_boolean ();
            } catch (Error e) {
                si = metodo == "CanFormat";       // udisks viejo sin CanFormat: que lo diga Format
            }
            capacidades.insert (clave, si);
            return si;
        }

        HashTable<string, Variant> opciones_formato (string formato, string nombre) {
            var o = new HashTable<string, Variant> (str_hash, str_equal);
            if (formato == "empty") return o;      // sin sistema de archivos (las pruebas con loop de verdad): sin nombre
            o.insert ("label", new Variant.string (Formatos.ajustar_nombre (formato, nombre)));
            // ext4 recién hecho es de root: que sea del usuario que lo borró, como un disco de la Mac.
            if (formato == "ext4") o.insert ("take-ownership", new Variant.boolean (true));
            return o;
        }

        /** Erase de un volumen: el mismo lugar, otro sistema de archivos. */
        public async void borrar_volumen (Volumen v, string nombre, string formato) throws Error {
            revisar (v.unidad, true);
            if (v.montaje_del_sistema () != "") throw new IOError.PERMISSION_DENIED ("This operation can’t be performed, because you can’t unmount the startup volume.");
            if (v.montado) yield desmontar (v);
            detalle ("Creating “%s” (%s) on %s.".printf (nombre, Formatos.nombre (formato), v.dispositivo));
            var o = opciones_formato (formato, nombre);
            if (v.es_particion) o.insert ("update-partition-type", new Variant.boolean (true));
            yield llamar (v.ruta, "Block", "Format", new Variant.tuple ({ new Variant.string (formato), opciones (o) }), null);
            detalle ("Operation successful.");
        }

        /** Erase del disco entero: tabla nueva (GUID o MBR) y una sola partición con todo el espacio. */
        public async void borrar_disco (Unidad u, string nombre, string formato, string esquema) throws Error {
            revisar (u, true);
            yield desmontar_todo (u);
            detalle ("Creating the %s on %s.".printf (Formatos.nombre_esquema (esquema), u.dispositivo));
            yield llamar (u.ruta_bloque, "Block", "Format", new Variant.tuple ({ new Variant.string (esquema), opciones () }), null);
            yield esperar_tabla (u.ruta_bloque);
            // 1 MiB al principio y otro al final (la copia de la tabla GUID): lo mismo que dejan Disks y fdisk.
            uint64 tam = ((u.tamano - 2 * MIB) / MIB) * MIB;
            yield crear_particion (u, MIB, tam, nombre, formato, esquema);
            detalle ("Operation successful.");
        }

        /** Una tabla vacía (Partition en un disco sin tabla). */
        public async void crear_tabla (Unidad u, string esquema) throws Error {
            revisar (u, true);
            yield desmontar_todo (u);
            detalle ("Creating the %s on %s.".printf (Formatos.nombre_esquema (esquema), u.dispositivo));
            yield llamar (u.ruta_bloque, "Block", "Format", new Variant.tuple ({ new Variant.string (esquema), opciones () }), null);
            yield esperar_tabla (u.ruta_bloque);
        }

        /** udisks contesta Format antes de que aparezca la interfaz PartitionTable: se espera a verla (hasta 10 s). */
        async void esperar_tabla (string ruta) throws Error {
            for (int i = 0; i < 40; i++) {
                yield refrescar ();
                var o = objetos.lookup (ruta);
                if (o != null && o.tiene ("PartitionTable")) return;
                Timeout.add (250, esperar_tabla.callback);
                yield;
            }
            throw new IOError.TIMED_OUT ("The partition map did not appear on %s.", ruta);
        }

        public async string crear_particion (Unidad u, uint64 inicio, uint64 tamano, string nombre, string formato, string? esquema = null) throws Error {
            revisar (u, true);
            var tabla = esquema ?? u.esquema;
            var nombre_gpt = tabla == "gpt" ? Formatos.ajustar_nombre (formato, nombre) : "";
            detalle ("Adding “%s” (%s, %s).".printf (nombre, Formatos.nombre (formato), Formatos.tamano (tamano)));
            var r = yield llamar (u.ruta_bloque, "PartitionTable", "CreatePartitionAndFormat", new Variant.tuple ({
                new Variant.uint64 (inicio), new Variant.uint64 (tamano),
                new Variant.string (Formatos.tipo_particion (formato, tabla)), new Variant.string (nombre_gpt),
                opciones (), new Variant.string (formato), opciones (opciones_formato (formato, nombre)) }), "(o)");
            return r.get_child_value (0).get_string ();
        }

        public async void borrar_particion (Volumen v) throws Error {
            revisar (v.unidad, true);
            if (v.montado) yield desmontar (v);
            detalle ("Deleting “%s”.".printf (v.nombre));
            yield llamar (v.ruta, "Partition", "Delete", new Variant.tuple ({ opciones () }), null);
        }

        /** First Aid: desmonta, revisa, repara si hace falta y vuelve a montar. Devuelve si quedó sano. */
        public async bool primeros_auxilios (Volumen v) throws Error {
            revisar (v.unidad, false);
            if (v.montaje_del_sistema () != "")
                throw new IOError.BUSY ("First Aid found corruption that needs to be repaired. To repair the startup volume, run First Aid from Recovery. Click Done to continue.");
            if (!yield puede ("CanCheck", v.tipo_fs)) throw new IOError.NOT_SUPPORTED ("This disk’s file system does not support First Aid.");
            bool estaba = v.montado;
            if (estaba) yield desmontar (v);
            detalle ("Checking file system on %s (%s).".printf (v.dispositivo, Formatos.nombre (v.tipo_fs)));
            var r = yield llamar (v.ruta, "Filesystem", "Check", new Variant.tuple ({ opciones () }), "(b)");
            bool sano = r.get_child_value (0).get_boolean ();
            if (sano) detalle ("The volume %s appears to be OK.".printf (v.nombre));
            else if (yield puede ("CanRepair", v.tipo_fs)) {
                detalle ("Repairing file system on %s.".printf (v.dispositivo));
                var rr = yield llamar (v.ruta, "Filesystem", "Repair", new Variant.tuple ({ opciones () }), "(b)");
                sano = rr.get_child_value (0).get_boolean ();
                detalle (sano ? "The volume %s was repaired successfully.".printf (v.nombre) : "The volume %s could not be repaired.".printf (v.nombre));
            } else detalle ("The volume %s needs repair, and its file system can’t be repaired here.".printf (v.nombre));
            if (estaba) {
                yield refrescar ();
                var otra = volumen_por_ruta (v.ruta);
                if (otra != null && !otra.montado) yield montar (otra);
            }
            return sano;
        }

        /** Los huecos libres de la tabla (de más de 1 MiB), para Partition. */
        public Hueco[] huecos (Unidad u) {
            Hueco[] res = {};
            uint64 cursor = MIB;
            uint64 fin = u.esquema == "gpt" ? u.tamano - MIB : u.tamano;
            foreach (var v in u.volumenes.data) {
                if (!v.es_particion) continue;
                if (v.desplazamiento > cursor + MIB) res += Hueco () { inicio = cursor, tamano = v.desplazamiento - cursor };
                cursor = v.desplazamiento + v.tamano;
            }
            if (fin > cursor + MIB) res += Hueco () { inicio = cursor, tamano = ((fin - cursor) / MIB) * MIB };
            return res;
        }
    }
}
