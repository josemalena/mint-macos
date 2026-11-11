#!/usr/bin/env python3
"""
Un udisks2 de mentira, en un bus propio, para probar Disk Utility sin tocar un disco de verdad.

    dbus-daemon --session --print-address --fork   →  DIR
    python3 -I udisks-falso.py DIR &
    MINT_MACOS_DU_BUS=DIR mac-disk-utility …

Por qué no se prueba con loop de verdad lo que crea sistemas de archivos: gvfs automonta los loop que el usuario armó
(gvfsudisks2volume.c, «Also automount loop devices set up by the user himself»), y csd-automount los monta y abre una ventana
de Fynder en la pantalla de quien esté sentado. Con loop de verdad solo se prueba lo que no deja un sistema de archivos
(pruebas/correr.sh).

Lo que hay al empezar (ESCENARIO): sda interno (el nombre del disco del sistema real, para que la guarda lo marque), sdb
interno con APFS, sdz por USB con MBR, y tres loop: loop50 con GPT y una partición ext4, loop51 vacío, loop52 exFAT sin tabla.
"""
import sys
from gi.repository import Gio, GLib

UD = "org.freedesktop.UDisks2"
RAIZ = "/org/freedesktop/UDisks2"
MIB = 1048576

XML = """
<node>
 <interface name="org.freedesktop.DBus.ObjectManager">
  <method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>
  <signal name="InterfacesAdded"><arg type="o"/><arg type="a{sa{sv}}"/></signal>
  <signal name="InterfacesRemoved"><arg type="o"/><arg type="as"/></signal>
 </interface>
 <interface name="org.freedesktop.UDisks2.Manager">
  <method name="CanFormat"><arg type="s" direction="in"/><arg type="(bs)" direction="out"/></method>
  <method name="CanCheck"><arg type="s" direction="in"/><arg type="(bs)" direction="out"/></method>
  <method name="CanRepair"><arg type="s" direction="in"/><arg type="(bs)" direction="out"/></method>
 </interface>
 <interface name="org.freedesktop.UDisks2.Block">
  <method name="Format"><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/></method>
 </interface>
 <interface name="org.freedesktop.UDisks2.Filesystem">
  <method name="Mount"><arg type="a{sv}" direction="in"/><arg type="s" direction="out"/></method>
  <method name="Unmount"><arg type="a{sv}" direction="in"/></method>
  <method name="Check"><arg type="a{sv}" direction="in"/><arg type="b" direction="out"/></method>
  <method name="Repair"><arg type="a{sv}" direction="in"/><arg type="b" direction="out"/></method>
 </interface>
 <interface name="org.freedesktop.UDisks2.PartitionTable">
  <method name="CreatePartitionAndFormat">
   <arg type="t" direction="in"/><arg type="t" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/>
   <arg type="a{sv}" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/>
  </method>
 </interface>
 <interface name="org.freedesktop.UDisks2.Partition">
  <method name="Delete"><arg type="a{sv}" direction="in"/></method>
 </interface>
 <interface name="org.freedesktop.UDisks2.Drive">
  <method name="Eject"><arg type="a{sv}" direction="in"/></method>
  <method name="PowerOff"><arg type="a{sv}" direction="in"/></method>
 </interface>
 <interface name="org.freedesktop.UDisks2.Drive.Ata"/>
 <interface name="org.freedesktop.UDisks2.Loop">
  <method name="Delete"><arg type="a{sv}" direction="in"/></method>
 </interface>
</node>
"""
NODO = Gio.DBusNodeInfo.new_for_xml(XML)
INFO = {i.name: i for i in NODO.interfaces}

# ruta → {interfaz → {propiedad → GLib.Variant}}
objetos = {}
registros = {}          # ruta → [id de register_object]
bus = None
llamadas = []           # el registro de lo que se pidió, para las pruebas
danados = set()         # los volúmenes que First Aid encuentra dañados (--dañado)


def v(t, x):
    return GLib.Variant(t, x)


