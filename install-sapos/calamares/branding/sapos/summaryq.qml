/* Installation Type (PackageSelection.bundle de 10.15.8, verificado):
     «Standard Install on “<disco>”»
     «This will take <tamaño> of space on your computer.»
     «Click Install to perform a standard installation of this software on the disk “<disco>”.»
   y el botón Install (calamares-navigation.qml). El disco sale del resumen del módulo partition («Erase disk
   <strong>/dev/sda</strong> (<modelo>) and install sapOS.»), el tamaño de casper/filesystem.size de la ISO.
   Debajo, lo que se escogió en los otros pasos (config.summaryModel), en letra chica. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Controls 2.15

Pagina {
    id: pagina
    titulo: "Standard Install on “" + disco + "”"

    property string disco: "this computer"
    property string espacio: ""

    Estilo { id: e }

    function buscarDisco() {
        for (var i = 0; i < resumen.count; i++) {
            var m = /<strong>([^<]+)<\/strong>\s*\(([^)]+)\)/.exec(resumen.itemAt(i) ? resumen.itemAt(i).mensaje : "")
            if (m) { pagina.disco = m[2].trim() || m[1]; return }
        }
    }

    Component.onCompleted: {
        var x = new XMLHttpRequest()
        x.open("GET", "file:///cdrom/casper/filesystem.size")
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE) return
            var b = parseInt(x.responseText)
            // Como la Mac: GB de 1000.
            if (b > 0) pagina.espacio = (b / 1e9).toFixed(1).replace(/\.0$/, "") + " GB"
        }
        x.send()
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 14
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: e.tamano
            visible: pagina.espacio !== ""
            text: "This will take " + pagina.espacio + " of space on your computer."
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: e.tamano
            text: "Click Install to perform a standard installation of this software on the disk “" + pagina.disco + "”."
        }
    }

    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: 4
        Repeater {
            id: resumen
            model: config.summaryModel
            onItemAdded: pagina.buscarDisco()
            Text {
                property string mensaje: message
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                font.family: e.letra
                font.pixelSize: 11
                color: e.textoApagado
                text: message
            }
        }
    }
}
