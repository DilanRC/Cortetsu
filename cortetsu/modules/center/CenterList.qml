pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../components"
import "../../theme"

// The list of every section: arrows or J and K move, Enter opens, and it can go
// back to where it was once its rows are there again.
ListView {
    id: root

    // The answer it lists; its kind and its error speak for the empty list.
    property var client: null
    property var center: null
    property string emptyIcon: "inbox"
    property string emptyTitle: qsTr("Nada por aquí")
    property string emptyDetail: ""
    property string emptyAction: ""
    property string emptyActionIcon: ""
    property var wanted: null

    signal opened(var item)
    signal emptyActivated()

    function move(delta: int): void {
        if (count === 0) return;
        currentIndex = Math.max(0, Math.min(count - 1, currentIndex + delta));
        positionViewAtIndex(currentIndex, ListView.Contain);
    }
    // The row's own answer to a click, so Enter and the mouse cannot differ.
    function openCurrent(): void {
        if (currentItem?.clicked) currentItem.clicked();
        else if (currentItem?.modelData !== undefined) root.opened(currentItem.modelData);
    }
    function restore(state: var): void {
        root.wanted = state?.at ?? state;
        root.settle();
    }
    function where(): var { return keep.where(); }
    // Once the view has finished with its new rows: coming from none, it takes
    // the first one after saying how many there are.
    function settle(): void { if (root.wanted) Qt.callLater(root.place); }
    function place(): void {
        if (!root.wanted || root.count === 0) return;
        const state = root.wanted;
        root.wanted = null;
        root.currentIndex = keep.indexOf(state);
        Qt.callLater(() => root.contentY = Math.max(0, Math.min(state.y ?? 0, root.contentHeight - root.height)));
    }

    onCountChanged: settle()
    readonly property CenterEntry entry: CenterEntry { scope: root }
    CenterKeep { id: keep; client: root.client; view: root }
    clip: true
    spacing: 2
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    activeFocusOnTab: true
    keyNavigationEnabled: true
    highlightMoveDuration: 0
    Accessible.role: Accessible.List
    Keys.onReturnPressed: openCurrent()
    Keys.onEnterPressed: openCurrent()
    // The button of the row, for a row that has one worth a key (`act`).
    Keys.onSpacePressed: currentItem?.act?.()
    ScrollBar.vertical: ScrollBar { policy: root.contentHeight > root.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

    CortetsuStateMessage {
        objectName: "listState"
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 32)
        visible: root.count === 0
        kind: root.client?.kind ?? "empty"
        icon: kind === "loading" ? "sync" : kind === "error" ? "error_outline" : root.emptyIcon
        title: kind === "loading" ? qsTr("Leyendo…") : kind === "error" ? qsTr("No se pudo leer") : root.emptyTitle
        detail: kind === "error" ? root.client.error?.message ?? "" : kind === "loading" ? "" : root.emptyDetail
        actionLabel: kind === "error" ? root.client.error?.next?.label ?? qsTr("Reintentar") : root.emptyAction
        actionIcon: kind === "error" ? "arrow_forward" : root.emptyActionIcon
        onActivated: kind === "error" ? root.center.follow(root.client.error?.next?.action ?? "retry", root.client) : root.emptyActivated()
    }
}
