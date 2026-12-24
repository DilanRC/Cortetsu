pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../theme"

// Vercel, laid out as its dashboard: your projects, one project with its
// deployments, and a deployment with its log. Which one is the ref.
CenterPage {
    id: root

    readonly property string project: ref.project ?? ref.repo ?? ""
    readonly property var part: loader.item

    crumbs: view === "" ? [] : view === "waiting" ? [{ label: qsTr("Te espera"), ref }] : [{ label: part?.projectName || project || "…", ref: { section: "vercel", view: "project", project: ref.project ?? part?.projectName ?? "", repo: ref.repo ?? "" } }]
        .concat(view === "deployment" ? [{ label: qsTr("Despliegue"), ref }] : [])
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
        // Another project or deployment is another view: nothing of the previous
        // one can stay on screen.
        readonly property string place: `${root.view} ${root.project} ${root.ref.id ?? ""}`
        function fill(): void {
            const file = ({ project: "VercelProject", deployment: "VercelDeployment" })[place.split(" ")[0]] ?? "VercelHome";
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
