pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"

// What the last action did, with its way back while there is one.
Item {
    id: root

    required property var center
    property string text: ""
    property var undo: null
    property string section: ""
    property bool failed: false
    property bool warned: false
    readonly property bool busy: task.running
    readonly property bool writing: task.writing

    function say(text: string, undo: var, section: string, warned: bool): void {
        root.text = text;
        root.undo = undo;
        root.section = section;
        root.failed = false;
        root.warned = warned === true;
        away.restart();
    }
    // The dialog already said how this is undone, so one press does it: the
    // plan is asked for and sent back at once.
    function undoLast(): void {
        if (!root.undo || root.busy) return;
        away.stop();
        task.applying = false;
        task.args = Array.from(root.undo.args);
        task.ask(task.args, true);
    }
    function fail(message: string): void {
        root.text = message;
        root.undo = null;
        root.failed = true;
        root.warned = false;
        away.restart();
    }

    CenterTask {
        id: task
        center: root.center
        property bool applying: false
        property var args: []
        onAnswered: answer => {
            if (answer.ok && !applying && answer.data?.plan) {
                applying = true;
                ask(args.concat(["--apply", answer.data.plan.token]), true);
            } else if (answer.ok) {
                const warning = answer.data.result?.warning ?? "";
                root.say([qsTr("Deshecho"), warning].filter(part => part).join(". "), null, root.section, warning !== "");
                root.center.tellClosed(root.text, false);
                root.center.forget(root.section);
                root.center.page?.reload();
            } else {
                root.fail(answer.error?.message ?? qsTr("No se pudo deshacer"));
                root.center.tellClosed(root.text, true);
            }
        }
    }
    // Long enough to read it and reach the button; with the pointer on it, it stays.
    Timer { id: away; interval: root.undo || root.warned ? 12000 : 4000; onTriggered: if (hover.hovered || root.activeFocus) restart(); else { root.text = ""; root.undo = null; } }
    HoverHandler { id: hover }

    width: row.implicitWidth + 2 * CortetsuDesign.spacingComfortable
    height: Math.max(48, message.implicitHeight + 16)
    visible: opacity > 0
    opacity: root.text.length > 0 ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }
    Accessible.role: Accessible.AlertMessage
    Accessible.name: root.text

    CortetsuInkPanel { anchors.fill: parent; radius: CortetsuDesign.radiusPill; marks: false }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: CortetsuDesign.spacingStandard
        CortetsuIcon { anchors.verticalCenter: parent.verticalCenter; text: root.failed ? "error" : root.warned ? "warning" : "check_circle"; color: root.failed ? CortetsuDesign.colorVermillion : root.warned ? CortetsuDesign.colorWarning : CortetsuDesign.colorSuccess }
        CortetsuText { id: message; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 520); text: root.busy ? qsTr("Deshaciendo…") : root.text; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight }
        CortetsuButton {
            objectName: "noticeUndo"
            anchors.verticalCenter: parent.verticalCenter
            visible: !!root.undo && !root.busy
            compact: true
            icon: "undo"
            label: qsTr("Deshacer")
            tooltipText: qsTr("%1 (Ctrl+Z)").arg(root.undo?.label ?? "")
            onClicked: root.undoLast()
        }
    }
}
