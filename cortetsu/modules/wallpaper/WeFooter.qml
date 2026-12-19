import QtQuick
import "../../components"
import "WeTheme.js" as We

// Foot of the window: one row. On the left, Orbital's collections when there
// are any (Cargar shows the next one, «Rotar» makes it the monitor's rotation,
// «Agregar fondo» toggles the selected wallpaper in it; a button with nothing
// to do is not drawn); «Detener» returns the monitor to its static wallpaper
// and is only drawn while it plays one; on the right, Aceptar and Cancelar.
Item {
    id: root

    property bool hasCollections: false
    property string collection
    property bool canAdd: false
    property bool inCollection: false
    property bool canRotate: false
    property bool rotateVisible: false
    // Detener: shown while the monitor has an animated wallpaper; `stopPhase`
    // is "", "stopping" (asked, not yet confirmed) or "failed".
    property bool stopVisible: false
    property string stopPhase: ""
    property string stopError: ""
    signal stopRequested()
    signal loadRequested()
    signal addRequested()
    signal rotateRequested()
    signal acceptRequested()
    signal cancelRequested()

    implicitHeight: We.footerHeight

    Row {
        x: We.margin
        y: 9
        height: 32
        spacing: 7
        WeButton {
            objectName: "weStop"
            visible: root.stopVisible
            anchors.verticalCenter: parent.verticalCenter
            height: 26
            icon: root.stopPhase === "stopping" ? "hourglass_top" : root.stopPhase === "failed" ? "error" : "stop"
            label: root.stopPhase === "stopping" ? qsTr("Deteniendo…")
                : root.stopPhase === "failed" ? qsTr("No se pudo detener · Reintentar") : qsTr("Detener")
            disabled: root.stopPhase === "stopping"
            tooltipText: root.stopPhase === "failed" && root.stopError ? root.stopError
                : qsTr("Detiene el fondo animado de este monitor y vuelve al estático (Ctrl+D)")
            onClicked: root.stopRequested()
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
        anchors.right: parent.right
        anchors.rightMargin: We.margin
        y: 9
        spacing: 9
        WeButton { objectName: "weAccept"; width: 95; tone: "accent"; label: qsTr("Aceptar"); onClicked: root.acceptRequested() }
        WeButton { objectName: "weCancel"; width: 95; label: qsTr("Cancelar"); onClicked: root.cancelRequested() }
    }
}
