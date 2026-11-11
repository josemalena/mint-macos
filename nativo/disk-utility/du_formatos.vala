/*
 * Los nombres que enseña Disk Utility (los de la Mac salen de Localizable.strings de Disk Utility 10.15.8, en
 * referencias/disk-utility-catalina/) y lo que cada formato le pide a udisks.
 * ext4 no existe en la Mac: se llama «Linux Extended (Journaled)», como «Mac OS Extended (Journaled)» (ver DISENO.md).
 */
namespace Discos {
    public class Formatos {
        /** Los que se ofrecen en Erase y Partition, en ese orden. APFS y HFS+ solo se leen: no se crean. */
        public const string[] PARA_BORRAR = { "ext4", "exfat", "vfat" };
        public const string[] ESQUEMAS = { "gpt", "dos" };

        public static string nombre (string tipo) {
            switch (tipo) {
                case "ext4": return "Linux Extended (Journaled)";
                case "ext3": return "Linux Extended (Journaled)";
                case "ext2": return "Linux Extended";
                case "exfat": return "ExFAT";
                case "vfat": return "MS-DOS (FAT)";
                case "ntfs": return "Windows (NTFS)";
                case "hfsplus": return "Mac OS Extended (Journaled)";
                case "apfs": return "APFS";
                case "swap": return "Linux Swap";
                case "btrfs": return "Btrfs";
                case "xfs": return "XFS";
                case "iso9660": return "ISO 9660";
                case "udf": return "UDF";
                case "crypto_LUKS": return "Encrypted (LUKS)";
                case "": return "Free Space";
                default: return tipo.up ();
            }
        }

        public static string nombre_esquema (string esquema) {
            switch (esquema) {
                case "gpt": return "GUID Partition Map";
                case "dos": return "Master Boot Record";
                case "apm": return "Apple Partition Map";
                default: return "None";
            }
        }

        /** El nombre que cabe en cada formato: FAT, 11 caracteres en mayúsculas; exFAT, 15; ext4, 16 bytes. */
        public static string ajustar_nombre (string formato, string nombre) {
            var n = nombre.strip ();
            if (n == "") n = "Untitled";
            switch (formato) {
                case "vfat": return recortar (n.up (), 11);
                case "exfat": return recortar (n, 15);
                default: return recortar (n, 16);
            }
        }

        public static int largo_maximo (string formato) {
            switch (formato) {
                case "vfat": return 11;
                case "exfat": return 15;
                default: return 16;
            }
        }

        /** Recorta a n bytes sin partir un carácter UTF-8. */
        static string recortar (string s, int n) {
            if (s.length <= n) return s;
            unichar c;
            int corte = 0, pos = 0;
            while (s.get_next_char (ref pos, out c)) {
                if (pos > n) break;
                corte = pos;
            }
            return s.substring (0, corte);
        }

        /** El tipo de partición que le corresponde al formato en cada tabla. */
        public static string tipo_particion (string formato, string esquema) {
            if (esquema == "gpt") {
                if (formato == "ext4") return "0fc63daf-8483-4772-8e79-3d69d8477de4";   // Linux filesystem data
                return "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7";                            // Microsoft basic data (FAT, exFAT)
            }
            if (formato == "ext4") return "0x83";
            if (formato == "exfat") return "0x07";
            return "0x0c";                                                                 // FAT32 con LBA
        }

        /** Los dueños (permisos de Unix): los sistemas de archivos de Linux y de la Mac los tienen; FAT, exFAT y NTFS no. */
        public static bool con_duenos (string tipo) {
            return tipo.has_prefix ("ext") || tipo == "btrfs" || tipo == "xfs" || tipo == "hfsplus" || tipo == "apfs";
        }

        /** Como la Mac: decimal (1 GB = 1000³), con dos decimales desde GB. */
        public static string tamano (uint64 b) {
            if (b >= 1000000000000) return "%.2f TB".printf (b / 1e12);
            if (b >= 1000000000) return "%.2f GB".printf (b / 1e9);
            if (b >= 1000000) return "%.1f MB".printf (b / 1e6);
            if (b >= 1000) return "%.0f KB".printf (b / 1e3);
            return "%llu bytes".printf (b);
        }

        /** «500,107,862,016 bytes»: los bytes exactos, con coma de miles, como en Info. */
        public static string bytes (uint64 b) {
            var s = b.to_string ();
            var r = new StringBuilder ();
            int n = s.length;
            for (int i = 0; i < n; i++) {
                if (i > 0 && (n - i) % 3 == 0) r.append_c (',');
                r.append_c (s[i]);
            }
            return r.str + " bytes";
        }
    }
}
