import QtQuick
import QtTest
import "../../../services/ProcessIcon.js" as ProcessIcon

// A process gets the icon of its own application or a glyph for what it does,
// never the icon of another program that only looks alike.
TestCase {
    name: "ProcessIcon"

    readonly property var icons: ProcessIcon.index([
        { id: "Core Keeper", icon: "steam_icon_1621690", command: ["steam", "steam://rungameid/1621690"] },
        { id: "steam", icon: "steam", command: ["prime-run", "/usr/bin/steam"] },
        { id: "brave-app-Default", icon: "brave-app", command: ["/opt/brave-origin-bin/brave-origin", "--app-id=x"] },
        { id: "brave-origin", icon: "/usr/share/icons/brave.png", command: ["brave-origin"] },
        { id: "com.anthropic.Claude", icon: "claude-desktop", command: ["claude-desktop"] },
        { id: "legcord", icon: "legcord", command: ["legcord"] },
        { id: "editor", icon: "text-editor", command: ["env", "GDK_BACKEND=x11", "/usr/bin/my-editor"] },
        { id: "script", icon: "script", command: ["bash", "/home/ana/run.sh"] },
        { id: "bare", icon: "", command: ["bare"] },
        { id: "kitty", icon: "kitty", command: ["kitty"] }
    ])

    function icon(command: string, name: string): string {
        return ProcessIcon.find(icons, ProcessIcon.names({ command: command, name: name ?? "" }));
    }

    function test_an_application_shows_its_icon_data() {
        return [
            { tag: "by command", command: "kitty --single-instance", icon: "kitty" },
            { tag: "a folder names it", command: "/opt/brave-origin-bin/brave --type=gpu", icon: "/usr/share/icons/brave.png" },
            { tag: "last part of the id", command: "/home/ana/.config/Claude/2.1/claude", icon: "claude-desktop" },
            { tag: "helper with another name", command: "./steamwebhelper -lang=es", icon: "steam" },
            { tag: "a game does not take over Steam", command: "/home/ana/.local/share/Steam/ubuntu12_32/steam", icon: "steam" },
            { tag: "game launcher", command: "reaper SteamLaunch AppId=1621690 -- x", icon: "steam_icon_1621690" },
            { tag: "script behind a shell", command: "/bin/sh /usr/bin/kitty.sh", icon: "kitty" },
            { tag: "electron application", command: "/usr/lib/electron43/electron --no-sandbox /usr/lib/legcord/app.asar", icon: "legcord" },
            { tag: "entry behind env", command: "/usr/bin/my-editor", icon: "text-editor" }
        ];
    }
    function test_an_application_shows_its_icon(data) {
        compare(icon(data.command), data.icon);
    }

    function test_nobody_borrows_an_icon_data() {
        return [
            { tag: "a shell is not the entry that uses it", command: "bash" },
            { tag: "a line given to a shell is not a script", command: "sh -lc kitty" },
            { tag: "nor with the plain flag", command: ["sh", "-c", "kitty"].join(" ") },
            { tag: "the user's folder", command: "/home/kitty/bin/tool" },
            { tag: "similar name", command: "/usr/bin/kitty-helper" },
            { tag: "an entry without an icon", command: "bare" },
            { tag: "a name every object has", command: "constructor" },
            { tag: "a game under Steam's folder", command: "/home/ana/.local/share/Steam/steamapps/common/Hades/Hades" },
            { tag: "nothing", command: "" }
        ];
    }
    function test_nobody_borrows_an_icon(data) {
        compare(icon(data.command), "");
    }

    function test_a_launcher_hides_no_other_program_data() {
        return [
            { tag: "one prefix", command: ["env", "X=1", "/opt/app/app"], name: "app" },
            { tag: "stacked prefixes", command: ["gamemoderun", "mangohud", "--dlsym", "app"], name: "app" },
            { tag: "an interpreter behind env", command: ["env", "X=1", "python3", "/opt/app/x.py"], name: "" },
            { tag: "flatpak behind env", command: ["env", "flatpak", "run", "org.x.App"], name: "" },
            { tag: "a prefix alone", command: ["env"], name: "" },
            { tag: "no command", command: undefined, name: "" }
        ];
    }
    function test_a_launcher_hides_no_other_program(data) {
        compare(ProcessIcon.launched(data.command), data.name);
    }

    function test_a_tie_does_not_depend_on_the_scan_order() {
        const office = [
            { id: "libreoffice-calc", icon: "calc", command: ["libreoffice", "--calc"] },
            { id: "libreoffice-writer", icon: "writer", command: ["libreoffice", "--writer"] }
        ];
        compare(ProcessIcon.index(office).libreoffice, "calc");
        compare(ProcessIcon.index(office.slice().reverse()).libreoffice, "calc");
    }

    function test_the_glyph_says_what_it_does_data() {
        return [
            { tag: "kernel thread", process: { pid: 90, ppid: 2, name: "irq/9-bluetooth", command: "irq/9-bluetooth" }, glyph: "developer_board" },
            { tag: "audio", process: { name: "pipewire-pulse", command: "/usr/bin/pipewire-pulse" }, glyph: "volume_up" },
            { tag: "network", process: { name: "NetworkManager", command: "/usr/bin/NetworkManager --no-daemon" }, glyph: "lan" },
            { tag: "name cut by the kernel", process: { name: "power-profiles-", command: "/usr/lib/power-profiles-daemon" }, glyph: "battery_charging_full" },
            { tag: "title with a colon", process: { name: "avahi-daemon", command: "avahi-daemon: running [x.local]" }, glyph: "dns" },
            { tag: "interpreter", process: { name: "python3", command: "/usr/bin/python3.14 -m http" }, glyph: "code" },
            { tag: "shell", process: { name: "fish", command: "/bin/fish" }, glyph: "terminal" },
            { tag: "llvm is not lvm", process: { name: "llvm-symbolizer", command: "/usr/bin/llvm-symbolizer" }, glyph: "terminal" },
            { tag: "a game known only by name", process: { name: "Hades.exe" }, glyph: "sports_esports" },
            { tag: "game", process: { name: "Hades", command: "/x/Steam/steamapps/common/Hades/Hades" }, glyph: "sports_esports" },
            { tag: "systemd itself", process: { name: "systemd", command: "/usr/lib/systemd/systemd --user" }, glyph: "settings_applications" },
            { tag: "unknown", process: { name: "zzz", command: "/usr/bin/zzz" }, glyph: "terminal" },
            { tag: "no reading yet", process: undefined, glyph: "terminal" }
        ];
    }
    function test_the_glyph_says_what_it_does(data) {
        compare(ProcessIcon.processGlyph(data.process), data.glyph);
    }

    function test_units_data() {
        return [
            { tag: "service", unit: "bluetooth.service", command: "", glyph: "bluetooth" },
            { tag: "template", unit: "getty@tty1.service", command: "", glyph: "login" },
            { tag: "by its program", unit: "my-thing.service", command: "/usr/bin/dockerd -H fd://", glyph: "deployed_code" },
            { tag: "timer without a subject", unit: "logrotate.timer", command: "", glyph: "schedule" },
            { tag: "timer with one", unit: "fstrim.timer", command: "", glyph: "hard_drive" },
            { tag: "not dconf", unit: "ldconfig.service", command: "", glyph: "settings_applications" },
            { tag: "empty", unit: "", command: "", glyph: "settings_applications" }
        ];
    }
    function test_units(data) {
        compare(ProcessIcon.unitGlyph(data.unit, data.command), data.glyph);
    }

    function test_cortetsu_knows_itself() {
        verify(ProcessIcon.isCortetsu({ name: "qs", command: "/usr/bin/qs -p /home/ana/.config/quickshell/cortetsu/current -n" }));
        verify(ProcessIcon.isCortetsu({ name: "cortetsu-coordi", command: "/home/ana/.local/bin/cortetsu-coordinator" }));
        verify(!ProcessIcon.isCortetsu({ name: "qs", command: "/usr/bin/qs -p /home/ana/other" }));
        verify(!ProcessIcon.isCortetsu({ name: "vim", command: "vim /home/ana/cortetsu/x" }));
    }
}
