import "../../../components"
import "../../../theme"
import "../Material.js" as Material

// The surface of one setting, as a Windows 11 SettingsCard: a slight lift off
// the page and a hairline that is nearly invisible. Washi parts its sheets
// with tone, Kurogane with a firmer line.
CortetsuSurface {
    radiusValue: Material.cardRadius
    baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlass, Material.groupAlpha(CortetsuDesign.materialStyle))
    outlined: true
    outlineColor: Qt.alpha(CortetsuDesign.colorOutlineVariant,
        CortetsuDesign.materialStyle === 2 ? 0.6 : CortetsuDesign.materialStyle === 1 ? 0.3 : 0.28)
}
