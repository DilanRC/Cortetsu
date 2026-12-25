import QtQuick

// Reading again behind what is on screen must not move the hands: the row that
// was chosen stays chosen, wherever it is now, and the list where it was. At
// the top there is nothing to keep: what is new shows there.
QtObject {
    id: root

    // The CenterClient that reads, and a list with `wanted` and `settle()`.
    required property var client
    required property var view
    property var kept: null

    function name(item: var): string {
        const one = item?.event ?? item;
        return String(one?.id ?? one?.number ?? one?.fullName ?? one?.name ?? one?.url ?? (one?.ref ? JSON.stringify(one.ref) : one?.title) ?? "");
    }

    property Connections reading: Connections {
        target: root.client
        function onReplacing(): void {
            const at = root.view.currentIndex;
            root.kept = at > 0 || root.view.contentY > 0 ? { index: at, y: root.view.contentY, name: root.name(root.view.model[at]) } : null;
        }
        function onReplaced(): void {
            if (!root.kept) return;
            const { index, y, name } = root.kept;
            const now = name ? Array.from(root.view.model).findIndex(item => root.name(item) === name) : -1;
            root.kept = null;
            root.view.wanted = { index: now < 0 ? index : now, y };
            root.view.settle();
        }
    }
}
