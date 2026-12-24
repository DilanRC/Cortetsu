import QtQuick
import "../../components"

// The tabs of a section. In a scope of their own: a chosen CortetsuTab asks for
// the focus when it is built, and the counts in the labels build it again with
// every reading, which took the keyboard from the list.
FocusScope {
    id: root
    property alias model: bar.model
    property alias currentIndex: bar.currentIndex
    property alias accessibleName: bar.accessibleName
    signal selected(int index)

    implicitWidth: bar.implicitWidth
    implicitHeight: bar.implicitHeight
    CortetsuTabBar { id: bar; anchors.fill: parent; onSelected: index => root.selected(index) }
}
