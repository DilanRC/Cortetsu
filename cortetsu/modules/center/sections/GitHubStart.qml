pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../launcher/services" as Launcher

// From an issue to working on it: the folder where the repository is, its
// branch and the editor that had it open. The folders come from the editors'
// own recents (as in the launcher) and from where repositories usually live.
Column {
    id: root

    required property var center
    property var item: null
    readonly property var recents: Launcher.Projects.all
    readonly property var folders: clones.data?.clones ?? []

    spacing: CortetsuDesign.spacingUnit
    // Only one place to work in: nothing to choose, the plan names it. Once
    // each time this opens, not when the folder is read again.
    property bool offered: false
    function offer(): void {
        if (!visible || offered || folders.length !== 1) return;
        offered = true;
        // Never over another plan being read.
        if (!center.deciding) begin(folders[0].path);
    }
    onFoldersChanged: offer()
    onVisibleChanged: {
        offered = false;
        if (visible && Launcher.Projects.status === "idle") Launcher.Projects.load();
        offer();
    }

    function begin(folder: string): void {
        root.center.plan(["github", "start", root.item.repo, String(root.item.number), "--path", folder], {
            label: qsTr("Crear la rama y abrir"), icon: "play_arrow", section: "github", text: qsTr("Rama lista en %1").arg(folder.split("/").pop()),
            done: () => root.edit(folder) });
    }
    function edit(folder: string): void {
        const known = root.recents.find(entry => entry.path === folder && entry.exe);
        if (known) CortetsuProcessLauncher.launchPersistent([known.exe, folder], folder, known.ide);
        else CortetsuProcessLauncher.openUri(folder);
    }

    CenterClient {
        id: clones
        center: root.center
        active: root.visible && !!root.item && Launcher.Projects.status === "ready"
        args: root.item ? ["github", "clones", root.item.repo].concat(root.recents.slice(0, 30).reduce((all, entry) => all.concat(["--in", entry.path]), [])) : []
    }
    CortetsuText {
        width: parent.width
        text: root.folders.length > 0 ? qsTr("¿En qué carpeta?") : clones.loading || Launcher.Projects.status !== "ready" ? qsTr("Buscando el repositorio en este equipo…")
            : clones.error ? clones.error.message : qsTr("No está clonado en este equipo.")
        textSize: CortetsuTypography.labelMediumPx
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
    }
    Repeater {
        model: root.folders
        CenterRow {
            required property var modelData
            required property int index
            objectName: `startFolder${index}`
            width: root.width
            activeFocusOnTab: true
            icon: "folder_code"
            title: modelData.path.split("/").pop()
            detail: qsTr("%1 · rama %2").arg(Launcher.Projects.shorten(modelData.path)).arg(modelData.branch)
            Keys.onReturnPressed: clicked()
            onClicked: root.begin(modelData.path)
        }
    }
    CortetsuButton {
        width: parent.width
        visible: !clones.loading && root.folders.length === 0 && Launcher.Projects.status === "ready"
        icon: "content_copy"
        label: qsTr("Copiar la orden para clonarlo")
        onClicked: root.center.copy(`gh repo clone ${root.item.repo}`, qsTr("Orden"))
    }
}
