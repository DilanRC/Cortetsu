pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../../components"
import "../../services"
import "../../services/ClaudeStream.js" as Stream
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// A quick conversation with Claude. The conversation lives in CortetsuClaude:
// closing this panel neither stops an answer nor forgets what was said.
FocusScope {
    id: root

    required property var screenState
    // In a window of its own (SurfaceWindowsHost).
    property bool pinned: false

    readonly property var models: [
        { id: "haiku", label: "Haiku" },
        { id: "sonnet", label: "Sonnet" },
        { id: "opus", label: "Opus" }
    ]
    readonly property bool empty: CortetsuClaude.messages.length === 0

    function openSurface(): void {
        if (CortetsuClaude.draft) {
            field.text = CortetsuClaude.draft;
            CortetsuClaude.draft = "";
            field.cursorPosition = field.length;
        }
        field.forceActiveFocus();
        talk.toEnd();
    }

    function close(): void {
        if (root.pinned)
            CortetsuShellState.unpin("claude");
        else
            root.screenState?.cortetsuState?.setRetained("claude", false);
    }

    // What was being written goes along.
    function togglePin(): void {
        CortetsuClaude.draft = field.text;
        field.clear();
        CortetsuShellState.togglePin("claude", root.screenState?.modelData);
    }

    function send(): void {
        if (!CortetsuClaude.ask(field.text))
            return;
        field.clear();
        // Not on the button, that now stops the answer.
        field.forceActiveFocus();
        talk.following = true;
        talk.toEnd();
    }

    // Only the web: an answer must not open files or programs.
    function follow(link: string): void {
        if (/^https?:\/\//i.test(link)) {
            CortetsuProcessLauncher.openUri(link);
            if (!root.pinned)
                root.close();
        }
    }

    component Said: Text {
        required property string words
        property bool markdown: true
        text: markdown ? Stream.shown(words, CortetsuDesign.colorPrimary) : words
        textFormat: markdown ? Text.MarkdownText : Text.PlainText
        wrapMode: Text.Wrap
        lineHeight: 1.25
        color: CortetsuDesign.colorOnSurface
        font.family: CortetsuDesign.fontUi
        font.pixelSize: CortetsuTypography.bodyPx
        Accessible.role: Accessible.StaticText
        Accessible.name: words
        onLinkActivated: link => root.follow(link)
        HoverHandler {
            enabled: parent.hoveredLink.length > 0
            cursorShape: Qt.PointingHandCursor
        }
    }

    CortetsuInkPanel {
        anchors.fill: parent
        radius: CortetsuDesign.radiusSurface
    }

    // A press on the panel itself must not reach what is behind.
    MouseArea {
        anchors.fill: parent
        Accessible.ignored: true
        onPressed: field.forceActiveFocus()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingSection
        spacing: CortetsuDesign.spacingStandard

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit

            CortetsuText {
                Layout.fillWidth: true
                text: qsTr("Claude")
                textSize: CortetsuTypography.titleLargePx
                font.family: CortetsuDesign.fontHeading
                font.weight: CortetsuDesign.headingWeight
            }
            CortetsuButton {
                objectName: "claudeClear"
                compact: true
                visible: !root.empty
                icon: "add_comment"
                label: ""
                tooltipText: qsTr("Empezar otra conversación")
                onClicked: {
                    CortetsuClaude.clear();
                    field.forceActiveFocus();
                }
            }
            CortetsuButton {
                objectName: "claudeTerminal"
                compact: true
                icon: "terminal"
                label: ""
                tooltipText: CortetsuClaude.session ? qsTr("Seguir esta conversación en la terminal") : qsTr("Abrir Claude en la terminal")
                disabled: CortetsuClaude.busy
                onClicked: {
                    CortetsuClaude.openTerminal();
                    if (!root.pinned)
                        root.close();
                }
            }
            CortetsuPinButton {
                objectName: "claudePin"
                pinned: root.pinned
                onClicked: root.togglePin()
            }
            CortetsuButton {
                compact: true
                icon: "close"
                label: ""
                tooltipText: qsTr("Cerrar")
                onClicked: root.close()
            }
        }

        CortetsuTabBar {
            objectName: "claudeModels"
            Layout.fillWidth: true
            accessibleName: qsTr("Modelo")
            model: root.models
            currentIndex: root.models.findIndex(model => model.id === CortetsuClaude.model)
            onSelected: index => CortetsuClaude.model = root.models[index].id
        }

        // design-lint: allow state-dead-end: the way out is the field right below, with the focus
        CortetsuStateMessage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.empty
            icon: "forum"
            title: qsTr("Pregunta lo que quieras")
            detail: qsTr("Aquí solo conversa: no ve tus archivos ni ejecuta nada. Usa tu cuenta de Claude Code y nada se envía hasta que pulsas Intro.")
        }

        Flickable {
            id: talk
            objectName: "claudeTalk"
            // Until someone scrolls up to read, the end stays in sight.
            property bool following: true
            function toEnd(): void {
                contentY = Math.max(0, contentHeight - height);
            }
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.empty
            clip: true
            contentWidth: width
            contentHeight: rows.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            onMovementEnded: following = atYEnd
            onContentHeightChanged: if (following) toEnd()
            onHeightChanged: if (following) toEnd()

            ColumnLayout {
                id: rows
                width: talk.width
                spacing: CortetsuDesign.spacingStandard

                Repeater {
                    model: ScriptModel {
                        values: CortetsuClaude.messages
                        objectProp: "id"
                    }

                    delegate: ColumnLayout {
                        id: message
                        required property var modelData
                        readonly property bool mine: modelData.role === "user"
                        Layout.fillWidth: true
                        // A layout grows no wider than its children ask, and a question asks for its bubble.
                        Layout.maximumWidth: rows.width
                        spacing: CortetsuDesign.spacingUnit

                        Rectangle {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: Math.min(rows.width * 0.85, asked.implicitWidth + CortetsuDesign.spacingStandard * 2)
                            Layout.preferredHeight: asked.implicitHeight + CortetsuDesign.spacingStandard
                            visible: message.mine
                            radius: CortetsuDesign.radiusMedium
                            color: Qt.alpha(CortetsuDesign.colorPrimary, 0.18)
                            Said {
                                id: asked
                                x: CortetsuDesign.spacingStandard
                                y: CortetsuDesign.spacingStandard / 2
                                width: parent.width - CortetsuDesign.spacingStandard * 2
                                words: message.mine ? message.modelData.text : ""
                                markdown: false
                            }
                        }
                        Said {
                            Layout.fillWidth: true
                            visible: !message.mine
                            words: message.mine ? "" : message.modelData.text
                        }
                        CortetsuButton {
                            compact: true
                            visible: !message.mine
                            icon: "content_copy"
                            label: qsTr("Copiar")
                            tooltipText: qsTr("Copiar la respuesta")
                            onClicked: {
                                Quickshell.clipboardText = message.modelData.text;
                                CortetsuToaster.toast(qsTr("Respuesta copiada"), "", "content_copy");
                            }
                        }
                    }
                }

                // Plain while it grows: half a list or half a link is not Markdown yet.
                Said {
                    objectName: "claudePartial"
                    Layout.fillWidth: true
                    visible: CortetsuClaude.busy
                    markdown: false
                    words: CortetsuClaude.partial || qsTr("Pensando…")
                    color: CortetsuClaude.partial ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: CortetsuClaude.error.length > 0
                    spacing: CortetsuDesign.spacingUnit
                    CortetsuText {
                        objectName: "claudeError"
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        color: CortetsuDesign.colorVermillion
                        text: CortetsuClaude.error === "login" ? qsTr("Claude Code no tiene la sesión iniciada. Ábrelo en la terminal para entrar.")
                            : CortetsuClaude.error === "limit" ? qsTr("Has llegado al límite de uso de Claude. Prueba más tarde.")
                            : CortetsuClaude.error === "gone" ? qsTr("Claude Code ya no guarda esta conversación. Si reintentas, empieza otra.")
                            : CortetsuClaude.error === "missing" ? qsTr("Claude Code no respondió. Comprueba que `claude` funciona en la terminal.")
                            : CortetsuClaude.error
                    }
                    CortetsuButton {
                        compact: true
                        icon: "refresh"
                        label: qsTr("Reintentar")
                        onClicked: CortetsuClaude.retry()
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit

            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(132, field.implicitHeight)
                TextArea {
                    id: field
                    objectName: "claudeField"
                    focus: true
                    wrapMode: TextEdit.Wrap
                    placeholderText: qsTr("Escribe a Claude")
                    font.family: CortetsuDesign.fontUi
                    font.pixelSize: CortetsuTypography.bodyPx
                    color: CortetsuDesign.colorOnSurface
                    placeholderTextColor: CortetsuDesign.colorOnSurfaceVariant
                    selectionColor: Qt.alpha(CortetsuDesign.colorPrimary, 0.56)
                    Accessible.name: placeholderText
                    background: Rectangle {
                        radius: CortetsuDesign.radiusMedium
                        color: Qt.alpha(CortetsuDesign.colorSurface, 0.6)
                        border.width: field.activeFocus ? 2 : 1
                        border.color: field.activeFocus ? CortetsuDesign.colorWashi : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.6)
                    }
                    // Enter sends; with Shift, a new line. Tab leaves the field.
                    Keys.onPressed: event => {
                        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                        if (enter && !(event.modifiers & Qt.ShiftModifier))
                            root.send();
                        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                            nextItemInFocusChain(event.key === Qt.Key_Tab).forceActiveFocus(Qt.TabFocusReason);
                        else
                            return;
                        event.accepted = true;
                    }
                }
            }
            CortetsuButton {
                objectName: "claudeSend"
                icon: CortetsuClaude.busy ? "stop" : "send"
                label: ""
                tooltipText: CortetsuClaude.busy ? qsTr("Detener la respuesta") : qsTr("Enviar")
                disabled: !CortetsuClaude.busy && field.text.trim().length === 0
                onClicked: CortetsuClaude.busy ? CortetsuClaude.stop() : root.send()
            }
        }
    }
}
