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

    // Where the list is or, with no rows to be at yet (a session that ended),
    // where it will be when they come.
    function where(): var {
        const at = root.view.currentIndex;
        return root.view.wanted ?? { index: at, y: root.view.contentY, name: root.name(root.view.model?.[at]) };
    }
    // That row, wherever it is now; if it is gone, the one in its place.
    function indexOf(state: var): int {
        const now = state.name ? Array.from(root.view.model).findIndex(item => root.name(item) === state.name) : -1;
        return now >= 0 ? now : Math.max(0, Math.min(state.index ?? 0, root.view.count - 1));
    }

    property Connections reading: Connections {
        target: root.client
        function onReplacing(): void {
            const at = root.view.currentIndex;
            root.kept = at > 0 || root.view.contentY > 0 ? root.where() : null;
        }
        function onReplaced(): void {
            if (!root.kept) return;
            root.view.wanted = root.kept;
            root.kept = null;
            root.view.settle();
        }
    }
}
