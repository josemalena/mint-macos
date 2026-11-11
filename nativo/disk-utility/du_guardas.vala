/*
 * Las guardas de Disk Utility, en el código y no solo en la interfaz:
 *   - el disco del sistema en marcha no se borra ni se particiona: el que tiene montado /, /boot, /boot/efi o /home, el de la
 *     memoria del sistema en vivo (/cdrom, /run/live/medium, /isodevice) y el de una swap activa. Se sigue por sysfs hasta el
 *     disco entero (partición → disco, y los «slaves» de LVM, LUKS o md), así que también vale con el sistema cifrado;
 *   - el modo de prueba (MINT_MACOS_DU_SOLO_LOOP=1, o --solo-loop) enseña y toca solo los dispositivos loop. Las pruebas corren
 *     siempre así, y además le piden a udisks que no abra la clave (auth.no_user_interaction).
 */
namespace Discos {
    public class Guardas : Object {
        /** Los puntos de montaje que hacen «del sistema» a su disco. */
        public const string[] MONTAJES_DEL_SISTEMA = { "/", "/boot", "/boot/efi", "/home", "/cdrom", "/run/live/medium", "/isodevice" };

        public static bool solo_loop = false;

        /** Los discos enteros (nombre del kernel: sda, nvme0n1, loop3) que no se pueden borrar ni particionar. */
        public static HashTable<string, string> discos_del_sistema () {
            var res = new HashTable<string, string> (str_hash, str_equal);
            string contenido;
            try {
                FileUtils.get_contents ("/proc/self/mountinfo", out contenido);
            } catch (FileError e) {
                warning ("mountinfo: %s", e.message);
                return res;
            }
            foreach (var linea in contenido.split ("\n")) {
                var c = linea.split (" ");
                if (c.length < 5) continue;
                var punto = desescapar (c[4]);
                if (!(punto in MONTAJES_DEL_SISTEMA)) continue;
                // c[2] es «mayor:menor»; 0:x son sistemas sin dispositivo (overlay del sistema en vivo, tmpfs)
                if (c[2].has_prefix ("0:")) continue;
                foreach (var d in discos_de ("/sys/dev/block/" + c[2])) res.insert (d, punto);
            }
            // La swap activa en una partición (la de archivo vive en un disco que ya se cuenta por su montaje)
            try {
                string swaps;
                FileUtils.get_contents ("/proc/swaps", out swaps);
                foreach (var linea in swaps.split ("\n")) {
                    var c = linea.split_set (" \t");
                    if (c.length < 2 || !c[0].has_prefix ("/dev/")) continue;
                    var nombre = Path.get_basename (realpath (c[0]) ?? c[0]);
                    foreach (var d in discos_de ("/sys/class/block/" + nombre)) res.insert (d, "swap");
                }
            } catch (FileError e) {}
            return res;
        }

        /** El disco entero (o los discos) debajo de un dispositivo de sysfs: partición → su disco; dm/md → sus «slaves». */
        static string[] discos_de (string ruta_sys) {
            string[] res = {};
            var real = realpath (ruta_sys);
            if (real == null) return res;
            var esclavos = Path.build_filename (real, "slaves");
            if (FileUtils.test (esclavos, FileTest.IS_DIR)) {
                try {
                    var dir = Dir.open (esclavos);
                    string? n;
                    bool alguno = false;
                    while ((n = dir.read_name ()) != null) {
                        alguno = true;
                        foreach (var d in discos_de ("/sys/class/block/" + n)) res += d;
                    }
                    if (alguno) return res;
                } catch (FileError e) {}
            }
            if (FileUtils.test (Path.build_filename (real, "partition"), FileTest.EXISTS))
                res += Path.get_basename (Path.get_dirname (real));
            else
                res += Path.get_basename (real);
            return res;
        }

        static string? realpath (string ruta) {
            return Posix.realpath (ruta);
        }

        /** mountinfo escapa los espacios y otros como \040. */
        static string desescapar (string s) {
            if (!s.contains ("\\")) return s;
            var b = new StringBuilder ();
            for (int i = 0; i < s.length; i++) {
                if (s[i] == '\\' && i + 3 < s.length) {
                    b.append_c ((char) ((s[i + 1] - '0') * 64 + (s[i + 2] - '0') * 8 + (s[i + 3] - '0')));
                    i += 3;
                } else b.append_c (s[i]);
            }
            return b.str;
        }

        public static void leer_entorno () {
            if (Environment.get_variable ("MINT_MACOS_DU_SOLO_LOOP") == "1") solo_loop = true;
        }
    }
}
