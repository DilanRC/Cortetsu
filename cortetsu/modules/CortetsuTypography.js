.pragma library

// Text families are theme tokens (ui.toml [typography] ->
// CortetsuDesign.fontUi / fontInk / fontKanji). Icons are not themed.
var iconFamily = "Material Symbols Rounded"

// Settings > Accessibility > Text size, by role. A size token belongs to
// the role its range serves: labels and secondary text (12 px and less),
// body (interface) text (13-15), titles (16-22) and display figures (above 22).
var TEXT_ROLES = ["secondary", "body", "title", "display"]
var TEXT_SCALE_LIMITS = [0.85, 1.25]

function textRole(px) {
    return px <= 12 ? "secondary" : px <= 15 ? "body" : px <= 22 ? "title" : "display"
}

function cleanTextScale(value) {
    if (typeof value !== "number" || !isFinite(value))
        return 1
    var stepped = Math.round(value * 20) / 20
    return Math.max(TEXT_SCALE_LIMITS[0], Math.min(TEXT_SCALE_LIMITS[1], stepped))
}

// The pixel size a text of `px` draws at under `scales` (role -> factor).
function scaledPx(px, scales) {
    var factor = scales ? scales[textRole(px)] : 1
    return Math.round(px * (typeof factor === "number" ? factor : 1))
}

var labelSmallPx = 11
var labelMediumPx = 12
var labelLargePx = 14
var bodySmallPx = 12
var bodyPx = 13
var bodyLargePx = 14
var titleSmallPx = 16
var titleMediumPx = 18
var titleLargePx = 22

// Display roles keep large dashboard values semantic instead of scattering
// one-off pixel sizes across visible surfaces.
var displaySmallPx = 24
var displayMediumPx = 28
var displayClockPx = 30
var displayLargePx = 34
var displayHeroPx = 52

var iconSmallPx = 18
var iconMediumPx = 22
var iconLargePx = 28
var iconExtraLargePx = 34
var iconFeaturePx = 32
var iconHeroPx = 44

// Ink language sizes: the serif (CortetsuDesign.fontInk) for the big
// moments and CJK (fontKanji) for seals and margin marks.
var inkHeroPx = 148
var inkDisplayPx = 64
var inkTitlePx = 30
var inkLinePx = 22
