/* La ventana de «Install sapOS» sin Calamares, para mirar la marca en Xvfb (install-sapos/DISENO-INSTALADOR.md, 8).
   Lo corre vista-previa.sh <paso>: 0 Introduction, 1 License, 5 Computer Account, 6 Installation Type,
   7 Installation, 8 Summary (los de widgets, 2 a 4, son de Calamares y aquí salen en blanco). config es de mentira:
   lo justo para dibujar. */
import QtQuick 2.15
import QtQuick.Window 2.15
import io.calamares.ui 1.0

Window {
    id: ventana
    width: 1024; height: 560; visible: true
    color: "#ECECEC"
    property int paso: 0
    readonly property var paginas: ({ 0: "welcomeq.qml", 1: "notesqml@licencia.qml", 5: "usersq.qml",
                                      6: "summaryq.qml", 7: "show.qml", 8: "finishedq.qml" })
    Component.onCompleted: ViewManager.currentStepIndex = paso

    QtObject {
        id: config
        property var languagesModel: ["American English", "Español"]
        property int localeIndex: 0
        property var unsatisfiedRequirements: []
        property string fullName: "José Malena"
        property string loginName: "jmalena"
        property string loginNameStatus: ""
        property string userPassword: "x"
        property string userPasswordSecondary: "x"
        property string userPasswordMessage: ""
        property int userPasswordValidity: 0
        property var summaryModel: ListModel {
            ListElement { title: "Partitions"; message: "Erase disk <strong>/dev/sda</strong> (ATA FUJITSU MHZ2250B) and install sapOS." }
            ListElement { title: "Users"; message: "Create user <strong>jmalena</strong>." }
        }
        property bool failed: false
        property string failureMessage: ""
        property string failureDetails: ""
        function isEditable(k) { return true }
        function setFullName(t) {}
        function setLoginName(t) {}
        function setUserPassword(t) {}
        function setUserPasswordSecondary(t) {}
        function doRestart(b) {}
    }

    Loader {
        x: 0; y: 0; width: 190; height: parent.height
        source: "../branding/sapos/calamares-sidebar.qml"
    }
    Loader {
        id: pagina
        x: 190; y: 0; width: parent.width - 190; height: parent.height - 48
        source: "../branding/sapos/" + (ventana.paginas[ventana.paso] || "welcomeq.qml")
        onLoaded: if (item.onActivate) item.onActivate()
    }
    Loader {
        x: 190; y: parent.height - 48; width: parent.width - 190; height: 48
        source: "../branding/sapos/calamares-navigation.qml"
    }
}
