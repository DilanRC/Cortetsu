import QtQuick

// Conversation with Claude: global shortcut "claude" (SUPER+Y in
// config/hypr-user.lua), IPC target "claude".
RetainedSurfaceController {
    surfaceKey: "claude"
    ipcTarget: "claude"
    shortcutName: "claude"
    shortcutDescription: "Toggle the conversation with Claude"
}
