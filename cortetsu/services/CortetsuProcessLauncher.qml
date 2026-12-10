pragma Singleton

import QtQml
import Quickshell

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

    // Opens a file, folder or URI with its default application, in its own
    // scope and with the system THP policy (the shell runs without THP).
    function openUri(target: string): bool {
        if (!target)
            return false;
        return launchPersistent(["xdg-open", target], "", target.startsWith("steam://") ? "steam" : "xdg-open");
    }
}
