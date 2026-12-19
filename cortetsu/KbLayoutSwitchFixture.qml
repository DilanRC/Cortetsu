//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-kblayout-fixture
import QtQuick
import Quickshell
import "modules/bar/popouts/kblayout"
import "services"

// 4.0 F3 I-3: switchTo confirms the index read back from `hyprctl devices`
// and says so when Hyprland did not apply it. The runner puts a stand-in
// hyprctl on PATH whose Nth switchxkblayout behaves as case N. It logs each
// requested index, so the runner also proves the probe clicks (index 9) never
// reached hyprctl, and classify() is checked as a pure function.
ShellRoot {
    id: root
    property var results: []
    property int run: 0

    KbLayoutModel {
        id: model
        onSwitchFinished: result => {
            root.results = root.results.concat([result]);
            // A click landing while the read-back is still open must be dropped.
            model.switchTo(9);
            next.restart();
        }
    }

    Timer {
        id: next
        interval: 20
        onTriggered: {
            if (root.results.length < 4) {
                model.switchTo(root.results.length + 1);
                return;
            }
            const table = [[1, 1, true, "applied"], [1, 0, true, "rejected"], [1, -1, true, "unconfirmed"], [1, 1, false, "unconfirmed"]];
            for (const [pending, index, readable, want] of table) {
                if (model.classify(pending, index, readable) !== want) {
                    console.error(`KBLAYOUT_FAIL classify ${pending} ${index} ${readable}`);
                    Qt.quit();
                    return;
                }
            }
            const expected = ["applied", "rejected", "rejected", "unconfirmed"];
            if (JSON.stringify(root.results) !== JSON.stringify(expected)) {
                console.error(`KBLAYOUT_FAIL results=${JSON.stringify(root.results)}`);
            } else if (CortetsuToaster.toasts.length !== 3) {
                console.error(`KBLAYOUT_FAIL toasts=${JSON.stringify(CortetsuToaster.toasts)}`);
            } else if (model.pendingIndex !== -1) {
                console.error("KBLAYOUT_FAIL a switch is still pending");
            } else {
                console.log("KBLAYOUT_PASS");
            }
            Qt.quit();
        }
    }

    Component.onCompleted: next.restart()
}
