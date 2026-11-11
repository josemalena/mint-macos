/* Los valores de la ventana del Installer de la Mac, en un solo lugar (install-sapos/DISENO-INSTALADOR.md, 1.3).
   Las medidas salen de PageUI.nib de 10.15.8 (620×416) a la escala de Calamares (1024×560). Los colores son los
   del modo claro de Catalina que usa el resto de mint-macos; sin captura del Installer, son hipótesis. */
import QtQuick 2.15

QtObject {
    readonly property string letra: ".SF NS"
    readonly property int tamano: 13
    readonly property int tamanoTitulo: 15
    readonly property color fondo: "#ECECEC"
    readonly property color caja: "#FFFFFF"
    readonly property color bordeCaja: "#C8C8C8"
    readonly property color texto: "#000000"
    readonly property color textoApagado: "#8E8E93"
    readonly property color azul: "#0A7AFF"
    readonly property color rojo: "#D70015"
    // El margen de la caja de contenido: 20 px en el nib.
    readonly property int margen: 20
}
