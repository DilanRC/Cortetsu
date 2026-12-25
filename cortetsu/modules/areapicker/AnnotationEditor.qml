pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../theme"
import "Annotations.js" as Annotations

// Draws over a capture: arrows, boxes, freehand, text, numbers, and what must
// not be read. The board is the capture in its own pixels, shown to fit, and
// the file is saved from the board, never from what fits on the screen.
FocusScope {
    id: root

    property url source
    // Where the drawn capture is written.
    property string path: ""
    property string tool: "arrow"
    property string colour: Annotations.COLOURS[0]
    // Of the window. With a scale of 1.25 the screen says 2.
    property real ratio: Screen.devicePixelRatio
    property int widthIndex: 1

    property var shapes: []
    property var undone: []
    // The one being drawn, and whether Escape was pressed once with work done.
    property var current: null
    property bool leaving: false
    // Until the owner takes the file, or clears it because it could not.
    property bool saving: false
    readonly property bool drawn: root.shapes.length > 0
    readonly property real unit: Annotations.unit(Math.max(1, picture.implicitWidth), Math.max(1, picture.implicitHeight))
    readonly property real stroke: root.unit * Annotations.WIDTHS[root.widthIndex] / 100

    // `copy`: the person wants it on the clipboard, not the card back.
    // `written`: there is a file at `path`; without a stroke there is none.
    signal finished(bool copy, bool written)
    signal cancelled()
    signal failed()

    readonly property var names: ({
        arrow: qsTr("Flecha"), line: qsTr("Línea"), rect: qsTr("Rectángulo"), ellipse: qsTr("Elipse"),
        pen: qsTr("Lápiz"), marker: qsTr("Marcador"), text: qsTr("Texto"), number: qsTr("Número"),
        pixelate: qsTr("Pixelar"), cover: qsTr("Tapar")
    })
    readonly property var colourNames: [qsTr("Rojo"), qsTr("Ámbar"), qsTr("Verde"), qsTr("Azul"), qsTr("Blanco"), qsTr("Negro")]
    readonly property var widthNames: [qsTr("Trazo fino"), qsTr("Trazo medio"), qsTr("Trazo grueso")]

    function add(shape: var): void {
        if (root.saving || !Annotations.worth(shape))
            return;
        root.shapes = root.shapes.concat([shape]);
        root.undone = [];
        root.leaving = false;
    }

    function undo(): void {
        if (root.saving || root.shapes.length === 0)
            return;
        root.undone = root.undone.concat(root.shapes.slice(-1));
        root.shapes = root.shapes.slice(0, -1);
    }

    function redo(): void {
        if (root.saving || root.undone.length === 0)
            return;
        root.shapes = root.shapes.concat(root.undone.slice(-1));
        root.undone = root.undone.slice(0, -1);
    }

    function endText(keep: bool): void {
        if (!words.visible)
            return;
        const text = words.text;
        words.visible = false;
        words.text = "";
        if (keep)
            root.add({ tool: "text", colour: root.colour, stroke: root.stroke, x: words.x, y: words.y, text });
        board.forceActiveFocus();
    }

    // Return ends the drawing, so a button clicked with the pointer gives the
    // keyboard back. One reached with Tab keeps it.
    function handBack(button: CortetsuButton): void {
        if (button.hovered)
            board.forceActiveFocus();
    }

    function leave(): void {
        if (root.saving)
            return;
        if (words.visible) {
            root.endText(false);
        } else if (root.drawn && !root.leaving) {
            root.leaving = true;
        } else {
            root.cancelled();
        }
    }

    function finish(copy: bool): void {
        root.endText(true);
        if (root.saving)
            return;
        if (!root.drawn) {
            root.finished(copy, false);
            return;
        }
        root.saving = true;
        // The next frame has the last stroke on it.
        settled.copy = copy;
        settled.restart();
    }

    function write(copy: bool): void {
        const started = sheet.grabToImage(result => {
            if (result.saveToFile(root.path)) {
                root.finished(copy, true);
            } else {
                root.saving = false;
                root.failed();
            }
        }, Qt.size(Math.ceil(picture.implicitWidth / root.ratio), Math.ceil(picture.implicitHeight / root.ratio)));
        if (!started) {
            root.saving = false;
            root.failed();
        }
    }

    Timer {
        id: settled
        property bool copy: false
        interval: 60
        onTriggered: root.write(copy)
    }

    focus: true
    Keys.onEscapePressed: root.leave()
    Keys.onReturnPressed: root.finish(false)
    Keys.onEnterPressed: root.finish(false)
    Keys.onPressed: event => {
        const control = event.modifiers & Qt.ControlModifier;
        if (control && event.key === Qt.Key_Z)
            event.modifiers & Qt.ShiftModifier ? root.redo() : root.undo();
        else if (control && event.key === Qt.Key_Y)
            root.redo();
        else if (control && event.key === Qt.Key_S)
            root.finish(false);
        else if (control && event.key === Qt.Key_C)
            root.finish(true);
        else if (!control && event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
            root.tool = Annotations.ORDER[(event.key - Qt.Key_0 + 9) % 10];
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(CortetsuDesign.colorScrim, 0.72)
    }

    Item {
        id: stage
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: bar.top
        anchors.margins: CortetsuDesign.spacingSection

        // Where the capture ends, on a ground as dark as itself.
        Rectangle {
            anchors.centerIn: parent
            width: board.width * board.shown + 2
            height: board.height * board.shown + 2
            color: "transparent"
            border.width: 1
            border.color: CortetsuDesign.colorOutline
        }

        Item {
            id: board
            objectName: "board"
            // The scope would give the keyboard back to the last button used.
            focus: true
            // A small area is shown larger, whole pixels up to three times.
            readonly property real fit: Math.min(stage.width / Math.max(1, width), stage.height / Math.max(1, height))
            readonly property real shown: fit >= 1 ? Math.min(3, Math.floor(fit)) : fit
            width: Math.max(1, picture.implicitWidth)
            height: Math.max(1, picture.implicitHeight)
            anchors.centerIn: parent
            scale: shown

            // What is saved, one of its pixels for each of the file. A grab is
            // asked for in units of the window, and at 1.25 no number of them
            // is 602 pixels: this is the next size that exists, and what is
            // left over on the right and below is empty and cut from the file.
            Item {
                id: sheet
                objectName: "sheet"
                width: Math.round(Math.ceil(board.width / root.ratio) * root.ratio)
                height: Math.round(Math.ceil(board.height / root.ratio) * root.ratio)

                Image {
                    id: picture
                    objectName: "picture"
                    source: root.source
                    cache: false
                    smooth: board.shown < 1
                }

                // Under the drawing, so an arrow can point at what was hidden.
                Repeater {
                    model: root.shapes.filter(Annotations.hides)
                    Hidden { required property var modelData; shape: modelData }
                }
                Hidden { shape: root.current && Annotations.hides(root.current) ? root.current : null }

                Canvas {
                    id: ink
                    z: 2
                    width: board.width
                    height: board.height
                    readonly property var all: root.shapes
                    onAllChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        for (const shape of all)
                            if (!Annotations.hides(shape))
                                Annotations.draw(ctx, shape, CortetsuDesign.fontUi);
                    }
                }
            }

            // Alone on its own layer: what is done is not painted again with
            // every move of the pointer.
            Canvas {
                anchors.fill: parent
                readonly property var shape: root.current && !Annotations.hides(root.current) ? root.current : null
                onShapeChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    if (shape)
                        Annotations.draw(ctx, shape, CortetsuDesign.fontUi);
                }
            }

            MouseArea {
                objectName: "drawing"
                anchors.fill: parent
                enabled: !root.saving
                cursorShape: root.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                onPressed: event => {
                    root.endText(true);
                    board.forceActiveFocus();
                    root.leaving = false;
                    const gesture = Annotations.TOOLS[root.tool].gesture;
                    if (gesture !== "click") {
                        root.current = Annotations.begin(root.tool, event.x, event.y, root.colour, root.stroke);
                    } else if (root.tool === "number") {
                        root.add(Object.assign(Annotations.begin("number", event.x, event.y, root.colour, root.stroke),
                            { number: Annotations.nextNumber(root.shapes) }));
                    } else {
                        words.x = event.x;
                        words.y = event.y - words.font.pixelSize / 2;
                        words.visible = true;
                        words.forceActiveFocus();
                    }
                }
                onPositionChanged: event => {
                    if (root.current)
                        root.current = Annotations.extend(root.current,
                            Math.max(0, Math.min(width, event.x)), Math.max(0, Math.min(height, event.y)),
                            event.modifiers & Qt.ShiftModifier);
                }
                onReleased: {
                    const shape = root.current;
                    root.current = null;
                    root.add(shape);
                }
                onCanceled: root.current = null
            }

            TextInput {
                id: words
                objectName: "words"
                visible: false
                width: Math.max(implicitWidth, font.pixelSize)
                color: root.colour
                font.family: CortetsuDesign.fontUi
                font.bold: true
                font.pixelSize: Annotations.textSize({ stroke: root.stroke })
                selectionColor: CortetsuDesign.colorPrimary
                Accessible.name: qsTr("Texto sobre la captura")
                Keys.onEscapePressed: root.endText(false)
                Keys.onReturnPressed: root.endText(true)
                Keys.onEnterPressed: root.endText(true)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -4 / board.shown
                    z: -1
                    color: Qt.alpha(CortetsuDesign.colorScrim, 0.4)
                    border.width: 1 / board.shown
                    border.color: CortetsuDesign.colorIndicator
                }
            }
        }
    }

    CortetsuSurface {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: CortetsuDesign.spacingSection
        width: rows.width + CortetsuDesign.spacingComfortable * 2
        height: rows.implicitHeight + CortetsuDesign.spacingStandard * 2
        radiusValue: CortetsuDesign.radiusLarge
        baseColor: CortetsuDesign.colorSurfaceHigh
        outlined: true

        Flow {
            id: rows
            anchors.centerIn: parent
            // One line where it fits. A Flow does not say how long that line is.
            readonly property real line: [tools, colours, strokes, actions].reduce((total, group) => total + group.width, spacing * 3)
            width: Math.min(line, bar.parent.width - (CortetsuDesign.spacingSection + CortetsuDesign.spacingComfortable) * 2)
            spacing: CortetsuDesign.spacingComfortable

            Row {
                id: tools
                spacing: CortetsuDesign.spacingUnit
                Repeater {
                    model: Annotations.ORDER
                    CortetsuButton {
                        id: toolButton
                        required property string modelData
                        required property int index
                        objectName: `tool-${modelData}`
                        compact: true
                        active: root.tool === modelData
                        icon: Annotations.TOOLS[modelData].icon
                        tooltipText: qsTr("%1 (%2)").arg(root.names[modelData]).arg((index + 1) % 10)
                        Accessible.checkable: true
                        Accessible.checked: active
                        onClicked: {
                            root.tool = modelData;
                            root.handBack(toolButton);
                        }
                    }
                }
            }

            Row {
                id: colours
                spacing: CortetsuDesign.spacingUnit
                Repeater {
                    model: Annotations.COLOURS
                    Rectangle {
                        id: swatch
                        required property string modelData
                        required property int index
                        readonly property bool chosen: root.colour === modelData
                        objectName: `colour-${index}`
                        width: undoButton.implicitHeight
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: swatch.chosen || swatch.activeFocus ? 2 : 0
                        border.color: swatch.activeFocus ? CortetsuDesign.colorWashi : CortetsuDesign.colorIndicator
                        activeFocusOnTab: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: root.colourNames[index]
                        Accessible.checked: swatch.chosen
                        Accessible.onPressAction: root.colour = modelData
                        Keys.onSpacePressed: root.colour = modelData
                        Keys.onReturnPressed: root.colour = modelData
                        Keys.onEnterPressed: root.colour = modelData

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 8
                            height: width
                            radius: width / 2
                            color: swatch.modelData
                            border.width: 1
                            border.color: CortetsuDesign.colorOutline
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.colour = swatch.modelData
                        }
                    }
                }
            }

            Row {
                id: strokes
                spacing: CortetsuDesign.spacingUnit
                Repeater {
                    model: Annotations.WIDTHS.length
                    CortetsuButton {
                        id: widthButton
                        required property int index
                        objectName: `width-${index}`
                        compact: true
                        active: root.widthIndex === index
                        icon: ["pen_size_1", "pen_size_3", "pen_size_5"][index]
                        tooltipText: root.widthNames[index]
                        Accessible.checkable: true
                        Accessible.checked: active
                        onClicked: {
                            root.widthIndex = index;
                            root.handBack(widthButton);
                        }
                    }
                }
            }

            Row {
                id: actions
                spacing: CortetsuDesign.spacingUnit
                CortetsuButton {
                    id: undoButton
                    objectName: "undo"
                    compact: true
                    icon: "undo"
                    disabled: !root.drawn || root.saving
                    tooltipText: qsTr("Deshacer (Ctrl+Z)")
                    onClicked: {
                        root.undo();
                        root.handBack(undoButton);
                    }
                }
                CortetsuButton {
                    id: redoButton
                    objectName: "redo"
                    compact: true
                    icon: "redo"
                    disabled: root.undone.length === 0 || root.saving
                    tooltipText: qsTr("Rehacer (Ctrl+Y)")
                    onClicked: {
                        root.redo();
                        root.handBack(redoButton);
                    }
                }
                CortetsuButton {
                    objectName: "leave"
                    compact: true
                    danger: root.leaving
                    disabled: root.saving
                    icon: "close"
                    label: root.leaving ? qsTr("¿Descartar lo dibujado?") : ""
                    tooltipText: qsTr("Salir sin guardar (Escape)")
                    onClicked: root.leave()
                }
                CortetsuButton {
                    objectName: "copyDone"
                    compact: true
                    disabled: root.saving
                    icon: "content_copy"
                    label: qsTr("Copiar")
                    tooltipText: qsTr("Copiar con lo dibujado (Ctrl+C)")
                    onClicked: root.finish(true)
                }
                CortetsuButton {
                    objectName: "done"
                    compact: true
                    active: true
                    disabled: root.saving
                    icon: "check"
                    label: qsTr("Listo")
                    tooltipText: qsTr("Terminar (Intro)")
                    onClicked: root.finish(false)
                }
            }
        }
    }

    component Hidden: Item {
        id: hidden
        property var shape: null
        readonly property var area: shape ? Annotations.box(shape) : { x: 0, y: 0, width: 0, height: 0 }
        readonly property var blocks: shape ? Annotations.blocks(shape) : { across: 1, down: 1 }
        readonly property bool plain: shape?.tool === "cover"
        visible: !!shape
        // A block shows the capture: over a cover it would bring it back.
        z: plain ? 1 : 0
        x: area.x
        y: area.y
        width: area.width
        height: area.height

        Rectangle {
            anchors.fill: parent
            visible: hidden.plain
            color: hidden.plain ? hidden.shape.colour : "transparent"
        }
        ShaderEffectSource {
            anchors.fill: parent
            visible: !hidden.plain
            sourceItem: hidden.shape && !hidden.plain ? picture : null
            sourceRect: Qt.rect(hidden.area.x, hidden.area.y, hidden.area.width, hidden.area.height)
            textureSize: Qt.size(hidden.blocks.across, hidden.blocks.down)
            smooth: false
        }
    }
}