def bloque(nombre, tam, drive="/", usage="", tipo="", label="", uuid=""):
    return {
        "Device": v("ay", ("/dev/" + nombre).encode() + b"\0"),
        "PreferredDevice": v("ay", ("/dev/" + nombre).encode() + b"\0"),
        "Size": v("t", tam), "Drive": v("o", drive), "ReadOnly": v("b", False),
        "HintIgnore": v("b", False), "IdUsage": v("s", usage), "IdType": v("s", tipo),
        "IdVersion": v("s", ""), "IdLabel": v("s", label), "IdUUID": v("s", uuid),
    }


def fs(montajes=()):
    return {"MountPoints": v("aay", [m.encode() + b"\0" for m in montajes])}


def disco(nombre, tam, modelo, bus_conexion, removible, esquema=None, ata=True):
    drive = RAIZ + "/drives/" + nombre.upper()
    objetos[drive] = {UD + ".Drive": {
        "Vendor": v("s", ""), "Model": v("s", modelo), "ConnectionBus": v("s", bus_conexion),
        "Removable": v("b", removible), "MediaRemovable": v("b", removible), "Ejectable": v("b", removible),
        "CanPowerOff": v("b", removible), "Optical": v("b", False), "RotationRate": v("i", 0 if ata else -1)}}
    if ata:
        objetos[drive][UD + ".Drive.Ata"] = {"SmartSupported": v("b", True), "SmartFailing": v("b", False)}
    ruta = RAIZ + "/block_devices/" + nombre
    objetos[ruta] = {UD + ".Block": bloque(nombre, tam, drive)}
    if esquema:
        objetos[ruta][UD + ".PartitionTable"] = {"Type": v("s", esquema)}
    return ruta


def loop(nombre, tam, archivo, esquema=None):
    ruta = RAIZ + "/block_devices/" + nombre
    objetos[ruta] = {UD + ".Block": bloque(nombre, tam),
                     UD + ".Loop": {"BackingFile": v("ay", archivo.encode() + b"\0"), "SetupByUID": v("u", 1000)}}
    if esquema:
        objetos[ruta][UD + ".PartitionTable"] = {"Type": v("s", esquema)}
    return ruta


def particion(tabla, n, inicio, tam, tipo="", label="", montajes=None, ptype=""):
    base = tabla.rsplit("/", 1)[1]
    nombre = base + ("p%d" % n if base.startswith("loop") or base[-1].isdigit() else "%d" % n)
    ruta = RAIZ + "/block_devices/" + nombre
    usage = "filesystem" if tipo else ""
    objetos[ruta] = {UD + ".Block": bloque(nombre, tam, objetos[tabla][UD + ".Block"]["Drive"].unpack(), usage, tipo, label, "uuid-" + nombre),
                     UD + ".Partition": {"Number": v("u", n), "Offset": v("t", inicio), "Size": v("t", tam), "Type": v("s", ptype),
                                         "Name": v("s", ""), "Table": v("o", tabla), "IsContainer": v("b", False)}}
    if tipo and tipo != "swap":
        objetos[ruta][UD + ".Filesystem"] = fs(montajes or [])
    return ruta


def escenario():
    objetos[RAIZ + "/Manager"] = {UD + ".Manager": {"Version": v("s", "2.10.1-falso")}}
    sda = disco("sda", 120034123776, "TK0120GDJXT", "", False, "gpt")
    particion(sda, 1, MIB, 512 * MIB, "vfat", "EFI", ["/boot/efi"])
    particion(sda, 2, 513 * MIB, 119000000000, "ext4", "Mint", ["/"])
    sdb = disco("sdb", 500107862016, "WDC WDS500G2B0A-00SM50", "", False, "gpt")
    particion(sdb, 1, 20480, 209715200, "vfat", "EFI")
    particion(sdb, 2, 209735680, 499763888128, "apfs", "Macintosh HD")
    sdz = disco("sdz", 32017047552, "SanDisk Ultra", "usb", True, "dos", ata=False)
    particion(sdz, 1, MIB, 32015998976, "vfat", "SANDISK", ["/media/falso/SANDISK"])
    l50 = loop("loop50", 2 * 1024 * MIB, "/home/prueba/prueba-a.img", "gpt")
    particion(l50, 1, MIB, 1024 * MIB, "ext4", "Datos", ptype="0fc63daf-8483-4772-8e79-3d69d8477de4")
    loop("loop51", 1024 * MIB, "/home/prueba/prueba-b.img")
    l52 = loop("loop52", 512 * MIB, "/home/prueba/memoria.img")
    objetos[l52][UD + ".Block"].update(IdUsage=v("s", "filesystem"), IdType=v("s", "exfat"), IdLabel=v("s", "MEMORIA"))
    objetos[l52][UD + ".Filesystem"] = fs(["/media/falso/MEMORIA"])


