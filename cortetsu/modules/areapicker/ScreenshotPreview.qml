import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography

// The card shown after an area capture. Nothing here touches the file: each
// button asks the owner (AreaPicker) to run the action. Left alone, the
// capture is saved, so closing it by accident never loses it.
CortetsuSurface {
    id: root

    property url source
    // An action is running; the buttons wait for it.
    property bool busy: false
    property int autoSaveMs: 10000
    readonly property bool held: hover.hovered
    // What the capture says once read: { text, codes, missing }.
    property var said: null

    signal copyRequested()
    signal saveRequested()
    signal editRequested()
    signal discardRequested()
    signal readRequested()
    signal backRequested()
    signal textRequested(string text)
    signal linkRequested(string url)

    implicitWidth: 360
    implicitHeight: column.implicitHeight + CortetsuDesign.spacingStandard * 2
    radiusValue: CortetsuDesign.radiusLarge
    baseColor: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.96)
    outlined: true

    // Restarts on every new image: an edited capture gets the full time again.
    onSourceChanged: autoSave.restart()

    HoverHandler { id: hover }

    Timer {
        id: autoSave
        objectName: "autoSave"
        interval: root.autoSaveMs
        // Reading takes its time: the text stays until one is done with it.
        running: !root.held && !root.busy && !root.said
        onTriggered: root.saveRequested()
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingStandard

        Image {
            objectName: "thumbnail"
            visible: !root.said
            Layout.fillWidth: true
            Layout.preferredHeight: 200
            source: root.source
            cache: false
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 720
        }

        // What a code hides is read before anything is done with it: it never
        // opens on its own, and its whole address shows.
        Repeater {
            model: root.said?.codes ?? []
            ColumnLayout {
                id: code
                required property string modelData
                required property int index
                Layout.fillWidth: true
                spacing: CortetsuDesign.spacingUnit
                CortetsuText {
                    objectName: `code${code.index}`
                    Layout.fillWidth: true
                    text: code.modelData
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 6
                    elide: Text.ElideRight
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: CortetsuDesign.spacingUnit
                    CortetsuButton {
                        objectName: `copyCode${code.index}`
                        Layout.fillWidth: true
                        compact: true
                        active: !root.said?.text
                        icon: "qr_code_2"
                        label: qsTr("Copiar el código")
                        onClicked: root.textRequested(code.modelData)
                    }
                    CortetsuButton {
                        objectName: `openCode${code.index}`
                        Layout.fillWidth: true
                        visible: /^https?:\/\/\S+$/.test(code.modelData)
                        compact: true
                        icon: "open_in_new"
                        label: qsTr("Abrir la dirección")
                        onClicked: root.linkRequested(code.modelData)
                    }
                }
            }
        }
        Flickable {
            visible: !!root.said?.text
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(260, words.implicitHeight)
            contentHeight: words.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: words
                objectName: "words"
                width: parent.width
                text: root.said?.text ?? ""
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                persistentSelection: true
                wrapMode: TextEdit.Wrap
                color: CortetsuDesign.colorOnSurface
                selectionColor: Qt.alpha(CortetsuDesign.colorPrimary, 0.56)
                font.family: CortetsuDesign.fontUi
                font.pixelSize: CortetsuConfig.textPx(CortetsuTypography.bodyPx)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
        CortetsuText {
            objectName: "nothing"
            Layout.fillWidth: true
            visible: !!root.said && !root.said.text && root.said.codes.length === 0
            text: root.said?.missing.length > 0 ? qsTr("Para leer capturas falta instalar %1.").arg(root.said.missing.join(qsTr(" y ")))
                : qsTr("No hay texto ni códigos que se puedan leer.")
            wrapMode: Text.WordWrap
        }
        RowLayout {
            visible: !!root.said
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit
            CortetsuButton {
                objectName: "copyText"
                visible: !!root.said?.text
                Layout.fillWidth: true
                compact: true
                active: true
                icon: "content_copy"
                label: words.selectedText ? qsTr("Copiar lo elegido") : qsTr("Copiar el texto")
                onClicked: root.textRequested(words.selectedText || words.text)
            }
            CortetsuButton {
                objectName: "back"
                Layout.fillWidth: true
                compact: true
                icon: "image"
                label: qsTr("Volver a la imagen")
                onClicked: root.backRequested()
            }
        }

        RowLayout {
            visible: !root.said
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit

            CortetsuButton {
                objectName: "copy"
                Layout.fillWidth: true
                compact: true
                active: true
                icon: "content_copy"
                label: qsTr("Copiar")
                disabled: root.busy
                onClicked: root.copyRequested()
            }
            CortetsuButton {
                objectName: "save"
                Layout.fillWidth: true
                compact: true
                icon: "save"
                label: qsTr("Guardar")
                disabled: root.busy
                onClicked: root.saveRequested()
            }
            CortetsuButton {
                objectName: "edit"
                Layout.fillWidth: true
                compact: true
                icon: "edit"
                label: qsTr("Editar")
                disabled: root.busy
                onClicked: root.editRequested()
            }
            CortetsuButton {
                objectName: "read"
                compact: true
                icon: "document_scanner"
                tooltipText: qsTr("Leer el texto y los códigos QR")
                disabled: root.busy
                onClicked: root.readRequested()
            }
            CortetsuButton {
                objectName: "discard"
                compact: true
                danger: true
                icon: "delete"
                tooltipText: qsTr("Descartar")
                disabled: root.busy
                onClicked: root.discardRequested()
            }
        }

        CortetsuText {
            visible: !root.said
            Layout.fillWidth: true
            text: qsTr("Si no eliges nada, se guarda en Capturas.")
            color: CortetsuDesign.colorOutline
            font.pixelSize: CortetsuTypography.labelSmallPx
            elide: Text.ElideRight
        }
    }
}
