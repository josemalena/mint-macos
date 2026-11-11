/* Summary (Summary.bundle de 10.15.8, verificado): arriba «The installation was completed successfully.»; en la
   caja «The installation was successful.» / «The software was installed.» y Restart. Si falla, «The installation
   failed.», el motivo de Calamares y Close.
   Los botones van aquí y no en la barra de abajo: solo esta página sabe si falló (config.failed).
   Restart: config.doRestart(true) (finishedq.conf: «systemctl -i reboot»). El registro completo queda en
   Window ▸ Installer Log (mac-registro-instalador). */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Controls 2.15

Pagina {
    id: pagina
    titulo: config.failed ? "The installation failed." : "The installation was completed successfully."

    Estilo { id: e }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 40 }
        spacing: 12
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: e.tamanoTitulo
            font.bold: true
            visible: !config.failed
            text: "The installation was successful."
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            textFormat: Text.StyledText
            font.family: e.letra
            font.pixelSize: e.tamano
            text: config.failed ? config.failureMessage : "The software was installed."
        }
        ScrollView {
            width: parent.width
            height: 140
            visible: config.failed && config.failureDetails !== ""
            TextArea {
                readOnly: true
                wrapMode: Text.WordWrap
                font.family: "SF Mono"
                font.pixelSize: 11
                text: config.failureDetails
            }
        }
    }

    BotonMac {
        anchors { right: parent.right; bottom: parent.bottom }
        porDefecto: true
        text: config.failed ? "Close" : "Restart"
        onClicked: config.failed ? ViewManager.quit() : config.doRestart(true)
    }
}
