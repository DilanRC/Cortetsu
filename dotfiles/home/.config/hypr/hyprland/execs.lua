local vars = require("variables")
local fn   = require("utils.functions")

local nvibrant_apply = os.getenv("HOME") .. "/.local/bin/cortetsu-nvibrant apply --default 128"
-- Los ids de monitor que lee el shader cambian al conectar una pantalla.
local vibrance_apply = os.getenv("HOME") .. "/.local/bin/cortetsu-display-vibrance apply"

hl.on("hyprland.start", function()
    -- Keyring. The shell is the polkit agent (PolkitHost.qml) and falls back
    -- to polkit-gnome itself if it cannot register.
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")

    -- Clipboard history. cortetsu-privacy passes each copy on to clipse and can
    -- pause; without it (an older generation), clipse listens by itself.
    hl.exec_cmd([[command -v cortetsu-privacy > /dev/null && exec cortetsu-privacy watch; exec clipse -listen]])
    -- What was copied outlives the application it came from. Passwords, which
    -- carry the hint, still go with it (docs/CLIPBOARD_QML.md).
    hl.exec_cmd([[wl-clip-persist --clipboard regular --selection-size-limit 67108864 --all-mime-type-regex '(?i)^(?!x-kde-passwordManagerHint).+']])

    -- Auto delete trash 30 days old
    hl.exec_cmd("trash-empty 30")

    -- Cursors
    hl.exec_cmd("hyprctl setcursor " .. vars.cursorTheme .. " " .. vars.cursorSize)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme " .. vars.cursorTheme)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size " .. vars.cursorSize)

    -- Forward bluetooth media commands to MPRIS
    hl.exec_cmd("mpris-proxy")

    -- Start shell
    hl.exec_cmd("systemctl --user start cortetsu-shell.service")
    hl.exec_cmd("systemctl --user start cortetsu-wallpaper-color.service")

    -- Relaunch Wallpaper Engine renderer with per-monitor args and no fullscreen pause.
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/wallpaper-engine-render-daemon")

    -- nvidia-modeset tarda en aceptar ioctls tras el login; la unit
    -- nvibrant.service anterior esperaba lo mismo.
    hl.exec_cmd("sleep 5 && " .. nvibrant_apply)
    hl.exec_cmd(vibrance_apply)
end)

-- Reaplica el perfil de vibrance NVIDIA que edita Ajustes al conectar un
-- monitor (el arranque lo cubre hyprland.start). Sin salida NVIDIA conectada
-- no ejecuta nvibrant y no despierta la dGPU; 128 solo vale sin perfil guardado.
hl.on("monitor.added", function()
    hl.exec_cmd(nvibrant_apply)
    hl.exec_cmd(vibrance_apply)
end)

hl.on("monitor.removed", function()
    hl.exec_cmd(vibrance_apply)
end)

-- Resizer listeners
local function apply_resizer_rules(win)
    local float_center = {
        hl.dsp.window.float({ action = "on", window = win }),
        hl.dsp.window.center({ window = win }),
    }
    local pip_actions = fn.move_actions(win) or {}

    -- Bitwarden
    fn.resizer(win, "Bitwarden", 20, 54, float_center, true, "class")                                       -- Native app
    fn.resizer(win, "^Extension: %(Bitwarden Password Manager%) %- Bitwarden", 20, 54, float_center, false) -- Firefox
    fn.resizer(win, "nngceckbapebfimnlniiiahkandclblb", 20, 54, float_center, true, "class")                -- Chromium

    -- Picture in picture
    fn.resizer(win, "Picture[- ]in[- ][Pp]icture", 0, 0, pip_actions, false)
end

hl.on("window.title", apply_resizer_rules)
hl.on("window.open", apply_resizer_rules)
