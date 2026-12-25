import QtQuick
import "IconGlyphs.js" as Glyphs

// The font one hand draws Cortetsu's icons with. Until it is ready, or for a
// name without a drawing, `glyph()` is null and the caller stays in Material
// Symbols.
FontLoader {
    id: root

    required property string hand
    readonly property bool ready: status === FontLoader.Ready

    source: Qt.resolvedUrl(`../assets/icons/${hand}.ttf`)

    function glyph(name: string, size: int, chosen: bool): var {
        if (!ready || !Glyphs.has(name))
            return null;
        // ss01 is the solid drawing: what the FILL axis is to Material Symbols.
        return Qt.font({ family: root.name, pixelSize: size, features: { liga: 1, ss01: chosen ? 1 : 0 } });
    }
}
