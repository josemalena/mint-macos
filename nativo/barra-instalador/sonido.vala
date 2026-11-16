/*
 * El sonido en la barra (Monterey): el parlante con sus ondas, y el menú con «Sound», el deslizador del volumen, las
 * salidas («Output») y «Sound Preferences…». Habla con PipeWire por pactl (pipewire-pulse); los cambios llegan por
 * «pactl subscribe», así el ícono sigue a las teclas de volumen y a cualquier otro programa.
 */
namespace Barra {

    string? correr (string[] cmd) {
        try {
            string salida;
            int estado;
            Process.spawn_sync (null, cmd, null, SpawnFlags.SEARCH_PATH | SpawnFlags.STDERR_TO_DEV_NULL, null, out salida, null, out estado);
            return estado == 0 ? salida : null;
        } catch (SpawnError e) { return null; }
    }

    public class Salida : Object {
        public string nombre;
        public string descripcion;
    }

    public class Sonido : Object {
        public int volumen { get; private set; default = 0; }
        public bool mudo { get; private set; default = false; }
        public signal void cambio ();

        public Sonido () {
            leer ();
            escuchar ();
        }

        public void leer () {
            int v = volumen; bool m = mudo;
            var s = correr ({ "pactl", "get-sink-volume", "@DEFAULT_SINK@" });
            if (s != null) {
                // «Volume: front-left: 26214 /  40% / …»: el primer porcentaje.
                var i = s.index_of ("%");
                if (i > 0) {
                    var j = i - 1;
                    while (j > 0 && s[j - 1].isdigit ()) j--;
                    v = int.parse (s.substring (j, i - j));
                }
            }
            var mu = correr ({ "pactl", "get-sink-mute", "@DEFAULT_SINK@" });
            if (mu != null) m = mu.contains ("yes");
            if (v != volumen || m != mudo) { volumen = v; mudo = m; cambio (); }
        }

        /* pactl subscribe: una línea por cada cambio; solo interesan los de las salidas y el servidor. */
        void escuchar () {
            try {
                // Con --pdeathsig: muere con la barra. Si no, quedaba vivo al cerrar la sesión y la sesión se quedaba en
                // «closing» (15-11).
                string[] cmd = { "setpriv", "--pdeathsig", "TERM", "pactl", "subscribe" };
                int salida;
                Pid pid;
                Process.spawn_async_with_pipes (null, cmd, null, SpawnFlags.SEARCH_PATH | SpawnFlags.DO_NOT_REAP_CHILD, null, out pid, null, out salida, null);
                var canal = new IOChannel.unix_new (salida);
                canal.add_watch (IOCondition.IN | IOCondition.HUP, (c, cond) => {
                    if ((cond & IOCondition.HUP) != 0) {
                        Timeout.add_seconds (5, () => { escuchar (); return Source.REMOVE; });
                        return false;
                    }
                    string linea; size_t n;
                    try { c.read_line (out linea, out n, null); } catch (Error e) { return false; }
                    if (linea != null && (linea.contains ("sink") || linea.contains ("server"))) leer ();
                    return true;
                });
                ChildWatch.add (pid, (p, e) => Process.close_pid (p));
            } catch (SpawnError e) { debug ("pactl subscribe: %s", e.message); }
        }

        /* Las teclas: +1 sube y -1 baja de a 1/16 (como la Mac), 0 silencia o vuelve a sonar. */
        public void paso (int dir) {
            leer ();
            if (dir == 0) {
                correr ({ "pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle" });
            } else {
                int v = (int) Math.round ((volumen + dir * 6.25) / 6.25) * 625 / 100;
                poner_volumen (v.clamp (0, 100));
            }
            leer ();
        }

        public void poner_volumen (int v) {
            correr ({ "pactl", "set-sink-volume", "@DEFAULT_SINK@", "%d%%".printf (v.clamp (0, 100)) });
            if (mudo && v > 0) correr ({ "pactl", "set-sink-mute", "@DEFAULT_SINK@", "0" });
        }

        /* Las salidas: «nombre\tdescripción» de pactl list sinks. */
        public List<Salida> salidas (out string? actual) {
            var lista = new List<Salida> ();
            var def = correr ({ "pactl", "get-default-sink" });
            actual = def != null ? def.strip () : null;
            var s = correr ({ "pactl", "list", "sinks" });
            if (s == null) return lista;
            Salida? x = null;
            foreach (var l in s.split ("\n")) {
                var t = l.strip ();
                if (t.has_prefix ("Name: ")) { x = new Salida (); x.nombre = t.substring (6); x.descripcion = x.nombre; lista.append (x); }
                else if (x != null && t.has_prefix ("Description: ")) x.descripcion = t.substring (13);
            }
            return lista;
        }

        public void elegir (Salida s) {
            correr ({ "pactl", "set-default-sink", s.nombre });
            leer ();
        }
    }

    public class MenuSonido : Desplegable {
        Sonido sonido;
        public MenuSonido (Sonido sonido) {
            base (280);
            this.sonido = sonido;
        }
        public override void antes_de_mostrar () {
            limpiar ();
            sonido.leer ();
            titulo ("Sound");
            var esc = deslizador (sonido.mudo ? 0 : sonido.volumen);
            esc.value_changed.connect (() => sonido.poner_volumen ((int) esc.get_value ()));
            seguir (esc, () => sonido.mudo ? 0 : sonido.volumen);
            string? actual;
            var lista = sonido.salidas (out actual);
            if (lista.length () > 0) {
                separador ();
                seccion ("Output");
                foreach (var s in lista) {
                    var esta = s;
                    fila (s.descripcion, () => sonido.elegir (esta), null, s.nombre == actual ? "✓" : null);
                }
            }
            separador ();
            fila ("Sound Preferences…", () => lanzar ({ "mac-settings", "sound" }));
        }
    }
}