def poner(ruta, iface, **props):
    objetos[ruta][UD + "." + iface].update(props)
    cambio = GLib.Variant("(sa{sv}as)", (UD + "." + iface, props, []))
    bus.emit_signal(None, ruta, "org.freedesktop.DBus.Properties", "PropertiesChanged", cambio)


def publicar(ruta):
    ids = []
    for iface in objetos[ruta]:
        corto = iface
        info = INFO.get(corto)
        if info is None:
            continue
        ids.append(bus.register_object(ruta, info, al_llamar, al_leer, None))
    registros[ruta] = ids
    args = GLib.Variant("(oa{sa{sv}})", (ruta, objetos[ruta]))
    bus.emit_signal(None, RAIZ, "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", args)


def retirar(ruta):
    for i in registros.pop(ruta, []):
        bus.unregister_object(i)
    ifaces = list(objetos.pop(ruta, {}).keys())
    bus.emit_signal(None, RAIZ, "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved", GLib.Variant("(oas)", (ruta, ifaces)))


def agregar_iface(ruta, iface, props):
    objetos[ruta][UD + "." + iface] = props
    for i in registros.pop(ruta, []):
        bus.unregister_object(i)
    ids = []
    for nombre in objetos[ruta]:
        if nombre in INFO:
            ids.append(bus.register_object(ruta, INFO[nombre], al_llamar, al_leer, None))
    registros[ruta] = ids
    bus.emit_signal(None, RAIZ, "org.freedesktop.DBus.ObjectManager", "InterfacesAdded",
                    GLib.Variant("(oa{sa{sv}})", (ruta, {UD + "." + iface: props})))


def quitar_iface(ruta, iface):
    if objetos[ruta].pop(UD + "." + iface, None) is not None:
        bus.emit_signal(None, RAIZ, "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved",
                        GLib.Variant("(oas)", (ruta, [UD + "." + iface])))


def particiones_de(tabla):
    return [r for r, o in objetos.items() if UD + ".Partition" in o and o[UD + ".Partition"]["Table"].unpack() == tabla]


def formatear(ruta, tipo, opciones):
    label = opciones.get("label", "")
    if tipo in ("gpt", "dos"):
        for p in particiones_de(ruta):
            retirar(p)
        quitar_iface(ruta, "Filesystem")
        poner(ruta, "Block", IdUsage=v("s", ""), IdType=v("s", ""), IdLabel=v("s", ""))
        if UD + ".PartitionTable" in objetos[ruta]:
            poner(ruta, "PartitionTable", Type=v("s", tipo))
        else:
            agregar_iface(ruta, "PartitionTable", {"Type": v("s", tipo)})
        return
    if UD + ".Filesystem" in objetos[ruta] and objetos[ruta][UD + ".Filesystem"]["MountPoints"].unpack():
        raise GLib.Error("org.freedesktop.UDisks2.Error.DeviceBusy: Device is mounted")
    if tipo == "empty":
        quitar_iface(ruta, "Filesystem")
        poner(ruta, "Block", IdUsage=v("s", ""), IdType=v("s", ""), IdLabel=v("s", ""))
        return
    poner(ruta, "Block", IdUsage=v("s", "filesystem"), IdType=v("s", tipo), IdLabel=v("s", label), IdUUID=v("s", "uuid-nuevo"))
    if UD + ".Filesystem" not in objetos[ruta]:
        agregar_iface(ruta, "Filesystem", fs())


