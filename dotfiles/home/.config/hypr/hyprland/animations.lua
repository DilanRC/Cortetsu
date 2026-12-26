local vars = require("variables")

hl.config({
    animations = {
        enabled = vars.animationsEnabled,
    },
})

-- Hyprland's speed is a duration in tenths of a second, so the scale from
-- Ajustes multiplies it directly.
local animation = hl.animation
local function scaled(spec)
    spec.speed = spec.speed * vars.animationScale
    return animation(spec)
end

-- Animation curves
hl.curve("specialWorkSwitch", { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1 } } })
hl.curve("emphasizedDecel", { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1 } } })
hl.curve("standard", { type = "bezier", points = { { 0.2, 0 }, { 0, 1 } } })

-- Animation configs. Short on purpose: these run on every window, workspace and
-- panel, all day (docs/PERFORMANCE.md, «Movimiento del compositor»). What leaves
-- goes faster than what arrives, and nothing starts slowly after a key.
scaled({ leaf = "layersIn", enabled = true, speed = 3, bezier = "emphasizedDecel", style = "slide" })
scaled({ leaf = "layersOut", enabled = true, speed = 2, bezier = "standard", style = "slide" })
scaled({ leaf = "fadeLayers", enabled = true, speed = 2.5, bezier = "standard" })

scaled({ leaf = "windowsIn", enabled = true, speed = 3, bezier = "emphasizedDecel" })
scaled({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "standard" })
scaled({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "standard" })
scaled({ leaf = "workspaces", enabled = true, speed = 3, bezier = "standard" })

scaled({
    leaf    = "specialWorkspace",
    enabled = true,
    speed   = 3,
    bezier  = "specialWorkSwitch",
    style   = "slidefadevert 15%"
})
scaled({ leaf = "fade", enabled = true, speed = 3, bezier = "standard" })
scaled({ leaf = "fadeDim", enabled = true, speed = 3, bezier = "standard" })
scaled({ leaf = "border", enabled = true, speed = 3, bezier = "standard" })
