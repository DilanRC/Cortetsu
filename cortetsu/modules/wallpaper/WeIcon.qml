import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography

// The library's stars, hearts and trophies are solid unless a tile says
// otherwise.
CortetsuIcon {
    property real fillAxis: 1
    iconSize: CortetsuTypography.iconSmallPx
    fill: fillAxis
}
