pragma ComponentBehavior: Bound

import "./kblayout"
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "../../../components"
import "../.."
import "../../../services"
// Same URL as BottomHubTray.js: one URL is one library, so the Hub icons and
// these menus share a single registry of tray keys.
import "../SystemTrayIdentity.js" as TrayIdentity
import "../../../modules/WindowPreview.js" as WindowPreview

// Hosts every popout of the Hub; only the one named by `popouts.currentName`
// is loaded and visible.
Item {
    id: root

    required property PopoutState popouts
    readonly property Popout currentPopout: stage.children.find(c => c.shouldBeActive) ?? null
    readonly property Item current: currentPopout?.item ?? null

    // The Wi-Fi network picked in the network popout. The popout that picked
    // it is unloaded as soon as the password popout opens, so it is kept here.
    property var passwordTarget: null

    implicitWidth: (currentPopout?.implicitWidth ?? 0) + CortetsuTokens.padding.extraLargeIncreased
    implicitHeight: (currentPopout?.implicitHeight ?? 0) + CortetsuTokens.padding.extraLargeIncreased

    Connections {
        function onPasswordNetworkChanged() {
            const picked = (networkPopout.item as CortetsuNetworkPopup)?.passwordNetwork ?? null;
            if (picked)
                root.passwordTarget = picked;
        }

        target: networkPopout.item
        ignoreUnknownSignals: true
    }

    Item {
        id: stage

        anchors.fill: parent
        anchors.margins: CortetsuTokens.padding.large

        Popout {
            name: "activewindow"
            sourceComponent: CortetsuActiveWindowPopup {
                popouts: root.popouts
            }
        }

        Popout {
            id: networkPopout

            name: "network"
            sourceComponent: CortetsuNetworkPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "wirelesspassword"
            sourceComponent: CortetsuWifiPasswordPopup {
                popouts: root.popouts
                network: root.passwordTarget
            }
        }

        Popout {
            name: "bluetooth"
            sourceComponent: CortetsuBluetoothPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "battery"
            sourceComponent: CortetsuBatteryPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "audio"
            sourceComponent: CortetsuAudioPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "media"
            sourceComponent: CortetsuMediaPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "kblayout"
            sourceComponent: CortetsuKeyboardPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "lockstatus"
            sourceComponent: CortetsuLockStatusPopup {
                popouts: root.popouts
            }
        }

        Popout {
            name: "hubmore"
            sourceComponent: CortetsuHubMorePopup {
                popouts: root.popouts
            }
        }

        // Every app of the rail shares this one popout: moving between icons
        // changes what it shows instead of reloading it.
        Popout {
            name: "apppreview"
            prefix: WindowPreview.prefix
            sourceComponent: CortetsuWindowPreview {
                popouts: root.popouts
            }
        }

        Repeater {
            model: ScriptModel {
                // Keys are computed over all items, then filtered: filtering
                // first would renumber the keys other trays still rely on.
                values: TrayIdentity.entries(SystemTray.items.values).filter(e => e.item.status !== Status.Passive && !CortetsuConfig.hiddenTrayIcons.includes(e.item.id))
                objectProp: "key"
            }

            Popout {
                id: trayMenu

                required property var modelData
                readonly property var menuHandle: modelData?.item?.menu ?? null

                name: TrayIdentity.popupName(modelData.key)
                sourceComponent: menuHandle ? trayMenuComp : null

                Component.onDestruction: {
                    if (shouldBeActive)
                        root.popouts.close();
                }

                onMenuHandleChanged: {
                    if (!menuHandle && shouldBeActive)
                        root.popouts.close();
                }

                // A menu reopened while it is still fading out starts over in
                // place; it is never rebuilt on screen (destroying a live
                // panel crashed the software renderer).
                onShouldBeActiveChanged: if (shouldBeActive)
                    (item as CortetsuTrayMenu)?.reset()

                Component {
                    id: trayMenuComp

                    CortetsuTrayMenu {
                        popouts: root.popouts
                        trayItem: trayMenu.menuHandle // qmllint disable unresolved-type
                    }
                }
            }
        }
    }

    // One popout: loaded while it is current or still fading out.
    component Popout: Loader {
        id: popout

        required property string name
        // When set, any popout name starting with it selects this popout.
        property string prefix: ""
        readonly property bool shouldBeActive: prefix.length > 0
            ? root.popouts.currentName.startsWith(prefix)
            : root.popouts.currentName === name

        // Flips after construction so a popout created already current still
        // fades in instead of appearing at full opacity.
        property bool settled: false

        anchors.centerIn: parent
        active: shouldBeActive || opacity > 0
        opacity: settled && shouldBeActive ? 1 : 0

        Component.onCompleted: settled = true

        Behavior on opacity {
            Anim {
                type: popout.shouldBeActive ? Anim.SlowEffects : Anim.DefaultEffects
            }
        }
    }
}
