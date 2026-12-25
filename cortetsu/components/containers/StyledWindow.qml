import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    required property string name
    WlrLayershell.namespace: `cortetsu-${name}`
    color: "transparent"
    BackgroundEffect.blurRegion: GlassRegion { content: root.contentItem }
}
