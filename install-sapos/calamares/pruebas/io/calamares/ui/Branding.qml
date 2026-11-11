// De mentira (vista-previa.sh): lo que usa la marca de Branding de Calamares.
pragma Singleton
import QtQuick 2.15
QtObject {
    enum Imagen { ProductLogo, ProductIcon }
    enum Estilo { SidebarBackground, SidebarText }
    function imagePath(i) { return "" }
    function styleString(s) { return "#ECECEC" }
}
