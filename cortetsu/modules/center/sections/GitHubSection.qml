pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../theme"

// GitHub, laid out as the site: your repositories, one repository with its
// tabs, and from there a pull request, an issue or a run. Which one is the ref.
CenterPage {
    id: root

    readonly property string repo: ref.repo ?? ""
    readonly property var part: loader.item

    crumbs: view === "" ? [] : view === "waiting" ? [{ label: qsTr("Te espera"), ref }] : [{ label: repo, ref: { section: "github", view: "repo", repo, tab: ref.view === "run" ? "actions" : ref.kind === "issue" ? "issues" : "pulls" } }]
        .concat(view === "item" ? [{ label: `#${ref.number}`, ref }] : view === "run" ? [{ label: qsTr("Ejecución"), ref }] : [])
    client: part?.client ?? null
    list: part?.list ?? null
    // The view may not be there yet when the place is given back.
    property var pendingState: null
    function snapshot(): var { return part?.snapshot() ?? null; }
    function restore(state: var): void {
        root.pendingState = state;
        if (root.part) { root.part.restore(state); root.pendingState = null; }
    }
    function focusFirst(): void { part ? part.focusFirst() : root.forceActiveFocus(); }
    onReload: part?.reload()

    Loader {
        id: loader
        anchors.fill: parent
        focus: true
        // Another repository or number is another view: nothing of the previous
        // one can stay on screen.
        readonly property string place: `${root.view} ${root.repo} ${root.ref.number ?? ""} ${root.ref.run ?? ""}`
        function fill(): void {
            const file = ({ repo: "GitHubRepo", item: "GitHubItem", run: "GitHubRun" })[place.split(" ")[0]] ?? "GitHubHome";
            setSource(Qt.resolvedUrl(`${file}.qml`), { center: root.center, ref: Qt.binding(() => root.ref) });
        }
        onPlaceChanged: { source = ""; fill(); }
        Component.onCompleted: if (!item) fill()
        onLoaded: {
            if (root.pendingState) { item.restore(root.pendingState); root.pendingState = null; }
            Qt.callLater(root.focusFirst);
        }
    }
}
