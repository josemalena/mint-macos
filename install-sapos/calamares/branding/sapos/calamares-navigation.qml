/* Go Back y Continue abajo a la derecha, como el Installer de la Mac (PageUI.nib: Go Back de 91 px en x=424 y
   Continue de 95 px en x=511, y=377; verificado). Lo que cambia por paso:
     - License: Continue no avanza, baja la hoja «Agree» (HojaLicencia.qml, License.bundle);
     - Installation Type: el botón dice «Install» (PackageSelection.bundle: INSTALL_BUTTON_TITLE);
     - Summary: los botones van en la página (finishedq.qml), porque solo ella sabe si la instalación falló.
   Mientras instala no hay botones (settings.conf: hide-back-and-next-during-exec).
   La página y esta barra viven en motores de QML distintos y GlobalStorage no se deja escribir desde QML
   (GlobalStorage.h: insert() no es un slot): por eso la hoja la abre esta barra y no la página. */
import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: navegacion
    color: e.fondo
    height: 48

    Estilo { id: e }

    // Los índices de la secuencia de settings.conf (los mismos de calamares-sidebar.qml).
    readonly property int pasoLicencia: 1
    readonly property int pasoTipo: 6
    readonly property bool alFinal: ViewManager.currentStepIndex === ViewManager.rowCount() - 1

    HojaLicencia {
        id: hoja
        barra: navegacion
        onAgree: ViewManager.next()
        onDisagree: ViewManager.quit()
    }

    RowLayout {
        anchors { right: parent.right; rightMargin: e.margen; verticalCenter: parent.verticalCenter }
        spacing: 0
        visible: ViewManager.backAndNextVisible && !navegacion.alFinal

        BotonMac {
            text: "Go Back"
            Layout.preferredWidth: 96
            enabled: ViewManager.backEnabled
            onClicked: ViewManager.back()
        }
        BotonMac {
            porDefecto: true
            Layout.preferredWidth: 100
            Layout.leftMargin: -2
            enabled: ViewManager.nextEnabled
            text: ViewManager.currentStepIndex === navegacion.pasoTipo ? "Install" : "Continue"
            onClicked: {
                if (ViewManager.currentStepIndex === navegacion.pasoLicencia)
                    hoja.abrir()
                else
                    ViewManager.next()
            }
        }
    }
}
