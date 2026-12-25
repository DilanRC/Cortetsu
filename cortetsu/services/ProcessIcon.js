.pragma library

// Which icon stands for a process or a systemd unit. An installed application
// is matched by exact name against its desktop entries; anything else gets a
// Material glyph for what it does. Nothing here is a guess by resemblance: a
// name that matches no entry says its kind, never another program's icon.

const SHELLS = ["sh", "bash", "dash", "zsh", "fish"];
const INTERPRETERS = SHELLS.concat(["python", "node", "perl", "ruby", "java", "electron"]);
// What launches something else: the program is the argument that follows.
const WRAPPERS = SHELLS.concat(["env", "prime-run", "gamemoderun", "mangohud", "xdg-open", "kcmshell6",
    "systemsettings", "kde-geo-uri-handler", "wine", "java", "python", "node", "electron", "flatpak"]);
// Those that run it unchanged, and may be stacked.
const PREFIXES = ["env", "prime-run", "gamemoderun", "mangohud"];
// Helpers whose name does not contain the name of their application.
const ALIASES = { "steamwebhelper": "steam", "kitten": "kitty", "gsr-ui": "gpu-screen-recorder" };
// Folders that hold many programs, so they name none.
const SHARED_FOLDERS = ["bin", "sbin", "lib", "lib64", "libexec", "usr", "opt", "local", "share", "app", "resources", "tmp", "proc", "home"];

// First match wins, so the specific subjects come before the broad ones.
const KINDS = [
    { icon: "bug_report", match: /crash|coredump/ },
    { icon: "bluetooth", match: /blue(tooth|z)|obex|mpris-proxy/ },
    { icon: "volume_up", match: /pipewire|wireplumber|pulse|^jack|^alsa|fluidsynth|canberra|filter-chain/ },
    { icon: "graphic_eq", match: /^cava$/ },
    { icon: "vpn_key", match: /warp-|tailscale|wireguard|^wg-|openvpn|strongswan/ },
    { icon: "wifi", match: /wpa_supplicant|^iwd|regdomain|hostapd/ },
    { icon: "dns", match: /resolve|avahi|dnsmasq|nscd|^named/ },
    { icon: "lan", match: /network|^nm-|nmcli|modemmanager|dhcp|sshd|nfs|rpc|tables|firewall|pacrunner/ },
    { icon: "accessibility_new", match: /^at-spi|a11y|orca/ },
    { icon: "key", match: /keyring|gpg|keyboxd|scdaemon|dirmngr|p11-kit|^gcr|ssh-agent|kwallet|ksecret|secrets|pinentry|gssproxy|gssuser|ask-password/ },
    { icon: "shield", match: /polkit|audit|apparmor|clamav|fail2ban|usbguard/ },
    { icon: "login", match: /sddm|logind|accounts|userdb|userwork|getty|^autovt|homed/ },
    { icon: "battery_charging_full", match: /upower|power-|powerd|thermald|^tlp|tuned/ },
    { icon: "mode_fan", match: /coolercontrol|nbfc|fancontrol|^lactd?$/ },
    { icon: "speed", match: /ananicy|^scx|irqbalance|oomd|gamemode/ },
    { icon: "print", match: /cups|ipp-usb/ },
    { icon: "keyboard", match: /ydotool|fcitx|ibus|keyboard|keyd/ },
    { icon: "content_paste", match: /wl-(paste|copy)|cliphist|clipman/ },
    { icon: "palette", match: /colord|hyprsunset|vibrant|wallpaper/ },
    { icon: "notifications", match: /^mako|dunst|swaync/ },
    { icon: "deployed_code", match: /docker|container|podman|runc|buildkit|bwrap|flatpak|pressure-vessel|^srt-|^pv-|machined|nspawn|vmspawn|portable|libvirt|qemu/ },
    { icon: "article", match: /journal|rsyslog|srt-logger/ },
    { icon: "manage_search", match: /baloo|tinysparql|localsearch|locate/ },
    { icon: "database", match: /^dconf|postgres|mysql|mariadb|redis|sqlite|mongo/ },
    { icon: "hard_drive", match: /udisks|gvfs|fuse|btrfs|fstrim|smartd|^lvm|mdadm|mdmonitor|zram|swap|blk-|storage|tmpfiles|snapper/ },
    { icon: "usb", match: /udev|adb$|usbmux|switcheroo/ },
    { icon: "schedule", match: /timesync|chrony|^ntp|cron|^sleep$|timeout$/ },
    { icon: "update", match: /pacman|mirrors|keyring-wkd|importd|packagekit|sysupdate|^paru|^yay/ },
    { icon: "hub", match: /dbus/ },
    { icon: "desktop_windows", match: /hypr|weston|xwayland|wayland|xdg-|waybar|quickshell|^qs$|plasma|portal|kded/ },
    { icon: "code", match: /^(python[\d.]*|node(-mainthread)?|npm.*|npx|pnpm|bun|deno|uvx?|java|perl|ruby|cargo|rustc|rust-analyzer|go|gopls|gcc|cc1.*|clang.*|make|ninja|cmake|git)$/ },
    { icon: "terminal", match: /^(sh|bash|dash|zsh|fish|tmux.*|screen|agetty|sudo|su)$/ }
];

