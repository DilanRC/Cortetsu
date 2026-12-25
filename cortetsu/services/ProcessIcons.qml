pragma Singleton

import QtQuick
import Quickshell
import "../theme"
import "ProcessIcon.js" as ProcessIcon

// The picture of a process or a unit: `source` is the application's icon, or
// "" when it belongs to none and `glyph` stands for it. Entries are indexed
// once per finished scan and answers are kept, because the table asks again
// for every row on each reading.
Singleton {
    id: root

    // Replaced whole, so a binding that asked is told to ask again.
    property var known: ({ icons: {}, sources: {} })

    // The bare mark: the application tile is a smudge at row size.
    readonly property string cortetsuIcon: "file://" + Quickshell.shellPath(
        `assets/branding/cortetsu-mark-${CortetsuDesign.lightGround ? "dark" : "light"}.svg`)

    function settle(): void {
        root.known = { icons: ProcessIcon.index(DesktopEntries.applications.values), sources: {} };
    }

    function resolve(names: var): string {
        const icon = ProcessIcon.find(root.known.icons, names);
        if (!icon)
            return "";
        const sources = root.known.sources;
        if (!(icon in sources))
            sources[icon] = icon.startsWith("/") ? `file://${icon}` : Quickshell.iconPath(icon, true);
        return sources[icon];
    }

    function processSource(process: var): string {
        if (!process || ProcessIcon.isKernel(process))
            return "";
        return ProcessIcon.isCortetsu(process) ? root.cortetsuIcon : root.resolve(ProcessIcon.names(process));
    }

    function processGlyph(process: var): string {
        return ProcessIcon.processGlyph(process);
    }

    function unitSource(unit: string, command: string): string {
        return unit.startsWith("cortetsu-") || ProcessIcon.isCortetsu({ command: command })
            ? root.cortetsuIcon : root.resolve(ProcessIcon.unitNames(unit, command));
    }

    function unitGlyph(unit: string, command: string): string {
        return ProcessIcon.unitGlyph(unit, command);
    }

    Component.onCompleted: settle()

    Connections {
        target: DesktopEntries

        function onApplicationsChanged(): void {
            root.settle();
        }
    }
}
