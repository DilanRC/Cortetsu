pragma Singleton

import QtQml
import Quickshell

// What Cortetsu decided by itself or was asked to, and how it ended. It lives
// in memory: logging out forgets it, and nothing waits for it. Only codes and
// identifiers of Cortetsu's own get in: no paths, titles, application or
// network names, copied text or accounts.
Singleton {
    id: root

    readonly property int most: 200
    property var entries: []
    property bool paused: false
    // The coordinator keeps its own list: what was in it when this one was
    // erased is not shown again (CortetsuPolicyModel.fresh).
    property var coordinatorCleared: []

    // source: "context" | "rule" | "scene"; ref: the id of it; key: the
    // setting; outcome: "applied" | "asked" | "skipped" | "failed" | "restored".
    // wanted: what was asked for, a word or a switch of Cortetsu's own.
    function add(source: string, ref: string, key: string, outcome: string, reason: string, wanted = ""): void {
        if (paused)
            return;
        const code = value => /^[A-Za-z0-9._-]{0,48}$/.test(value) ? value : "";
        entries = entries.concat([{ at: Date.now(), source: code(source), ref: code(ref), key: code(key), outcome: code(outcome), reason: code(reason), wanted: code(String(wanted)) }]).slice(-most);
    }
    // The last thing said about a setting, or null.
    function last(key: string): var {
        for (let i = entries.length - 1; i >= 0; i--)
            if (entries[i].key === key)
                return entries[i];
        return null;
    }
    function clear(coordinator: var): void {
        entries = [];
        coordinatorCleared = coordinator;
    }
    function exportText(): string {
        return JSON.stringify({ kind: "cortetsu-decisions", version: 1, entries: entries.map(entry => Object.assign({}, entry, { at: new Date(entry.at).toISOString() })) }, null, 2) + "\n";
    }
}
