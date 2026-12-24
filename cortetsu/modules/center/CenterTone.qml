pragma Singleton

import QtQuick
import "../../theme"

// The colour of a tone of CenterText.js. Always beside its word and its icon.
QtObject {
    function of(tone: string): color {
        return tone === "ok" ? CortetsuDesign.colorSuccess : tone === "bad" ? CortetsuDesign.colorVermillion
            : tone === "busy" ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurfaceVariant;
    }
}
