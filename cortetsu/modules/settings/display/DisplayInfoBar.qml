pragma ComponentBehavior: Bound

import QtQuick
import "../../../components"
import "../../../theme"
import "../controls"

// The apply flow of Pantalla as a contextual bar: nothing while there is
// nothing to apply, then pinned to the top of the page until the proposal is
// kept and saved or discarded. An invisible item takes no room in the layout.
SettingRow {
    id: root

    required property var model
    required property var transaction
    signal previewRequested()

    // A failure stays until it is read: a failed save leaves nothing else pending.
    readonly property bool failed: transaction.phase === "failed"
    readonly property bool shown: model.changed || transaction.active || transaction.canSave || failed
    readonly property Flickable scroller: {
        for (let item = root.parent; item; item = item.parent)
            if (item instanceof Flickable)
                return item;
        return null;
    }
    readonly property bool rejected: model.planState === "blocked" || model.planState === "error"

    objectName: "displayApplyState"
    readonly property bool pinnedToViewport: true
    visible: root.shown
    z: 10
    transform: Translate { y: Math.max(0, root.scroller?.contentY ?? 0) }
    leadingIcon: transaction.active ? "timer" : "info"
    title: transaction.active ? (transaction.copies.length > 0 ? qsTr("Vista previa: duplicar %1").arg(transaction.copiesLabel) : qsTr("Vista previa en curso"))
        : model.planning ? qsTr("Validando la propuesta…")
        : root.rejected ? qsTr("La propuesta no es válida")
        : root.failed ? qsTr("No se pudo aplicar o guardar")
        : transaction.phase === "confirmed" ? qsTr("Conservada")
        : transaction.phase === "saved" ? qsTr("Guardada")
        : model.changed ? qsTr("Hay cambios sin aplicar") : qsTr("Sin cambios")
    detail: transaction.active ? qsTr("Se revierte en %1 s si no la conservas").arg(Math.ceil(transaction.remaining))
        : root.rejected ? ((model.planResult?.errors ?? []).join(" · ") || qsTr("El planificador la rechazó"))
        : transaction.message.length > 0 ? transaction.message
        : qsTr("Se prueban %1 s y se deshacen solos si no confirmas").arg(transaction.previewSeconds)
    detailMaxLines: 100
    status: root.rejected || transaction.phase === "failed" ? "error" : ""

    // Opaque under the card: the page scrolls beneath the pinned bar.
    Rectangle {
        parent: root
        anchors.fill: parent
        z: -1
        radius: 6 // design-lint: allow token-literal-radius: under Material.cardRadius
        color: CortetsuDesign.colorSurfaceHigh
    }

    CortetsuButton {
        objectName: "displayPreview"
        visible: !root.transaction.active && root.model.changed
        compact: true
        icon: "visibility"
        label: root.model.planning ? qsTr("Validando…") : qsTr("Aplicar")
        active: true
        disabled: !root.model.changed || root.model.planning || root.transaction.working
        onClicked: root.previewRequested()
    }
    CortetsuButton {
        objectName: "displayKeep"
        visible: root.transaction.active
        compact: true
        icon: "check"
        label: qsTr("Conservar")
        active: true
        disabled: root.transaction.working
        onClicked: root.transaction.confirm()
    }
    CortetsuButton {
        objectName: "displaySave"
        visible: root.transaction.canSave
        compact: true
        icon: "save"
        label: qsTr("Guardar")
        active: true
        disabled: root.transaction.working
        onClicked: root.transaction.save()
    }
    CortetsuButton {
        objectName: "displayRevert"
        visible: root.transaction.active
        compact: true
        icon: "undo"
        label: qsTr("Revertir")
        disabled: root.transaction.working
        onClicked: root.transaction.revert()
    }
    CortetsuButton {
        objectName: "displayReset"
        visible: (root.model.changed || root.failed) && !root.transaction.active && !root.transaction.canSave
        compact: true
        icon: root.model.changed ? "undo" : "close"
        label: root.model.changed ? qsTr("Revertir") : qsTr("Cerrar")
        disabled: root.transaction.working
        onClicked: {
            root.transaction.dismiss();
            root.model.reset();
        }
    }
}
