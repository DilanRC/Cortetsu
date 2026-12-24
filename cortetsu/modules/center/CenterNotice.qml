pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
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
    readonly property bool busy: process.running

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
        process.token = "";
        process.ask();
    }
    function fail(message: string): void {
        root.text = message;
        root.undo = null;
        root.failed = true;
        root.warned = false;
        away.restart();
    }

    // startup inventory: cortetsu:center-undo (user action only)
    Process {
        id: process
        property string token: ""
        property bool heard: true
        function ask(): void {
            heard = false;
            command = [root.center.helper].concat(Array.from(root.undo.args), token ? ["--apply", token] : [], ["--json"]);
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (process.heard) return;
                process.heard = true;
                let answer = null;
                try { answer = JSON.parse(text); } catch (_) {}
                if (answer?.ok && !process.token && answer.data?.plan) {
                    process.token = answer.data.plan.token;
                    Qt.callLater(process.ask);
                } else if (answer?.ok) {
                    const section = root.section;
                    root.say(qsTr("Deshecho"), null, section);
                    root.center.forget(section);
                    root.center.page?.reload();
                } else {
                    root.fail(answer?.error?.message ?? qsTr("No se pudo deshacer"));
                }
            }
        }
        onRunningChanged: if (!running && !heard) silence.restart()
    }
    Timer { id: silence; interval: 300; onTriggered: if (!process.heard && !process.running) { process.heard = true; root.fail(qsTr("No se pudo deshacer")); } }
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
