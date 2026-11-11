/* Introduction: «Welcome to the sapOS Installer» / «You will be guided through the steps necessary to install
   this software.» (Introduction.bundle de 10.15.8: PageTitle y PageText con %@ = sapOS, verificado).
   Debajo, el idioma del instalador (en la Mac lo escoge Recovery antes de esta ventana) y lo que le falte a la
   máquina: config.unsatisfiedRequirements del módulo welcome (disco, memoria, corriente). Lo obligatorio
   (welcomeq.conf: required) apaga Continue; lo demás es un aviso. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Controls 2.15

Pagina {
    id: pagina
    titulo: "Welcome to the sapOS Installer"

    Estilo { id: e }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 16

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: e.tamano
            color: e.texto
            text: "You will be guided through the steps necessary to install this software."
        }

        Repeater {
            model: config.unsatisfiedRequirements
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: e.letra
                font.pixelSize: e.tamano
                color: mandatory ? e.rojo : e.texto
                text: (mandatory ? "⚠︎ " : "") + negatedText
            }
        }
    }

    Row {
        anchors { left: parent.left; bottom: parent.bottom }
        spacing: 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            font.family: e.letra
            font.pixelSize: e.tamano
            text: "Language:"
        }
        ComboBox {
            width: 240
            font.family: e.letra
            font.pixelSize: e.tamano
            textRole: "label"
            model: config.languagesModel
            currentIndex: config.localeIndex
            onCurrentIndexChanged: config.localeIndex = currentIndex
        }
    }
}
