/* Installation: «Installing sapOS» y «Install time remaining: About N minutes» (Install.bundle de 10.15.8:
   PageTitle «Installing %@» y TIME_REMAINING «Install time remaining: %@»; los tiempos, del formato de
   IASTimeRemainingFormatter: «%@ minutes», «Less than %@», «a minute»; antes de saber, «Estimating time
   remaining…» de OSInstaller.framework: todo verificado). La barra de progreso de verdad es la de Calamares,
   debajo de esta presentación.
   El tiempo: lo largo es copiar el sistema (unpackfs). Se mide lo que el disco destino lleva escrito
   (/sys/class/block/<partición>/stat, sectores escritos) contra lo que ocupa el sistema (casper/filesystem.size
   de la ISO), y al ritmo de hasta ahora se calcula lo que falta, más una cola fija para lo de después
   (drivers, initramfs, GRUB). La cola de 120 s es hipótesis: medirla en la MacBook5,1.
   API 2 de la presentación (branding.desc: slideshowAPI 2): onActivate y onLeave. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15

Rectangle {
    id: presentacion
    property bool activatedInCalamares: false
    property string restante: "Estimating time remaining…"

    readonly property int colaSegundos: 120

    property real tamano: 0          // bytes del sistema a copiar
    property string particion: ""    // sda2, nvme0n1p2…
    property real escritoInicial: -1
    property real msInicial: 0
    property real msFinCopia: 0      // cuándo terminó de copiar (f ≥ 0.97)

    Estilo { id: e }
    color: e.fondo

    function leer(ruta, alLeer) {
        var x = new XMLHttpRequest()
        x.open("GET", "file://" + ruta)
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) alLeer(x.responseText || "") }
        x.send()
    }

    function buscarParticion() {
        var ps = Global.value("partitions")
        if (!ps) return
        for (var i = 0; i < ps.length; i++)
            if (ps[i].mountPoint === "/" && ps[i].device)
                presentacion.particion = ps[i].device.replace("/dev/", "")
    }

    function minutos(s) {
        if (s < 60) return "Less than a minute"
        var m = Math.ceil(s / 60)
        return "About " + (m === 1 ? "a minute" : m + " minutes")
    }

    function medir() {
        if (presentacion.particion === "") { buscarParticion(); return }
        leer("/sys/class/block/" + presentacion.particion + "/stat", function(t) {
            var campos = t.trim().split(/\s+/)
            if (campos.length < 7) return
            var escrito = parseFloat(campos[6]) * 512
            var ahora = Date.now()
            if (presentacion.escritoInicial < 0) { presentacion.escritoInicial = escrito; presentacion.msInicial = ahora; return }
            var f = presentacion.tamano > 0 ? Math.min(0.99, (escrito - presentacion.escritoInicial) / presentacion.tamano) : 0
            var pasados = (ahora - presentacion.msInicial) / 1000
            if (f < 0.03 || pasados < 20) return
            var falta
            if (f >= 0.97) {
                if (presentacion.msFinCopia === 0) presentacion.msFinCopia = ahora
                falta = Math.max(0, presentacion.colaSegundos - (ahora - presentacion.msFinCopia) / 1000)
            } else {
                falta = pasados * (1 - f) / f + presentacion.colaSegundos
            }
            presentacion.restante = "Install time remaining: " + minutos(falta)
        })
    }

    Timer {
        interval: 3000
        repeat: true
        running: presentacion.activatedInCalamares
        onTriggered: presentacion.medir()
    }

    function onActivate() {
        activatedInCalamares = true
        restante = "Estimating time remaining…"
        escritoInicial = -1
        msFinCopia = 0
        leer("/cdrom/casper/filesystem.size", function(t) { presentacion.tamano = parseFloat(t) || 0 })
    }
    function onLeave() { activatedInCalamares = false }

    Pagina {
        anchors.fill: parent
        titulo: "Installing sapOS"

        Image {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -30
            width: 128; height: 128
            fillMode: Image.PreserveAspectFit
            source: "logo.png"
            sourceSize.width: 256; sourceSize.height: 256
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 30 }
            font.family: e.letra
            font.pixelSize: e.tamano
            color: e.texto
            text: presentacion.restante
        }
    }
}
