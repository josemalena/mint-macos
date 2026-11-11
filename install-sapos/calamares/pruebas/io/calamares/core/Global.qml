pragma Singleton
import QtQuick 2.15
QtObject {
    signal changed()
    function value(k) { return undefined }
    function contains(k) { return false }
}
