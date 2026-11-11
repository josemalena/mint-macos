/* Una página del Installer: el título arriba y la caja blanca de contenido (PageUI.nib: el título en y=11 y la
   caja de 418×331 en x=182, y=36, con 20 px de margen; aquí, a la escala de la ventana de Calamares). */
import QtQuick 2.15

Rectangle {
    id: pagina
    property string titulo: ""
    default property alias contenido: interior.data
    Estilo { id: e }
    color: e.fondo

    Text {
        id: tituloTexto
        x: 0; y: 14
        width: parent.width - e.margen
        text: pagina.titulo
        font.family: e.letra
        font.pixelSize: e.tamanoTitulo
        font.bold: true
        color: e.texto
        elide: Text.ElideRight
    }
    Rectangle {
        id: caja
        anchors { left: parent.left; right: parent.right; rightMargin: e.margen; top: tituloTexto.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: 8 }
        color: e.caja
        border.color: e.bordeCaja
        border.width: 1
        Item {
            id: interior
            anchors { fill: parent; margins: e.margen }
        }
    }
}
