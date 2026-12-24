pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../settings/controls"
import "../CenterText.js" as Words

// The deployments of a project. It is asked for by its name, or by the GitHub
// repository it builds when one comes from there.
CenterPage {
    id: root

    readonly property var project: (projects.data?.projects ?? []).find(one => ref.project ? one.name === ref.project : one.repo?.toLowerCase() === String(ref.repo ?? "").toLowerCase()) ?? null
    readonly property string projectName: project?.name ?? ref.project ?? ""
    readonly property string branch: ref.branch ?? ""
    property string target: "all"
    property bool failed: false

    client: projectName ? listing : projects
    list: rows
    function snapshot(): var { return { target, failed, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.target = state.target ?? "all"; root.failed = state.failed === true; rows.restore(state); }

    CenterClient { id: projects; center: root.center; section: "vercel"; args: ["vercel", "projects"]; freshFor: 120 }
    CenterClient {
        id: listing
        center: root.center
        section: "vercel"
        active: root.projectName !== ""
        args: root.projectName ? ["vercel", "deployments", "--project", root.projectName].concat(root.target !== "all" ? ["--target", root.target] : [], root.failed ? ["--state", "ERROR"] : [], root.branch ? ["--branch", root.branch] : []) : []
    }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            SettingSegmented {
                accessibleName: qsTr("Entorno")
                current: root.target
                options: [{ value: "all", label: qsTr("Todos") }, { value: "production", label: qsTr("Producción") }, { value: "preview", label: qsTr("Vista previa") }]
                onChosen: value => root.target = value
            }
            CortetsuButton { pill: true; active: root.failed; icon: "cancel"; label: qsTr("Fallidos"); onClicked: root.failed = !root.failed }
            CortetsuButton { pill: true; visible: root.branch !== ""; active: true; icon: "close"; label: qsTr("Rama %1").arg(root.branch); tooltipText: qsTr("Ver todas las ramas"); onClicked: root.go({ section: "vercel", view: "project", project: root.projectName }) }
            CortetsuButton { visible: !!root.project?.repo && root.center.sectionOn("github"); icon: "code"; label: root.project?.repo ?? ""; tooltipText: qsTr("Ver el repositorio"); onClicked: root.go({ section: "github", view: "repo", repo: root.project.repo, tab: "pulls" }) }
            CortetsuButton { visible: root.project?.production?.state === "READY"; icon: "open_in_new"; label: qsTr("Visitar"); onClicked: root.center.openUrl(root.project.production.url) }
        }
    }
    CenterList {
        id: rows
        objectName: "vercelDeployments"
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: root.projectName ? listing : projects
        model: root.projectName ? listing.data?.deployments ?? [] : []
        readonly property bool filtered: root.target !== "all" || root.failed || root.branch !== ""
        emptyIcon: "rocket_launch"
        emptyTitle: !root.projectName ? qsTr("Ningún proyecto de Vercel usa %1").arg(root.ref.repo ?? "") : filtered ? qsTr("Ningún despliegue con estos filtros") : qsTr("Todavía no hay despliegues")
        emptyAction: !root.projectName ? qsTr("Ver los proyectos") : filtered ? qsTr("Ver todos") : qsTr("Abrir Vercel")
        onEmptyActivated: {
            if (!root.projectName) return root.go("vercel");
            if (!filtered) return root.center.openUrl("https://vercel.com/dashboard");
            root.target = "all";
            root.failed = false;
            if (root.branch) root.go({ section: "vercel", view: "project", project: root.projectName });
        }
        delegate: CenterRow {
            required property var modelData
            readonly property var said: Words.deployment(modelData.state)
            icon: said.icon
            iconColor: CenterTone.of(said.tone)
            title: modelData.commitMessage || modelData.url
            detail: `${modelData.target === "production" ? qsTr("Producción") : qsTr("Vista previa")} · ${modelData.branch} · ${String(modelData.commit ?? "").slice(0, 7)}`
            badge: said.text
            badgeColor: CenterTone.of(said.tone)
            meta: Words.ago(modelData.createdAt)
            onClicked: root.go({ section: "vercel", view: "deployment", project: root.projectName, id: modelData.id })
        }
    }
}
