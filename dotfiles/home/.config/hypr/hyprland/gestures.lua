local vars = require("variables")
local fn   = require("utils.functions")

hl.config({
    gestures = {
        workspace_swipe_distance                 = vars.workspaceSwipeDistance,
        workspace_swipe_cancel_ratio             = 0.15,
        workspace_swipe_min_speed_to_force       = 5,
        workspace_swipe_direction_lock           = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_create_new               = true,
    },
})

-- Lo que hace Hyprland por sí mismo. El resto lo decide el shell, que con la
-- sesión bloqueada no abre ni cierra nada (GestureShortcuts.qml).
local native = {
    workspace    = { action = "workspace" },
    special      = { action = "special", workspace_name = "special" },
    specialClose = { action = fn.toggle("specialws") },
    zoom         = { action = "cursor_zoom", zoom_level = 1, mode = "live" },
}

-- Las direcciones continuas van primero: Hyprland rechaza con un error las que
-- quedarían tapadas, así que esas no se registran.
local covers = { horizontal = { "left", "right" }, pinch = { "pinchin", "pinchout" } }
local directions = { "horizontal", "pinch", "left", "right", "up", "down", "pinchin", "pinchout" }

for fingers = 3, 5 do
    local covered = {}
    for _, direction in ipairs(directions) do
        local action = vars.gestures[fingers .. ":" .. direction]
        if action and action ~= "none" and not covered[direction] then
            local spec = { fingers = fingers, direction = direction }
            for key, value in pairs(native[action] or {
                action = function()
                    hl.dispatch(hl.dsp.global("cortetsu:gesture-" .. fingers .. "-" .. direction))
                end,
            }) do
                spec[key] = value
            end
            hl.gesture(spec)
            for _, narrow in ipairs(covers[direction] or {}) do
                covered[narrow] = true
            end
        end
    end
end
