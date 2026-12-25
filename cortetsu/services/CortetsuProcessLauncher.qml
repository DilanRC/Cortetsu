pragma Singleton

import QtQml
import Quickshell
import "../modules"

QtObject {
    function launchPersistent(command: var, workingDirectory: var, label: var): bool {
        const argv = Array.from(command ?? []);
        if (!argv.length)
            return false;

        const launch = ["cortetsu-launch-persistent", "--label", String(label || argv[0])];
        if (workingDirectory)
            launch.push("--working-directory", String(workingDirectory));
        launch.push("--", ...argv);
        Quickshell.execDetached(launch);
        return true;
    }

    // The buttons of a `cortetsu-crash` notice. The helper is gone by then, so
    // the shell answers them; any other identifier is its sender's. Only a
    // number goes through, and the helper opens nothing but a report of ours.
    function crashReport(identifier: string): bool {
        const asked = /^cortetsu-crash:(trace|diagnose):(\d+-\d+)$/.exec(identifier);
        return !!asked && launchPersistent([...CortetsuConfig.terminalCommand, "cortetsu-crash", asked[1], asked[2]], "", qsTr("Cierre inesperado"));
    }

    // Opens a file, folder or URI with its default application, in its own
    // scope and with the system THP policy (the shell runs without THP).
    function openUri(target: string): bool {
        if (!target)
            return false;
        return launchPersistent(["xdg-open", target], "", target.startsWith("steam://") ? "steam" : "xdg-open");
    }
}
