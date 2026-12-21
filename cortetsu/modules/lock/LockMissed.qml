pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import QtQuick.Layouts
import "../../components"
import ".."
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// Who has written while the screen is locked: an app and how many, never
// what they said. Ajustes can hide even that (lockHideNotifs).
Item {
    id: root

    property var apps: []

    // Not a binding: it would hang on every property of every notification
    // of the history.
    function refresh(): void {
        const counts = {};
        const icons = {};
        const order = [];
        for (const item of Notifs.notClosed()) {
            const name = item?.appName || qsTr("Aplicación");
            if (!(name in counts)) {
                counts[name] = 0;
                order.push(name);
                icons[name] = root.iconFor(item);
            }
            counts[name]++;
        }
        apps = order.slice(0, 4).map(name => ({ name, count: counts[name], icon: icons[name] }));
    }
    Component.onCompleted: refresh()
    Connections {
        target: Notifs
        function onRevisionChanged(): void { Qt.callLater(root.refresh); }
    }

    // The app's own icon: the one it sent, else its desktop entry's; ""
    // when neither exists (the pill then shows the initial).
    function iconFor(item: var): string {
        const sent = String(item?.appIcon ?? "");
        if (sent.startsWith("/") || sent.startsWith("file://"))
            return sent.startsWith("/") ? `file://${sent}` : sent;
        for (const name of [sent, item?.hints?.["desktop-entry"], item?.appName]) {
            const value = String(name ?? "").trim();
            if (!value)
                continue;
            const entry = DesktopEntries.heuristicLookup(value);
            const found = Quickshell.iconPath(entry?.icon || value, true);
            if (found)
                return found;
        }
        return "";
    }

    visible: !CortetsuConfig.lockHideNotifs && apps.length > 0
    implicitWidth: CortetsuDesign.spacingUnit * 80
    implicitHeight: column.implicitHeight

    // One pill per app (Nebula's notification wing): its initial in a disc,
    // its name and how many. Never what they said.
    Column {
        id: column
        width: parent.width
        spacing: CortetsuDesign.spacingComfortable

        Repeater {
            model: root.apps
            delegate: Item {
                id: pill
                required property var modelData
                width: column.width
                height: CortetsuDesign.spacingUnit * 18

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.88)
                    border.width: 1
                    border.color: Qt.alpha(CortetsuDesign.colorPrimary, 0.3)
                }
                Rectangle {
                    id: disc
                    x: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter
                    width: CortetsuDesign.spacingUnit * 12
                    height: width
                    radius: height / 2
                    color: Qt.alpha(CortetsuDesign.colorWashi, 0.9)
                    Image {
                        id: appIcon
                        anchors.centerIn: parent
                        width: CortetsuDesign.spacingUnit * 8
                        height: width
                        sourceSize.width: 64
                        sourceSize.height: 64
                        asynchronous: false // image://icon must stay on the GUI thread (KIconLoader)
                        source: pill.modelData.icon
                        visible: status === Image.Ready
                    }
                    CortetsuText {
                        anchors.centerIn: parent
                        visible: !appIcon.visible
                        text: pill.modelData.name.slice(0, 1).toLocaleUpperCase()
                        textSize: CortetsuTypography.titleSmallPx
                        font.weight: Font.DemiBold
                        color: CortetsuDesign.colorPrimaryContainer
                    }
                }
                Column {
                    anchors.left: disc.right
                    anchors.leftMargin: CortetsuDesign.spacingComfortable
                    anchors.right: parent.right
                    anchors.rightMargin: CortetsuDesign.spacingUnit * 5
                    anchors.verticalCenter: parent.verticalCenter
                    CortetsuText {
                        width: parent.width
                        text: pill.modelData.name
                        textSize: CortetsuTypography.bodyPx
                        font.weight: Font.DemiBold
                        color: CortetsuDesign.colorOnPrimaryContainer
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        width: parent.width
                        text: pill.modelData.count === 1 ? qsTr("1 aviso") : qsTr("%1 avisos").arg(pill.modelData.count)
                        textSize: CortetsuTypography.labelSmallPx
                        color: Qt.alpha(CortetsuDesign.colorOnPrimaryContainer, 0.75)
                    }
                }
            }
        }
    }
}
