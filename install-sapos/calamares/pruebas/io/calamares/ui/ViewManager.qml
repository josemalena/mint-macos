// De mentira, para ver las páginas sin Calamares (vista-previa.qml). Lo que usan la barra y las páginas de la marca.
pragma Singleton
import QtQuick 2.15
ListModel {
    property int currentStepIndex: 0
    property bool nextEnabled: true
    property bool backEnabled: currentStepIndex > 0
    property bool backAndNextVisible: currentStepIndex !== 7
    function next() { if (currentStepIndex < count - 1) currentStepIndex++ }
    function back() { if (currentStepIndex > 0) currentStepIndex-- }
    function quit() { console.log("ViewManager.quit()") }
    function rowCount() { return count }
    ListElement { display: "Welcome" }
    ListElement { display: "License" }
    ListElement { display: "Partitions" }
    ListElement { display: "Location" }
    ListElement { display: "Keyboard" }
    ListElement { display: "Users" }
    ListElement { display: "Summary" }
    ListElement { display: "Install" }
    ListElement { display: "Finish" }
}
