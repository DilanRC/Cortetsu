pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../settings/controls"
import "../CenterText.js" as Words

// One repository: its header, its tabs and the list of the chosen one.
CenterPage {
    id: root

    readonly property string repo: ref.repo ?? ""
    readonly property var tabs: ["pulls", "issues", "actions"]
    readonly property string tab: tabs.includes(ref.tab) ? ref.tab : "pulls"
    readonly property bool actions: tab === "actions"
    readonly property var facts: header.data
    property string state_: "open"
    property bool mine: false
    // What is asked for, a moment after the typing stops.
    property string asked: ""

    client: listing
    list: rows

    function snapshot(): var { return { state: state_, mine, search: search.text, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void {
        if (!state) return;
        root.state_ = state.state ?? "open";
        root.mine = state.mine === true;
        search.text = state.search ?? "";
        root.asked = search.text.trim();
        rows.restore(state);
    }
    onReload: header.reload()

    CenterClient { id: header; center: root.center; section: "github"; args: ["github", "repo", root.repo]; freshFor: 300 }
    CenterClient {
        id: listing
        center: root.center
        section: "github"
        args: root.actions ? ["github", "runs", root.repo].concat(root.state_ === "failed" ? ["--status", "failure"] : [])
            : ["github", "items", root.repo, "--kind", root.tab === "issues" ? "issue" : "pr", "--state", ["open", "closed", "all"].includes(root.state_) ? root.state_ : "open"]
                .concat(root.mine ? ["--mine"] : [], root.asked ? ["--search", root.asked] : [])
    }
    Timer { id: wait; interval: 350; onTriggered: root.asked = search.text.trim().replace(/^-+/, "") }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        Item {
            width: parent.width
            height: Math.max(names.implicitHeight, links.implicitHeight)
            Column {
                id: names
                anchors { left: parent.left; right: links.left; rightMargin: CortetsuDesign.spacingStandard }
                spacing: 2
                CortetsuText {
                    width: parent.width
                    text: root.facts?.description ?? ""
                    visible: text.length > 0
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                CortetsuText {
                    width: parent.width
                    text: root.facts ? [root.facts.private ? qsTr("Privado") : qsTr("Público"), qsTr("rama %1").arg(root.facts.defaultBranch),
                        Words.plural(root.facts.stars, "estrella", "estrellas"), qsTr("actualizado %1").arg(Words.ago(root.facts.pushedAt))].join(" · ") : " "
                    textSize: CortetsuTypography.labelMediumPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }
            Row {
                id: links
                anchors.right: parent.right
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { compact: true; icon: "rocket_launch"; label: qsTr("Despliegues"); visible: root.center.sectionOn("vercel"); onClicked: root.go({ section: "vercel", view: "project", repo: root.repo }) }
                CortetsuButton { compact: true; icon: "open_in_new"; label: "GitHub"; tooltipText: qsTr("Abrir el repositorio en el navegador"); onClicked: root.center.openUrl(`https://github.com/${root.repo}`) }
            }
        }
        CenterTabs {
            id: bar
            objectName: "githubTabs"
            width: Math.min(560, parent.width)
            accessibleName: qsTr("Partes del repositorio")
            currentIndex: root.tabs.indexOf(root.tab)
            model: [{ label: root.facts ? qsTr("Pull requests %1").arg(root.facts.openPulls) : "Pull requests", icon: "call_merge" },
                    { label: root.facts ? qsTr("Issues %1").arg(root.facts.openIssues) : "Issues", icon: "adjust" }, { label: "Actions", icon: "play_circle" }]
            onSelected: index => {
                root.state_ = "open";
                root.go({ section: "github", view: "repo", repo: root.repo, tab: root.tabs[index] });
            }
        }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            SettingSegmented {
                accessibleName: qsTr("Estado")
                current: root.actions ? (root.state_ === "failed" ? "failed" : "all") : root.state_
                options: root.actions ? [{ value: "all", label: qsTr("Todas") }, { value: "failed", label: qsTr("Fallidas") }]
                    : [{ value: "open", label: qsTr("Abiertas") }, { value: "closed", label: qsTr("Cerradas") }, { value: "all", label: qsTr("Todas") }]
                onChosen: value => root.state_ = value
            }
            CortetsuButton { visible: !root.actions; pill: true; active: root.mine; icon: "person"; label: root.tab === "issues" ? qsTr("Asignadas a mí") : qsTr("Mías"); onClicked: root.mine = !root.mine }
            CenterFilter { id: search; visible: !root.actions; width: 280; placeholderText: qsTr("Buscar por título o texto"); onTextEdited: wait.restart(); onDown: rows.forceActiveFocus(); onCleared: { wait.stop(); root.asked = ""; } }
        }
    }
    CenterList {
        id: rows
        objectName: "githubList"
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: listing
        model: (root.actions ? listing.data?.runs : listing.data?.items) ?? []
        readonly property bool filtered: root.mine || root.asked !== "" || (root.actions ? root.state_ === "failed" : root.state_ !== "all")
        emptyIcon: root.actions ? "play_circle" : root.tab === "issues" ? "adjust" : "call_merge"
        emptyTitle: root.actions ? (filtered ? qsTr("Ninguna ejecución ha fallado") : qsTr("Este repositorio no usa Actions"))
            : root.tab === "issues" ? qsTr("Ninguna issue con estos filtros") : qsTr("Ninguna pull request con estos filtros")
        emptyAction: filtered ? qsTr("Ver todas") : qsTr("Abrir en GitHub")
        emptyActionIcon: filtered ? "filter_alt_off" : "open_in_new"
        onEmptyActivated: {
            if (!filtered) return root.center.openUrl(`https://github.com/${root.repo}`);
            root.mine = false;
            search.clear();
            root.asked = "";
            root.state_ = "all";
        }
        onOpened: item => root.go(root.actions ? { section: "github", view: "run", repo: root.repo, run: item.id }
            : { section: "github", view: "item", repo: root.repo, number: item.number, kind: item.kind })
        delegate: CenterRow {
            required property var modelData
            readonly property var said: root.actions ? Words.outcome(modelData) : Words.item(modelData)
            icon: said.icon
            iconColor: CenterTone.of(said.tone)
            title: modelData.title
            detail: root.actions ? `${modelData.workflow} #${modelData.number} · ${modelData.branch} · ${modelData.event}`
                : [`#${modelData.number}`, modelData.author, ...(modelData.labels ?? []).map(label => label.name)].join(" · ")
            badge: said.text
            badgeColor: CenterTone.of(said.tone)
            meta: Words.ago(modelData.updatedAt)
            onClicked: rows.opened(modelData)
        }
    }
}
