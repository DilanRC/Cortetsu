pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "CenterNav.js" as Nav

// Everything the Center writes goes through here, in two steps: `cortetsu-center`
// says what it would do and to whom (nothing has changed yet), and only this
// dialog's button sends it back with the plan's token. If something moved in
// between, the token is refused and the new plan is shown.
FocusScope {
    id: root

    required property var center
    // "": closed. planning, ready, applying, failed.
    property string phase: ""
    readonly property bool open: phase !== ""
    property var args: []
    property var options: ({})
    property var plan: null
    property var error: null
    // The plan on screen is a second one: what was shown first no longer holds.
    property bool changed: false
    property Item returnTo: null
    readonly property bool writing: task.writing

    // options: { label, icon, danger, done(result, plan), text } . `text` is the
    // sentence of the notice when it is done.
    function ask(args: var, options: var): void {
        if (root.phase === "applying") return;
        root.returnTo = root.center.activeItem ?? null;
        root.args = args;
        root.options = options ?? ({});
        root.plan = null;
        root.error = null;
        root.changed = false;
        root.run("planning", []);
    }
    function close(): void {
        if (root.phase === "applying") return;
        root.phase = "";
        task.cancel();
        root.giveBack();
    }
    // The row it was asked from may be gone: its list was read again meanwhile.
    function giveBack(): void {
        const item = root.returnTo;
        root.returnTo = null;
        if (item) item.forceActiveFocus();
        else root.center.focusPage();
    }
    function apply(): void {
        if (root.phase === "ready" && root.plan) root.run("applying", ["--apply", root.plan.token]);
    }
    function run(phase: string, extra: var): void {
        root.phase = phase;
        task.ask(Array.from(root.args).concat(extra), phase === "applying");
        root.forceActiveFocus();
    }
    function listen(answer: var): void {
        const applying = root.phase === "applying";
        if (answer.ok && applying) {
            const options = root.options;
            const plan = answer.data.plan ?? root.plan;
            root.phase = "";
            root.giveBack();
            // Done, with something left for the person to know.
            const warning = answer.data.result?.warning ?? "";
            root.center.finished([options.text ?? plan.title, warning].filter(part => part).join(". "), plan.undo ?? null, options.section ?? "", warning !== "");
            if (options.done) options.done(answer.data.result, plan);
        } else if (answer.ok && answer.data?.plan) {
            root.plan = answer.data.plan;
            root.phase = "ready";
        } else if (answer.error?.code === "plan_stale" && answer.data?.plan) {
            root.plan = answer.data.plan;
            root.changed = true;
            root.phase = "ready";
            if (applying) root.center.tellClosed(answer.error.message, true);
        } else {
            root.error = answer.error ?? { code: "failed", message: qsTr("El Centro no pudo leer la respuesta"), next: null };
            root.phase = "failed";
            if (applying) root.center.tellClosed(root.error.message, true);
        }
    }

    visible: open
    Accessible.role: Accessible.Dialog
    Accessible.name: root.plan?.title ?? qsTr("Preparando la acción")

    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
    Keys.onEscapePressed: root.close()
    // Not the Enter that opened it, still held down: the plan has to be read.
    function accept(event: var): void {
        if (event.isAutoRepeat) return;
        if (root.phase === "failed") root.close();
        else root.apply();
    }
    Keys.onReturnPressed: event => root.accept(event)
    Keys.onEnterPressed: event => root.accept(event)
    // Nothing behind the dialog hears a key.
    Keys.onPressed: event => event.accepted = event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab

    CenterTask { id: task; center: root.center; onAnswered: answer => root.listen(answer) }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(CortetsuDesign.colorScrim, 0.5)
        // design-lint: allow a11y-unnamed-control: only dismisses; «Cancelar» and Escape do the same
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }

    // The panel lets a little through; a decision is read over nothing.
    Rectangle { anchors.fill: panel; radius: panel.radius; color: CortetsuDesign.colorSurface }
    CortetsuInkPanel {
        id: panel
        anchors.centerIn: parent
        width: Math.min(520, parent.width - 48)
        height: Math.min(body.implicitHeight + 2 * CortetsuDesign.spacingSection, parent.height - 48)
        radius: CortetsuDesign.radiusLarge
        // design-lint: allow a11y-unnamed-control: keeps a press on the dialog from reaching the scrim
        MouseArea { anchors.fill: parent }

        Flickable {
            anchors.fill: parent
            anchors.margins: CortetsuDesign.spacingSection
            contentHeight: body.implicitHeight
            clip: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: body
                width: parent.width
                spacing: CortetsuDesign.spacingStandard

                CortetsuStateMessage {
                    // design-lint: allow state-dead-end: it only loads; «Cancelar» is right below
                    width: parent.width
                    visible: root.phase === "planning"
                    kind: "loading"
                    title: qsTr("Mirando qué cambiaría…")
                }
                CortetsuText {
                    width: parent.width
                    visible: root.phase !== "planning"
                    text: root.phase === "failed" ? qsTr("No se pudo hacer") : root.plan?.title ?? ""
                    textSize: CortetsuTypography.titleMediumPx
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }
                CortetsuText {
                    width: parent.width
                    visible: root.phase === "failed"
                    text: root.error?.message ?? ""
                    color: CortetsuDesign.colorVermillion
                    wrapMode: Text.WordWrap
                }
                CortetsuText {
                    objectName: "planWhy"
                    width: parent.width
                    visible: root.phase !== "failed" && root.phase !== "planning" && !!root.plan?.why
                    text: qsTr("Falló: %1").arg(root.plan?.why ?? "")
                    textFormat: Text.PlainText
                    color: CortetsuDesign.colorVermillion
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
                CortetsuText {
                    width: parent.width
                    visible: root.changed && root.phase !== "failed"
                    text: qsTr("Algo cambió desde que lo abriste. Este es el plan de ahora.")
                    color: CortetsuDesign.colorWarning
                    wrapMode: Text.WordWrap
                }
                Column {
                    width: parent.width
                    visible: !!root.plan && root.phase !== "failed" && root.phase !== "planning"
                    spacing: CortetsuDesign.spacingUnit
                    CortetsuFact { width: parent.width; icon: "account_circle"; label: qsTr("Cuenta"); value: root.plan?.account ?? "" }
                    CortetsuFact { width: parent.width; icon: "place_item"; label: qsTr("Destino"); value: root.plan?.target ?? "" }
                }
                Column {
                    width: parent.width
                    visible: root.phase === "ready" || root.phase === "applying"
                    spacing: CortetsuDesign.spacingCompact
                    Repeater {
                        model: root.plan?.steps ?? []
                        Row {
                            id: stepRow
                            required property string modelData
                            required property int index
                            width: parent.width
                            spacing: CortetsuDesign.spacingCompact
                            CortetsuText { id: number; width: 18; text: `${stepRow.index + 1}.`; color: CortetsuDesign.colorOnSurfaceVariant; horizontalAlignment: Text.AlignRight }
                            CortetsuText { width: parent.width - number.width - parent.spacing; text: stepRow.modelData; textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
                        }
                    }
                    CortetsuText {
                        width: parent.width
                        text: root.plan?.undo ? qsTr("Se puede deshacer: %1").arg(root.plan.undo.label) : qsTr("No se puede deshacer desde aquí")
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.labelMediumPx
                        wrapMode: Text.WordWrap
                    }
                    CortetsuText {
                        objectName: "planProof"
                        width: parent.width
                        visible: Nav.simulated(root.args[0] ?? "")
                        text: qsTr("Hasta ahora solo se ha probado en simulación: comprueba el resultado")
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.labelMediumPx
                        wrapMode: Text.WordWrap
                    }
                }
                Row {
                    anchors.right: parent.right
                    spacing: CortetsuDesign.spacingCompact
                    CortetsuButton {
                        objectName: "planCancel"
                        label: root.phase === "failed" ? qsTr("Cerrar") : qsTr("Cancelar")
                        disabled: root.phase === "applying"
                        onClicked: root.close()
                    }
                    CortetsuButton {
                        objectName: "planApply"
                        visible: root.phase === "ready" || root.phase === "applying"
                        active: !root.options.danger
                        danger: root.options.danger === true
                        icon: root.phase === "applying" ? "sync" : root.options.icon ?? "check"
                        label: root.phase === "applying" ? qsTr("Aplicando…") : root.options.label ?? qsTr("Hacerlo")
                        disabled: root.phase === "applying" || (root.plan?.steps?.length ?? 0) === 0
                        onClicked: root.apply()
                    }
                    CortetsuButton {
                        objectName: "planNext"
                        visible: root.phase === "failed" && !!root.error?.next && root.error.next.action !== "replan"
                        active: true
                        label: root.error?.next?.label ?? ""
                        onClicked: {
                            const action = root.error.next.action;
                            const args = root.args;
                            const options = root.options;
                            root.close();
                            if (action === "retry") root.ask(args, options);
                            else root.center.follow(action, null);
                        }
                    }
                }
            }
        }
    }
}
