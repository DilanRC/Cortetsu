import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// ‹ 1 2 3 › under the grid. `page` is 1-based. Many pages collapse to
// «1 2 3 4 5 … 1000» near the start and «1 … 8 9 10» elsewhere.
Row {
    id: root

    property int page: 1
    property int count: 1
    property bool busy: false
    signal pageRequested(int page)

    // 0 stands for the ellipsis.
    readonly property var numbers: {
        const last = root.count;
        if (last <= 7) return Array.from({ length: last }, (_, i) => i + 1);
        if (root.page <= 4) return [1, 2, 3, 4, 5, 0, last];
        if (root.page >= last - 3) return [1, 0, last - 4, last - 3, last - 2, last - 1, last];
        return [1, 0, root.page - 1, root.page, root.page + 1, 0, last];
    }

    spacing: 4
    visible: root.count > 1

    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
    component Box: Rectangle {
        id: box
        property string label
        property string glyph
        property bool current: false
        property bool enabledBox: true
        signal clicked()
        width: glyph ? 36 : Math.max(26, boxText.implicitWidth + 16)
        height: 26
        radius: We.radius
        color: current ? We.pageActive : boxMouse.containsMouse && enabledBox ? We.controlHover : We.control
        opacity: enabledBox ? 1 : 0.5
        activeFocusOnTab: enabledBox && label !== "…"
        Accessible.role: Accessible.Button
        Accessible.name: glyph ? glyph : label
        CortetsuIcon {
            anchors.centerIn: parent
            visible: box.glyph.length > 0
            text: box.glyph
            iconSize: CortetsuTypography.iconSmallPx
            color: We.text
        }
        CortetsuText {
            id: boxText
            anchors.centerIn: parent
            visible: box.glyph.length === 0
            text: box.label
            textSize: We.fontMedium
            color: box.current ? We.onFill : boxMouse.containsMouse ? We.text : We.author
        }
        MouseArea {
            id: boxMouse
            anchors.fill: parent
            enabled: box.enabledBox && box.label !== "…"
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: box.clicked()
        }
        Keys.onReturnPressed: if (box.enabledBox) box.clicked()
        Keys.onSpacePressed: if (box.enabledBox) box.clicked()
    }

    Box { glyph: "chevron_left"; enabledBox: root.page > 1 && !root.busy; onClicked: root.pageRequested(root.page - 1) }
    Repeater {
        model: root.numbers
        delegate: Box {
            required property int modelData
            label: modelData > 0 ? String(modelData) : "…"
            current: modelData === root.page
            enabledBox: !root.busy
            onClicked: root.pageRequested(modelData)
        }
    }
    Box { glyph: "chevron_right"; enabledBox: root.page < root.count && !root.busy; onClicked: root.pageRequested(root.page + 1) }
}
