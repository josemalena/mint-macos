/* Un botón de la Mac (push button de Catalina, modo claro): blanco con borde, o azul si es el de por defecto.
   Los anchos del Installer: Go Back 91 px y Continue 95 px en PageUI.nib (verificado). */
import QtQuick 2.15
import QtQuick.Controls 2.15

Button {
    id: boton
    property bool porDefecto: false
    Estilo { id: e }
    implicitWidth: Math.max(96, contentItem.implicitWidth + 28)
    implicitHeight: 24
    font.family: e.letra
    font.pixelSize: e.tamano
    focusPolicy: Qt.StrongFocus
    contentItem: Text {
        text: boton.text.replace("&", "")
        font: boton.font
        color: !boton.enabled ? e.textoApagado : (boton.porDefecto ? "#FFFFFF" : e.texto)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 5
        border.width: boton.porDefecto && boton.enabled ? 0 : 1
        border.color: "#BDBDBD"
        gradient: Gradient {
            GradientStop { position: 0; color: boton.porDefecto && boton.enabled ? (boton.down ? "#0060DF" : "#3D97FF") : (boton.down ? "#E5E5E5" : "#FFFFFF") }
            GradientStop { position: 1; color: boton.porDefecto && boton.enabled ? (boton.down ? "#0052C2" : e.azul) : (boton.down ? "#DADADA" : "#F6F6F6") }
        }
    }
    Keys.onReturnPressed: if (porDefecto && enabled) clicked()
    Keys.onEnterPressed: if (porDefecto && enabled) clicked()
}