function basename(path) {
    return String(path ?? "").split("/").pop().replace(/:$/, "");
}

// The program behind an interpreter's version suffix: python3.14 is python.
function plain(name) {
    return name.replace(/^(python|electron|perl|ruby|java)[\d.]+$/, "$1");
}

// The first argument that is not an option or an environment assignment.
function argument(words) {
    return words.find(word => word && !word.startsWith("-") && !/^\w+=/.test(word)) ?? "";
}

// The program an entry runs, or "" when a shared launcher or interpreter hides it.
function launched(command) {
    let words = Array.from(command ?? []);
    while (PREFIXES.includes(basename(words[0]))) {
        const next = argument(words.slice(1));
        words = next ? words.slice(words.indexOf(next, 1)) : [];
    }
    const program = basename(words[0]);
    return WRAPPERS.includes(plain(program)) ? "" : program;
}

// Folders of a path, the nearest first, that can name an application.
function folders(path) {
    const parts = String(path ?? "").split("/").slice(1, -1);
    // The user's own folder is a person, not a program.
    if (parts[0] === "home")
        parts.splice(0, 2);
    return parts.reverse().filter(part => !SHARED_FOLDERS.includes(part.toLowerCase()));
}

// Every exact name a process may be known by, the most precise first.
// The kernel cuts `name` at 15 characters, so the command goes before it.
function names(process) {
    const words = String(process?.command ?? "").split(/\s+/).filter(word => word);
    const path = words[0] ?? "";
    const program = basename(path);
    const list = [];
    const game = String(process?.command ?? "").match(/\bAppId=(\d+)/);
    if (game)
        list.push(`steam_icon_${game[1]}`);
    if (INTERPRETERS.includes(plain(program))) {
        const script = argument(words.slice(1));
        // `sh -c "kitty …"` runs a line, not a script called kitty.
        if (!words.slice(1).some(word => /^-\w*c$/.test(word)))
            list.push(basename(script).replace(/\.\w+$/, ""));
        if (plain(program) === "electron")
            list.push(...folders(script));
        // The name is the interpreter's thread or the script itself.
        list.push(String(process?.name ?? ""), program);
    } else {
        list.push(program, String(process?.name ?? ""));
        if (!path.includes("/steamapps/"))
            list.push(...folders(path));
    }
    const all = [];
    for (const name of list) {
        const key = name.toLowerCase();
        for (const candidate of [key, ALIASES[key], key.replace(/-(bin|desktop|git)$/, "")])
            if (candidate && !all.includes(candidate))
                all.push(candidate);
    }
    return all;
}

// The desktop entries by every exact name they answer to. An id beats a file
// name, and both beat the command: several entries can run the same program.
function index(entries) {
    const icons = {};
    const add = (key, icon) => {
        const name = String(key ?? "").toLowerCase();
        if (name && !(name in icons))
            icons[name] = icon;
    };
    // Sorted, because the scan's order changes on every start.
    const usable = Array.from(entries ?? []).filter(entry => entry?.icon)
        .sort((a, b) => a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
    for (const entry of usable)
        add(entry.id, entry.icon);
    for (const entry of usable)
        if (/^[\w.-]+$/.test(entry.icon))
            add(entry.icon, entry.icon);
    for (const entry of usable)
        add(entry.startupClass, entry.icon);
    for (const entry of usable)
        if (/^\w+(\.[\w-]+){2,}$/.test(entry.id))
            add(entry.id.split(".").pop(), entry.icon);
    for (const entry of usable)
        add(launched(entry.command), entry.icon);
    return icons;
}

function find(icons, wanted) {
    const hit = wanted.find(name => Object.prototype.hasOwnProperty.call(icons, name));
    return hit === undefined ? "" : icons[hit];
}

function kind(wanted) {
    for (const name of wanted)
        for (const entry of KINDS)
            if (entry.match.test(name))
                return entry.icon;
    return "";
}

// Kernel threads are children of kthreadd (PID 2) and have no program.
function isKernel(process) {
    return Number(process?.pid) === 2 || Number(process?.ppid) === 2;
}

// Cortetsu's own programs, the shell included.
function isCortetsu(process) {
    const own = names(process);
    return own.some(name => name.startsWith("cortetsu-"))
        || (own.some(name => name === "qs" || name === "quickshell") && /\/cortetsu(\/|\s|$)/i.test(String(process?.command ?? "")));
}

function processGlyph(process) {
    if (isKernel(process))
        return "developer_board";
    if (/\/steamapps\/common\/|\.exe\b/i.test(String(process?.command || process?.name || "")))
        return "sports_esports";
    const own = names(process);
    return kind(own) || (own.some(name => name.startsWith("systemd")) ? "settings_applications" : "terminal");
}

// A unit answers to its own name and to the program it runs.
function unitNames(unit, command) {
    const name = String(unit ?? "").replace(/\.(service|socket|timer|path|target|mount|scope|slice)$/, "").replace(/@.*$/, "").toLowerCase();
    return [name].concat(command ? names({ command: command }) : []).filter(part => part);
}

function unitGlyph(unit, command) {
    const suffix = String(unit ?? "").split(".").pop();
    return kind(unitNames(unit, command)) || (suffix === "timer" ? "schedule" : "settings_applications");
}
