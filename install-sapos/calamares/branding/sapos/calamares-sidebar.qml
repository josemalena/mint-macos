/* La lista de pasos del Installer de la Mac (IAListView de PageUI.nib: 152×352 en x=20, y=58) con los
   nombres de los plugins del Installer.app de 10.15.8 (InstallerSectionTitle, verificados): Introduction,
   License, Destination Select, Installation Type, Installation, Summary. Time Zone, Keyboard y Computer
   Account son del Setup Assistant de la Mac, que sapOS todavía no tiene (DISENO-INSTALADOR.md, 6.1).
   El punto de cada paso (azul el actual, gris los hechos, claro los que faltan) es hipótesis: no hay
   captura del Installer. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15

Rectangle {
    id: barra
    color: e.fondo
    anchors.fill: parent

    Estilo { id: e }

    // Por posición en la secuencia de settings.conf (la primera fase show, la de exec y finishedq).
    readonly property var nombres: [
        "Introduction", "License", "Destination Select", "Time Zone", "Keyboard",
        "Computer Account", "Installation Type", "Installation", "Summary"
    ]

    // El dibujo del producto, apagado, abajo a la izquierda (el fondo del Installer, IFXBackgroundImageView).
    Image {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 14; bottomMargin: 14 }
        width: 120; height: 120
        fillMode: Image.PreserveAspectFit
        source: "file:/" + Branding.imagePath(Branding.ProductLogo)
        sourceSize.width: 240; sourceSize.height: 240
        opacity: 0.35
    }

    Column {
        x: 26; y: 52
        width: parent.width - 34
        spacing: 9
        Repeater {
            model: ViewManager
            Row {
                spacing: 8
                readonly property bool actual: index === ViewManager.currentStepIndex
                readonly property bool hecho: index < ViewManager.currentStepIndex
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8; height: 8; radius: 4
                    color: actual ? e.azul : (hecho ? "#8E8E93" : "#C7C7CC")
                }
                Text {
                    text: index < barra.nombres.length ? barra.nombres[index] : display
                    font.family: e.letra
                    font.pixelSize: e.tamano
                    font.bold: actual
                    color: actual || hecho ? e.texto : e.textoApagado
                }
            }
        }
    }
}
