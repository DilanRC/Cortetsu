pragma Singleton

import QtQuick

// Compatibility values without a CortetsuDesign token of their own.
QtObject {
    readonly property QtObject padding: QtObject {
        readonly property int large: 16
        readonly property int extraLargeIncreased: 28
    }

    readonly property QtObject font: QtObject {
        readonly property QtObject mono: QtObject {
            readonly property font medium: Qt.font({ family: "monospace" })
        }
    }
}
