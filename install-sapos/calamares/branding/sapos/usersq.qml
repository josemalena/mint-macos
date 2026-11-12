/* Computer Account: lo del Setup Assistant de la Mac (DISENO-INSTALADOR.md, 6.1), con sus textos y su dibujo
   (Setup Assistant.app de 10.15.8, verificados: CREATE_USER_ACCOUNT_TITLE, CREATE_USER_ACCOUNT_HEADER,
   PASSWORDS_DO_NOT_MATCH y CreateUserAccountView.nib: «Full name:», «Account name:», «This will be the name of
   your home folder.», «Password:» con la clave y su verificación lado a lado).
   No van «Hint:» (Calamares no la guarda) ni «Allow my Apple ID to reset this password». Los textos de relleno
   («required», «verify») son hipótesis: no están en el nib.
   El nombre de la computadora lo arma usersq.conf (hostname.template), sin campo, como la Mac. Continue se
   prende con config.ready. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Controls 2.15

Pagina {
    id: pagina
    titulo: "Create a Computer Account"

    Estilo { id: e }

    // Las medidas del nib (637×417): las etiquetas a la derecha hasta x=113 y los campos desde x=117.
    readonly property int colEtiqueta: 150
    readonly property int colCampo: colEtiqueta + 4

    component Etiqueta: Text {
        width: pagina.colEtiqueta
        horizontalAlignment: Text.AlignRight
        font.family: e.letra
        font.pixelSize: e.tamano
        color: e.texto
    }
    // El fondo, propio: con el del estilo de Qt, el campo de verificar la clave salía con borde rojo aunque dijera
    // «OK!» (MacBook5,1, 11-11-2026). Como en la Mac: borde gris, y el anillo azul solo con el foco. Los errores van
    // en el texto de abajo, en rojo; el campo no cambia de color.
    component Campo: TextField {
        font.family: e.letra
        font.pixelSize: e.tamano
        selectByMouse: true
        background: Rectangle {
            implicitHeight: 22
            color: e.caja
            radius: 3
            border.width: parent.activeFocus ? 2 : 1
            border.color: parent.activeFocus ? e.azul : e.bordeCaja
        }
    }

    Text {
        id: cabecera
        width: parent.width
        wrapMode: Text.WordWrap
        font.family: e.letra
        font.pixelSize: e.tamano
        text: "Fill out the following information to create your computer account."
    }

    Column {
        anchors { top: cabecera.bottom; topMargin: 24; left: parent.left; right: parent.right }
        spacing: 10

        Row {
            spacing: 4
            Etiqueta { text: "Full name:"; anchors.verticalCenter: parent.verticalCenter }
            Campo {
                width: 300
                enabled: config.isEditable("fullName")
                text: config.fullName
                onTextChanged: config.setFullName(text)
                Component.onCompleted: forceActiveFocus()
            }
        }
        Row {
            spacing: 4
            Etiqueta { text: "Account name:"; anchors.verticalCenter: parent.verticalCenter }
            Campo {
                width: 300
                enabled: config.isEditable("loginName")
                text: config.loginName
                validator: RegularExpressionValidator { regularExpression: /[a-z_][a-z0-9_-]*[$]?$/ }
                onTextChanged: config.setLoginName(text)
            }
        }
        Text {
            x: pagina.colCampo
            font.family: e.letra
            font.pixelSize: 11
            color: config.loginNameStatus ? e.rojo : e.textoApagado
            text: config.loginNameStatus ? config.loginNameStatus : "This will be the name of your home folder."
        }
        Row {
            spacing: 4
            Etiqueta { text: "Password:"; anchors.verticalCenter: parent.verticalCenter }
            Campo {
                width: 192
                echoMode: TextInput.Password
                placeholderText: "required"
                text: config.userPassword
                onTextChanged: config.setUserPassword(text)
            }
            Campo {
                width: 192
                echoMode: TextInput.Password
                placeholderText: "verify"
                text: config.userPasswordSecondary
                onTextChanged: config.setUserPasswordSecondary(text)
            }
        }
        Text {
            x: pagina.colCampo
            width: parent.width - x
            wrapMode: Text.WordWrap
            font.family: e.letra
            font.pixelSize: 11
            visible: text !== ""
            color: config.userPasswordValidity ? e.rojo : e.textoApagado
            text: config.userPasswordSecondary !== "" && config.userPassword !== config.userPasswordSecondary
                ? "Passwords do not match" : config.userPasswordMessage
        }
    }
}
