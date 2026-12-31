pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

Rectangle {
    id: root

    required property var entry
    required property bool selected
    // During a presentation: what it is and when, not what it says.
    property bool concealed: false
    // When it leaves the history by itself, in milliseconds; 0 if it stays.
    property real expiresAt: 0

    signal activateRequested()
    signal copyRequested()
    signal deleteRequested()
    signal pinRequested()
    signal expireRequested()
    signal selectRequested()

    Accessible.role: Accessible.ListItem
    Accessible.name: root.concealed ? root.concealedText : root.isImage ? qsTr("Imagen %1").arg(root.fileName) : root.trimmedValue.slice(0, 120)
    Accessible.description: root.pinned ? qsTr("Fijado · %1").arg(root.whenText) : root.whenText
    Accessible.selected: root.selected

    readonly property string value:
        String(entry?.value ?? "")

    readonly property string filePath:
        String(entry?.filePath ?? "")

    readonly property bool isImage:
        filePath.length > 0 && filePath !== "null"

    readonly property bool pinned:
        Boolean(entry?.pinned ?? false)

    readonly property string recorded:
        String(entry?.recorded ?? "")

    readonly property string trimmedValue:
        value.trim()

    readonly property bool isUrl:
        !isImage &&
        /^(https?:\/\/|www\.)/i.test(trimmedValue)

    readonly property bool looksCommand:
        !isImage &&
        !isUrl &&
        /^(sudo\s|cd\s|git\s|qs\s|pkill\s|kill\s|pacman\s|yay\s|paru\s|hyprctl\s|systemctl\s|journalctl\s|docker\s|lazydocker\s|cat\s|grep\s|ls\s|cp\s|mv\s|rm\s|curl\s|wget\s|npm\s|pnpm\s|bun\s|go\s|python\s|fish\s|bash\s|sh\s)/i
            .test(trimmedValue)

    readonly property string iconName:
        isImage
            ? "image"
            : isUrl
                ? "language"
                : looksCommand
                    ? "terminal"
                    : "content_paste"

    readonly property string fileName: {
        if (!isImage)
            return "";

        const parts = filePath.split("/");
        return parts.length > 0
            ? parts[parts.length - 1]
            : filePath;
    }

    readonly property string recordedDisplay: {
        let text = recorded.replace("T", " ");
        text = text.replace(/\.\d+.*$/, "");

        const parts = text.split(" ");

        if (parts.length >= 2)
            return `${parts[0]} · ${parts[1]}`;

        return text;
    }

    readonly property string concealedText: isImage ? qsTr("Imagen oculta") : qsTr("Texto oculto")
    readonly property string whenText: expiresAt > 0
        ? qsTr("%1 · se borra a las %2").arg(recordedDisplay).arg(Qt.locale().toString(new Date(expiresAt), CortetsuRegional.clockPattern)) : recordedDisplay

    readonly property color surfaceColour: CortetsuDesign.colorSurface
    readonly property color hoverColour: CortetsuDesign.colorSurfaceHigh
    readonly property color textPrimary: CortetsuDesign.colorOnSurface
    readonly property color textMuted: CortetsuDesign.colorOnSurfaceVariant
    readonly property color accent: CortetsuDesign.colorPrimary

    readonly property color accentSoft:
        Qt.alpha(accent, selected ? 0.18 : 0.11)

    implicitHeight:
        isImage ? 106 : 92

    radius: CortetsuDesign.radiusLarge

    color:
        selected
            ? Qt.alpha(accent, 0.14)
            : cardMouse.containsMouse
                ? hoverColour
                : surfaceColour

    border.width:
        selected ? 2 : 1

    border.color:
        selected
            ? Qt.alpha(accent, 0.82)
            : cardMouse.containsMouse
                ? Qt.alpha(accent, 0.24)
                : Qt.alpha(textMuted, 0.12)

    scale:
        cardMouse.containsMouse ? 1.006 : 1

    Behavior on color {
        ColorAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Behavior on border.color {
        ColorAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Rectangle {
        visible: root.selected
        anchors.left: parent.left
        anchors.leftMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height - 24
        radius: width / 2
        color: root.accent
    }

    MouseArea {
        id: cardMouse

        z: 0
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons:
            Qt.LeftButton |
            Qt.MiddleButton |
            Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onPressed:
            root.selectRequested()

        onDoubleClicked: event => {
            if (event.button === Qt.LeftButton)
                root.activateRequested();
        }

        onClicked: event => {
            if (event.button === Qt.MiddleButton)
                root.deleteRequested();
            else if (event.button === Qt.RightButton)
                root.pinRequested();
            else
                root.selectRequested();
        }
    }

    Row {
        z: 1

        anchors.fill: parent
        anchors.leftMargin: CortetsuDesign.spacingComfortable
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.bottomMargin: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingComfortable

        Rectangle {
            id: previewBox

            anchors.verticalCenter: parent.verticalCenter

            width:
                root.isImage ? 84 : 54

            height:
                root.isImage ? 84 : 54

            radius:
                root.isImage
                    ? CortetsuDesign.radiusMedium
                    : CortetsuDesign.radiusLarge

            color: root.accentSoft

            border.width: 1
            border.color:
                Qt.alpha(root.accent, root.selected ? 0.38 : 0.18)

            clip: true

            Image {
                visible: root.isImage && !root.concealed
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                source:
                    root.isImage && !root.concealed
                        ? `file://${root.filePath}`
                        : ""
                fillMode: Image.PreserveAspectCrop
                // Decoded at the thumbnail's size (twice, for HiDPI), not at the
                // size of a 4K screenshot.
                sourceSize.width: Math.max(1, width * 2)
                sourceSize.height: Math.max(1, height * 2)
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
            }

            CortetsuIcon {
                visible: !root.isImage || root.concealed
                anchors.centerIn: parent
                text: root.concealed ? "visibility_off" : root.iconName
                color: root.accent
                iconSize: CortetsuTypography.iconLargePx
            }
        }

        Column {
            id: copyColumn

            width:
                Math.max(
                    90,
                    parent.width -
                    previewBox.width -
                    actions.width -
                    42
                )

            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingCompact

            CortetsuText {
                width: parent.width

                text:
                    root.concealed ? root.concealedText
                        : root.isImage
                        ? qsTr("Imagen")
                        : root.value

                maximumLineCount:
                    root.isImage ? 1 : 2

                elide: Text.ElideRight
                wrapMode: Text.Wrap

                color:
                    !root.concealed && (root.isUrl || root.looksCommand)
                        ? root.accent
                        : root.textPrimary

                textSize: CortetsuTypography.bodyPx
            }

            CortetsuText {
                width: parent.width

                text:
                    root.isImage && !root.concealed
                        ? `${root.whenText} · ${root.fileName}`
                        : root.whenText

                maximumLineCount: 1
                elide: Text.ElideRight
                color: root.textMuted
                textSize: CortetsuTypography.labelSmallPx
            }
        }

        // Mouse shortcuts for what the keys already do on the selected item
        // (P pins, E expires, Shift+Enter copies, Supr deletes), so they stay out of the Tab
        // order instead of adding three stops per row.
        Row {
            id: actions

            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit

            CortetsuButton {
                compact: true
                activeFocusOnTab: false
                icon: root.pinned ? "keep" : "keep_off"
                label: ""
                active: root.pinned
                tooltipText: root.pinned ? qsTr("Soltar (P)") : qsTr("Fijar (P)")
                onClicked: {
                    root.selectRequested();
                    root.pinRequested();
                }
            }

            CortetsuButton {
                compact: true
                activeFocusOnTab: false
                icon: "timer"
                label: ""
                active: root.expiresAt > 0
                tooltipText: root.expiresAt > 0 ? qsTr("No borrarlo solo (E)") : qsTr("Borrar del historial en 10 minutos (E)")
                onClicked: {
                    root.selectRequested();
                    root.expireRequested();
                }
            }

            CortetsuButton {
                compact: true
                activeFocusOnTab: false
                icon: "content_copy"
                label: ""
                tooltipText: qsTr("Copiar (Mayús+Intro)")
                onClicked: {
                    root.selectRequested();
                    root.copyRequested();
                }
            }

            CortetsuButton {
                compact: true
                activeFocusOnTab: false
                icon: "delete"
                label: ""
                tooltipText: qsTr("Borrar (Supr)")
                onClicked: {
                    root.selectRequested();
                    root.deleteRequested();
                }
            }
        }
    }
}