def al_llamar(conexion, remitente, ruta, iface, metodo, params, invocacion):
    a = params.unpack()
    llamadas.append((ruta.rsplit("/", 1)[1], iface.rsplit(".", 1)[1], metodo, a))
    print("udisks-falso:", ruta.rsplit("/", 1)[1], metodo, a, flush=True)
    try:
        if iface == "org.freedesktop.DBus.ObjectManager":
            invocacion.return_value(GLib.Variant("(a{oa{sa{sv}}})", (objetos,)))
        elif iface == UD + ".Manager":
            invocacion.return_value(GLib.Variant("((bs))", ((True, ""),)))
        elif metodo == "Format":
            formatear(ruta, a[0], a[1])
            invocacion.return_value(None)
        elif metodo == "Mount":
            label = objetos[ruta][UD + ".Block"]["IdLabel"].unpack() or ruta.rsplit("/", 1)[1]
            punto = "/media/falso/" + label
            poner(ruta, "Filesystem", MountPoints=v("aay", [punto.encode() + b"\0"]))
            invocacion.return_value(GLib.Variant("(s)", (punto,)))
        elif metodo == "Unmount":
            poner(ruta, "Filesystem", MountPoints=v("aay", []))
            invocacion.return_value(None)
        elif metodo == "Check":
            if objetos[ruta][UD + ".Filesystem"]["MountPoints"].unpack():
                raise GLib.Error("org.freedesktop.UDisks2.Error.DeviceBusy: Device is mounted")
            invocacion.return_value(GLib.Variant("(b)", (ruta not in danados,)))
        elif metodo == "Repair":
            danados.discard(ruta)
            invocacion.return_value(GLib.Variant("(b)", (True,)))
        elif metodo == "CreatePartitionAndFormat":
            inicio, tam, ptype, nombre, _o, formato, fopc = a
            tabla_tam = objetos[ruta][UD + ".Block"]["Size"].unpack()
            if tam == 0:
                tam = tabla_tam - inicio - MIB
            for p in particiones_de(ruta):
                po = objetos[p][UD + ".Partition"]
                pi, pt = po["Offset"].unpack(), po["Size"].unpack()
                if inicio < pi + pt and pi < inicio + tam:
                    raise GLib.Error("org.freedesktop.UDisks2.Error.Failed: overlaps an existing partition")
            n = 1 + max([objetos[p][UD + ".Partition"]["Number"].unpack() for p in particiones_de(ruta)] + [0])
            nueva = particion(ruta, n, inicio, tam, "", "", ptype=ptype)
            publicar(nueva)
            formatear(nueva, formato, fopc)
            invocacion.return_value(GLib.Variant("(o)", (nueva,)))
        elif metodo == "Delete" and iface == UD + ".Partition":
            if objetos[ruta].get(UD + ".Filesystem", {}).get("MountPoints", v("aay", [])).unpack():
                raise GLib.Error("org.freedesktop.UDisks2.Error.DeviceBusy: Device is mounted")
            retirar(ruta)
            invocacion.return_value(None)
        elif metodo in ("Eject", "PowerOff", "Delete"):
            discos = [r for r, o in objetos.items() if UD + ".Block" in o and (o[UD + ".Block"]["Drive"].unpack() == ruta or r == ruta)
                      and UD + ".Partition" not in o]
            for d in discos:
                for p in particiones_de(d):
                    retirar(p)
                retirar(d)
            if ruta in objetos:
                retirar(ruta)
            invocacion.return_value(None)
        else:
            invocacion.return_dbus_error("org.freedesktop.UDisks2.Error.NotSupported", metodo)
    except GLib.Error as e:
        nombre, _, msj = e.message.partition(": ")
        invocacion.return_dbus_error(nombre if "." in nombre else "org.freedesktop.UDisks2.Error.Failed", msj or e.message)


def al_leer(conexion, remitente, ruta, iface, prop):
    return objetos.get(ruta, {}).get(iface, {}).get(prop)


def main():
    global bus
    bus = Gio.DBusConnection.new_for_address_sync(
        sys.argv[1], Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
    escenario()
    bus.register_object(RAIZ, INFO["org.freedesktop.DBus.ObjectManager"], al_llamar, None, None)
    for r in list(objetos):
        publicar(r)
    if "--dañado" in sys.argv:
        danados.add(RAIZ + "/block_devices/loop50p1")
    Gio.bus_own_name_on_connection(bus, UD, Gio.BusNameOwnerFlags.NONE, None, None)
    print("udisks-falso: listo en", sys.argv[1], flush=True)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
