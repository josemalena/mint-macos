/* La hoja de License del Installer de la Mac (License.bundle de 10.15.8, verificado): baja de la barra de
   título sobre la ventana, con
     «To continue installing the software you must agree to the terms of the software license agreement.»
     «Click Agree to continue or click Disagree to cancel the installation and quit the Installer.»
   y los botones Read License, Disagree y Agree (el de por defecto). Read License solo la cierra para leer.
   Es una ventana aparte (la barra de abajo de Calamares es un QQuickWidget de 48 px: un Popup no sale de ahí),
   puesta sobre la ventana de Calamares con la posición de esa barra. Tamaño y posición: hipótesis, sin captura. */
import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    id: hoja
    property Item barra
    signal agree()
    signal disagree()

    Estilo { id: e }

    width: 508
    height: 180
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    modality: Qt.ApplicationModal
    color: "transparent"

    function abrir() {
        // La barra de navegación está abajo a la derecha de la barra lateral (190 px) en una ventana de
        // 1024×560 (branding.desc): de ahí sale la esquina de la ventana de Calamares.
        var p = barra.mapToGlobal(0, 0)
        var izquierda = p.x - 190
        var arriba = p.y + barra.height - 560
        x = izquierda + (1024 - width) / 2
        y = arriba
        show()
        requestActivate()
        agreeBoton.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: e.fondo
        border.color: "#B5B5B5"
        border.width: 1

        Text {
            id: titulo
            x: 20; y: 18
            width: parent.width - 40
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: e.tamano
            font.bold: true
            text: "To continue installing the software you must agree to the terms of the software license agreement."
        }
        Text {
            anchors { top: titulo.bottom; topMargin: 10; left: titulo.left; right: titulo.right }
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: 11
            text: "Click Agree to continue or click Disagree to cancel the installation and quit the Installer."
        }
        Row {
            anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
            BotonMac {
                text: "Read License"
                onClicked: hoja.close()
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
            spacing: 10
            BotonMac {
                text: "Disagree"
                onClicked: { hoja.close(); hoja.disagree() }
            }
            BotonMac {
                id: agreeBoton
                text: "Agree"
                porDefecto: true
                onClicked: { hoja.close(); hoja.agree() }
            }
        }
    }
}
