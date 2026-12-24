import QtQuick
import "../../theme"

// What every section is. Content sets `ref` (where it is) and hands back the
// `state` it gave when it was left.
FocusScope {
    id: root

    required property var center
    property var ref: ({ section: "" })
    readonly property string view: ref.view ?? ""
    // Breadcrumb after the section's name: [{ label, ref }], the last is here.
    property var crumbs: []
    // The CenterClient the header speaks of: its time, its copy, its reload.
    property var client: null
    // The list J, K and the arrows move in.
    property var list: null
    // Something can be created here with C.
    property bool creates: false
    // What the section adds to its options (an account, a default list).
    property Component optionsComponent: null
    readonly property bool narrow: width < 760

    signal create()
    signal reload()
    onReload: client?.reload()

    function go(ref: var): void { root.center.go(ref); }
    // A section with filters or places to remember overrides both.
    function snapshot(): var { return root.list ? { index: root.list.currentIndex, y: root.list.contentY } : null; }
    function restore(state: var): void { if (state && root.list) root.list.restore(state); }
    function focusFirst(): void { (root.list ?? root).forceActiveFocus(); }
}
