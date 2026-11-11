/* License: «Software License Agreement» y el texto (License.bundle de 10.15.8: PageTitle, verificado).
   El texto es /usr/share/sapos-instalador/licencia.txt, que arma el paquete sapos-instalador (la GPL-3 de
   mint-macos y lo de Linux Mint). Save… guarda una copia como en la Mac; Print… no va: en la sesión del
   instalador no hay impresoras (y un botón que no hace nada no se pone).
   El Continue de abajo baja la hoja «Agree» (calamares-navigation.qml, HojaLicencia.qml).
   Leer y guardar archivos desde QML necesita QML_XHR_ALLOW_FILE_READ/WRITE=1 (lo pone sapos-instalar). */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Dialogs 1.3

Pagina {
    id: pagina
    titulo: "Software License Agreement"

    property string licencia: ""

    Estilo { id: e }

    Component.onCompleted: {
        var x = new XMLHttpRequest()
        x.open("GET", "file:///usr/share/sapos-instalador/licencia.txt")
        x.onreadystatechange = function() {
            if (x.readyState === XMLHttpRequest.DONE)
                pagina.licencia = x.responseText || "sapOS is free software: Linux Mint with mint-macos, under the GNU General Public License, version 3."
        }
        x.send()
    }

    ScrollView {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: guardar.top; bottomMargin: 10 }
        clip: true
        TextArea {
            readOnly: true
            selectByMouse: true
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: 11
            text: pagina.licencia
            background: null
        }
    }

    BotonMac {
        id: guardar
        anchors { left: parent.left; bottom: parent.bottom }
        text: "Save…"
        onClicked: dialogo.open()
    }

    FileDialog {
        id: dialogo
        title: "Save"
        selectExisting: false
        folder: shortcuts.home
        nameFilters: [ "Text (*.txt)" ]
        onAccepted: {
            var x = new XMLHttpRequest()
            x.open("PUT", fileUrl)
            x.send(pagina.licencia)
        }
    }
}
