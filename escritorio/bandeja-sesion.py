#!/usr/bin/python3
# mint-macos: xapp-sn-watcher (la bandeja de StatusNotifier: Wi-Fi, Bluetooth…) con el registro que le falta.
# xapps-common lo arranca en la fase Panel de cinnamon-session, y en cada entrada de la MacBook y de la Mac mini la
# sesión anota «Application 'xapp-sn-watcher.desktop' failed to register before timeout» (también en
# linuxmint/cinnamon#13740): espera los 30 s de CSM_MANAGER_PHASE_TIMEOUT antes de la fase Application, y el fondo, el
# Dock y todo lo demás salen 30 s tarde. Solo, con un SessionManager falso, el watcher sí llama a RegisterClient con
# su DESKTOP_AUTOSTART_ID; por qué en la sesión no llega, hipótesis. Esto lo arranca con el mismo id y, en cuanto tiene
# org.kde.StatusNotifierWatcher en el bus (o a los TOPE_S), registra la app por él; si el watcher ya lo hizo, la
# sesión contesta AlreadyRegistered y no pasa nada. Así la fase Application empieza con la bandeja lista (los íconos no
# caen al XEmbed de respaldo) y no 30 s después. Se queda vivo mientras viva el watcher y contesta al cierre de sesión.
# Lo pone /etc/xdg/xdg-cinnamon/autostart/xapp-sn-watcher.desktop (instalar.sh, modo sistema), que tapa el de
# /etc/xdg/autostart sin tocarlo: cinnamon-session toma el primero que encuentra con ese nombre.
import os
import signal
import subprocess
import sys

from gi.repository import Gio, GLib

WATCHER = "/usr/lib/x86_64-linux-gnu/xapps/xapp-sn-watcher"
NOMBRE = "org.kde.StatusNotifierWatcher"
TOPE_S = 10  # si no aparece en el bus, se registra igual: la sesión no espera más por él

id_arranque = os.environ.get("DESKTOP_AUTOSTART_ID", "")
hijo = subprocess.Popen([WATCHER] + sys.argv[1:])
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
lazo = GLib.MainLoop()
cliente = None


def responder(_con, _rem, ruta, _iface, senal, _params, _datos):
    if senal in ("QueryEndSession", "EndSession"):
        bus.call_sync("org.gnome.SessionManager", ruta, "org.gnome.SessionManager.ClientPrivate",
                      "EndSessionResponse", GLib.Variant("(bs)", (True, "")), None,
                      Gio.DBusCallFlags.NONE, -1, None)
    if senal in ("EndSession", "Stop"):
        hijo.terminate()
        lazo.quit()


def registrar(*_):
    global cliente
    if cliente is not None:
        return False
    try:
        r = bus.call_sync("org.gnome.SessionManager", "/org/gnome/SessionManager", "org.gnome.SessionManager",
                          "RegisterClient", GLib.Variant("(ss)", ("xapp-sn-watcher.desktop", id_arranque)),
                          GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, -1, None)
        cliente = r.unpack()[0]
        bus.signal_subscribe("org.gnome.SessionManager", "org.gnome.SessionManager.ClientPrivate", None,
                             cliente, None, Gio.DBusSignalFlags.NONE, responder, None)
    except GLib.Error as e:
        print(f"bandeja-sesion: no se registró: {e.message}", file=sys.stderr)
        cliente = ""
    return False


def hijo_vivo():
    if hijo.poll() is not None:
        lazo.quit()
        return False
    return True


def terminar():
    hijo.terminate()
    lazo.quit()
    return False


Gio.bus_watch_name_on_connection(bus, NOMBRE, Gio.BusNameWatcherFlags.NONE, registrar, None)
GLib.timeout_add_seconds(TOPE_S, registrar)
GLib.timeout_add(500, hijo_vivo)
GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, terminar)
lazo.run()
try:
    hijo.wait(timeout=3)
except subprocess.TimeoutExpired:
    hijo.kill()
sys.exit(hijo.returncode or 0)
