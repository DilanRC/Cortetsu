import QtQuick
import "../../components"
import "WeTheme.js" as We

// Foot of the window. «Lista de reproducción» maps to Orbital's collections:
// Cargar shows the next collection, «Rotar» makes it the monitor's rotation
// and «Agregar fondo» toggles the selected wallpaper in it. A button that has
// nothing to do (no collections, no selection) is not drawn.
Item {
    id: root

    property bool hasCollections: false
    property string collection
    property bool canAdd: false
    property bool inCollection: false
    property bool canRotate: false
    property bool rotateVisible: false
    property bool canOpen: false
    property string openTooltip
    signal loadRequested()
    signal addRequested()
    signal rotateRequested()
    signal openFolderRequested()
    signal openFileRequested()
    signal acceptRequested()
    signal cancelRequested()

    implicitHeight: We.footerHeight

    Row {
        x: We.margin
        y: 8
        height: 40
        spacing: 7
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Lista de reproducción")
            textSize: We.fontLarge
            color: We.text
            rightPadding: 6
        }
        WeButton {
            objectName: "weLoadCollection"
            visible: root.hasCollections
            anchors.verticalCenter: parent.verticalCenter
            height: 26
            icon: "folder_open"
            label: root.collection ? qsTr("Cargar · %1").arg(root.collection) : qsTr("Cargar")
            tooltipText: qsTr("Cambia de colección; la última vuelve a mostrar todo")
            onClicked: root.loadRequested()
        }
        WeButton {
            objectName: "weRotateCollection"
            visible: root.rotateVisible
            anchors.verticalCenter: parent.verticalCenter
            height: 26
            icon: "autorenew"
            label: qsTr("Rotar")
            disabled: !root.canRotate
            tooltipText: qsTr("Reemplaza la rotación del monitor. Requiere un fondo animado activo y entre 2 y 100 proyectos compatibles.")
            onClicked: root.rotateRequested()
        }
        WeButton {
            objectName: "weAddToCollection"
            visible: root.collection.length > 0 && root.canAdd
            anchors.verticalCenter: parent.verticalCenter
            height: 26
            tone: "accent"
            icon: root.inCollection ? "remove" : "add"
            label: root.inCollection ? qsTr("Quitar fondo") : qsTr("Agregar fondo")
            onClicked: root.addRequested()
        }
    }

    Row {
        x: We.margin
        y: 55
        spacing: 9
        WeButton {
            objectName: "weOpenFolder"
            width: 250
            tone: "accent"
            icon: "folder_open"
            label: qsTr("Abrir carpeta")
            tooltipText: root.openTooltip
            onClicked: root.openFolderRequested()
        }
        WeButton {
            objectName: "weOpenFile"
            width: 250
            outlined: true
            icon: "upload_file"
            label: qsTr("Abrir fondo")
            disabled: !root.canOpen
            tooltipText: qsTr("Abre el archivo del fondo seleccionado con la aplicación del sistema")
            onClicked: root.openFileRequested()
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: We.margin
        y: 55
        spacing: 9
        WeButton { objectName: "weAccept"; width: 95; tone: "accent"; label: qsTr("Aceptar"); onClicked: root.acceptRequested() }
        WeButton { objectName: "weCancel"; width: 95; label: qsTr("Cancelar"); onClicked: root.cancelRequested() }
    }
}
