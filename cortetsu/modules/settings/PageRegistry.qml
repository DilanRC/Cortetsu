pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "controls"
import "pages"
import "sections"
import "bluetooth"
import "display"

// What each destination shows. A page is created only while it is open; the
// sections inside it are the same ones whatever page holds them, and each
// reads and writes its own service.
QtObject {
    id: root

    required property var context
    required property var controller

    function component(id: string): Component {
        const table = {
            home: home, about: about,
            display: display, sound: sound, power: power, shortcuts: shortcuts, touchpad: touchpad, capture: capture,
            bluetooth: bluetooth, input: input, wifi: wifi,
            screens: screens, clock: clock, icons: icons,
            themes: themes, windows: windows, background: background, bottomhub: bottomhub,
            launcher: launcher, notifications: notifications,
            automation: automation, weather: weather, motion: motion,
            sync: sync, profiles: profiles, contexts: contexts, privacy: privacy, library: library, updates: updates, diagnostics: diagnostics
        };
        return table[id] ?? null;
    }

    readonly property Component home: Component { HomePage { context: root.context; controller: root.controller } }
    readonly property Component about: Component { AboutPage { context: root.context } }

    readonly property Component display: Component {
        SettingsPage {
            pinnedInset: displayPage.pinnedInset
            DisplayPage { id: displayPage; context: root.context; Layout.fillWidth: true }
        }
    }
    readonly property Component sound: Component {
        SettingsPage {
            AudioSection { context: root.context }
        }
    }
    readonly property Component power: Component {
        SettingsPage {
            PowerSection { context: root.context }
        }
    }
    readonly property Component shortcuts: Component {
        SettingsPage {
            ShortcutsSection { objectName: "shortcutsSection"; context: root.context }
        }
    }
    readonly property Component capture: Component {
        SettingsPage {
            SettingsFlow {
                RecorderSection {}
                ScreenshotSection {}
                RecordingsSection {}
            }
        }
    }
    readonly property Component bluetooth: Component {
        SettingsPage {
            wide: true
            BluetoothPage { context: root.context; Layout.fillWidth: true }
        }
    }
    readonly property Component input: Component {
        SettingsPage {
            InputSection { context: root.context }
        }
    }
    readonly property Component touchpad: Component {
        SettingsPage {
            TouchpadSection { objectName: "touchpadSection" }
        }
    }
    readonly property Component wifi: Component {
        SettingsPage {
            wide: true
            NetworkPage { context: root.context; Layout.fillWidth: true }
        }
    }

    readonly property Component themes: Component {
        SettingsPage {
            ThemeGallery {}
            SettingsFlow {
                ThemeOptionsSection {}
                ThemeGeometrySection { collapsible: true }
            }
            SchemeSection { context: root.context }
            RelatedSection {
                controller: root.controller
                pages: ["background", "sync", "profiles"]
            }
        }
    }
    readonly property Component screens: Component {
        SettingsPage {
            ScreensSection { context: root.context }
        }
    }
    readonly property Component clock: Component {
        SettingsPage {
            ClockUnitsSection {}
        }
    }
    readonly property Component icons: Component {
        SettingsPage {
            IconThemeSection {}
            IconSourcesSection {}
        }
    }
    readonly property Component windows: Component {
        SettingsPage {
            WindowsSection { context: root.context }
        }
    }
    readonly property Component background: Component {
        SettingsPage {
            WallpaperSection { context: root.context }
            VisualiserSection {}
            WidgetsSection { context: root.context }
            ScenesSection { context: root.context }
        }
    }
    readonly property Component bottomhub: Component {
        SettingsPage {
            BottomHubSection { context: root.context }
            DashboardSection { context: root.context }
        }
    }

    readonly property Component launcher: Component {
        SettingsPage {
            LauncherSection { context: root.context }
            OverviewSection { context: root.context }
        }
    }
    readonly property Component notifications: Component {
        SettingsPage {
            NotificationsSection { context: root.context }
            OsdSection {}
        }
    }

    readonly property Component automation: Component {
        SettingsPage {
            AutomationSection { context: root.context }
        }
    }
    readonly property Component weather: Component {
        SettingsPage {
            WeatherSection {}
        }
    }
    readonly property Component motion: Component {
        SettingsPage {
            AccessibilitySection { context: root.context }
        }
    }

    readonly property Component sync: Component {
        SettingsPage {
            SettingsFlow {
                IntegrationsSection {}
                IntegrationsList {}
            }
        }
    }
    readonly property Component profiles: Component {
        SettingsPage {
            SettingsFlow {
                ThemeProfileSection {}
                ThemeResetSection {}
            }
        }
    }
    readonly property Component contexts: Component {
        SettingsPage {
            ContextsSection { context: root.context }
        }
    }
    readonly property Component privacy: Component {
        SettingsPage {
            PrivacySection { context: root.context }
            RelatedSection {
                controller: root.controller
                pages: ["windows", "notifications", "capture", "automation"]
            }
        }
    }
    readonly property Component library: Component {
        SettingsPage {
            ComponentGallerySection {}
        }
    }
    readonly property Component updates: Component {
        SettingsPage {
            UpdatesSection {}
        }
    }
    readonly property Component diagnostics: Component {
        SettingsPage {
            DiagnosticsSection { context: root.context }
        }
    }
}
