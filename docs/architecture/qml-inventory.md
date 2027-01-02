# Inventario de QML de Cortetsu

Generado por `scripts/verification/qml-inventory.py`; no se edita a mano.
`usos` cuenta los QML que no son pruebas y nombran el tipo; `pruebas`, los archivos de
prueba que lo nombran. `dead` es un QML propio que nada referencia.

| Clase | Archivos |
| --- | --- |
| dead | 14 |
| generated | 1 |
| harness/test | 116 |
| owned-first-party | 639 |

| Archivo | Clase | Superficie | Líneas | Usos | Servicios | Interacción | Estados | Pruebas |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `BatteryMonitorFixture.qml` | harness/test | (raíz) | 159 | 1 | - | - | - | 2 |
| `ConnectivityWifiFixture.qml` | harness/test | (raíz) | 45 | 0 | - | - | - | 1 |
| `ExclusionsFixture.qml` | harness/test | (raíz) | 35 | 0 | - | - | - | 0 |
| `HyprEventStreamFixture.qml` | harness/test | (raíz) | 100 | 0 | - | - | - | 0 |
| `KbLayoutSwitchFixture.qml` | harness/test | (raíz) | 59 | 0 | CortetsuToaster | - | - | 1 |
| `LauncherAppsFixture.qml` | harness/test | (raíz) | 39 | 0 | Apps, CortetsuToaster | - | - | 0 |
| `LauncherFilesFixture.qml` | harness/test | (raíz) | 34 | 0 | Files | - | - | 0 |
| `LauncherProjectsFixture.qml` | harness/test | (raíz) | 58 | 0 | Projects | - | - | 1 |
| `ScreenShareFixture.qml` | harness/test | (raíz) | 140 | 0 | - | - | deshabilitado | 0 |
| `SecretPromptFixture.qml` | harness/test | (raíz) | 148 | 0 | - | - | - | 1 |
| `SessionSleepFixture.qml` | harness/test | (raíz) | 74 | 0 | CortetsuSession | - | - | 0 |
| `StartupPageFixture.qml` | harness/test | (raíz) | 54 | 0 | - | - | deshabilitado | 0 |
| `WallpaperFirstSelectFixture.qml` | harness/test | (raíz) | 104 | 0 | - | - | - | 1 |
| `components/Anim.qml` | owned-first-party | components | 14 | 1 | - | - | movimiento | 2 |
| `components/CortetsuActionRow.qml` | owned-first-party | components | 159 | 1 | - | teclado, ratón | deshabilitado, movimiento | 5 |
| `components/CortetsuActionTile.qml` | owned-first-party | components | 196 | 2 | - | teclado, ratón | deshabilitado, movimiento | 9 |
| `components/CortetsuAppIcon.qml` | owned-first-party | components | 44 | 6 | - | - | - | 0 |
| `components/CortetsuBrushStroke.qml` | owned-first-party | components | 30 | 5 | - | - | - | 0 |
| `components/CortetsuButton.qml` | owned-first-party | components | 161 | 117 | - | teclado, ratón | deshabilitado, movimiento | 21 |
| `components/CortetsuChoiceCard.qml` | owned-first-party | components | 168 | 3 | - | teclado, ratón | deshabilitado, movimiento | 5 |
| `components/CortetsuContextMenu.qml` | owned-first-party | components | 75 | 2 | - | - | movimiento | 0 |
| `components/CortetsuDivider.qml` | owned-first-party | components | 15 | 19 | - | - | - | 3 |
| `components/CortetsuEnso.qml` | owned-first-party | components | 75 | 2 | - | - | movimiento | 0 |
| `components/CortetsuEvolvingMark.qml` | owned-first-party | components | 134 | 10 | - | - | deshabilitado, movimiento | 11 |
| `components/CortetsuFact.qml` | owned-first-party | components | 62 | 9 | - | - | - | 4 |
| `components/CortetsuGrain.qml` | owned-first-party | components | 47 | 4 | - | - | deshabilitado | 3 |
| `components/CortetsuHanko.qml` | owned-first-party | components | 58 | 3 | - | - | movimiento | 1 |
| `components/CortetsuHero.qml` | owned-first-party | components | 53 | 5 | - | - | - | 2 |
| `components/CortetsuIcon.qml` | owned-first-party | components | 47 | 130 | - | - | deshabilitado, movimiento | 8 |
| `components/CortetsuIconBadge.qml` | owned-first-party | components | 26 | 5 | - | - | - | 2 |
| `components/CortetsuInkPanel.qml` | owned-first-party | components | 298 | 20 | - | - | - | 10 |
| `components/CortetsuInkWell.qml` | owned-first-party | components | 13 | 5 | - | - | - | 1 |
| `components/CortetsuListRow.qml` | owned-first-party | components | 183 | 15 | - | teclado, ratón | deshabilitado, movimiento | 11 |
| `components/CortetsuMediaCard.qml` | owned-first-party | components | 73 | 3 | - | - | - | 2 |
| `components/CortetsuMediaPlayButton.qml` | owned-first-party | components | 18 | 3 | - | ratón | deshabilitado | 1 |
| `components/CortetsuMediaTransport.qml` | owned-first-party | components | 56 | 6 | - | teclado, ratón | deshabilitado | 1 |
| `components/CortetsuMenuItem.qml` | owned-first-party | components | 52 | 2 | - | - | movimiento | 0 |
| `components/CortetsuMeter.qml` | owned-first-party | components | 80 | 3 | - | - | - | 3 |
| `components/CortetsuPopupSurface.qml` | owned-first-party | components | 31 | 21 | - | - | - | 7 |
| `components/CortetsuProgressBar.qml` | owned-first-party | components | 46 | 14 | - | - | movimiento | 5 |
| `components/CortetsuRingGauge.qml` | owned-first-party | components | 64 | 3 | - | - | - | 0 |
| `components/CortetsuRoundedImage.qml` | owned-first-party | components | 49 | 12 | - | - | deshabilitado | 1 |
| `components/CortetsuSectionHeader.qml` | owned-first-party | components | 30 | 11 | - | - | - | 1 |
| `components/CortetsuSlider.qml` | owned-first-party | components | 197 | 4 | - | teclado, ratón | deshabilitado, movimiento | 10 |
| `components/CortetsuStateLayer.qml` | owned-first-party | components | 45 | 4 | - | ratón | deshabilitado, movimiento | 4 |
| `components/CortetsuStateMessage.qml` | owned-first-party | components | 81 | 43 | - | ratón | deshabilitado, movimiento | 9 |
| `components/CortetsuSurface.qml` | owned-first-party | components | 56 | 67 | - | - | deshabilitado, movimiento | 14 |
| `components/CortetsuTab.qml` | owned-first-party | components | 136 | 5 | - | teclado, ratón | deshabilitado, movimiento | 7 |
| `components/CortetsuTabBar.qml` | owned-first-party | components | 78 | 10 | - | teclado | - | 3 |
| `components/CortetsuText.qml` | owned-first-party | components | 40 | 232 | - | - | deshabilitado, movimiento | 10 |
| `components/CortetsuToggle.qml` | owned-first-party | components | 130 | 16 | - | teclado, ratón | deshabilitado, movimiento | 7 |
| `components/CortetsuTooltip.qml` | owned-first-party | components | 156 | 14 | - | - | movimiento | 6 |
| `components/FocusKeeper.qml` | owned-first-party | components | 149 | 3 | - | teclado | deshabilitado | 1 |
| `components/ScreenState.qml` | owned-first-party | components | 55 | 7 | - | - | - | 20 |
| `components/containers/CortetsuPopupHost.qml` | owned-first-party | components | 74 | 1 | - | teclado, ratón | deshabilitado, movimiento | 2 |
| `components/containers/GlassRegion.qml` | owned-first-party | components | 42 | 6 | - | - | - | 1 |
| `components/containers/StyledWindow.qml` | owned-first-party | components | 11 | 12 | - | - | - | 10 |
| `components/controls/CustomMouseArea.qml` | owned-first-party | components | 16 | 1 | - | ratón | - | 0 |
| `components/misc/CustomShortcut.qml` | owned-first-party | components | 8 | 4 | - | - | - | 7 |
| `modules/BatteryMonitor.qml` | owned-first-party | modules | 176 | 1 | CortetsuSession | - | - | 7 |
| `modules/BottomHub.qml` | owned-first-party | modules | 1017 | 11 | Apps, Connectivity, CortetsuPower, Orbital, Players, Time | - | deshabilitado | 56 |
| `modules/CalendarController.qml` | owned-first-party | modules | 10 | 1 | - | - | - | 2 |
| `modules/CenterController.qml` | owned-first-party | modules | 26 | 1 | - | - | - | 0 |
| `modules/CheatsheetController.qml` | owned-first-party | modules | 11 | 1 | - | - | - | 1 |
| `modules/ClaudeController.qml` | owned-first-party | modules | 11 | 1 | - | - | - | 1 |
| `modules/ClipboardController.qml` | owned-first-party | modules | 10 | 1 | - | - | - | 2 |
| `modules/CortetsuAnim.qml` | owned-first-party | modules | 23 | 2 | - | - | movimiento | 1 |
| `modules/CortetsuAppRail.qml` | owned-first-party | modules | 265 | 1 | - | teclado, ratón | deshabilitado, movimiento | 12 |
| `modules/CortetsuAudio.qml` | owned-first-party | modules | 151 | 14 | CortetsuToaster | - | - | 13 |
| `modules/CortetsuBottomHubHoverTarget.qml` | owned-first-party | modules | 21 | 2 | - | ratón | deshabilitado | 1 |
| `modules/CortetsuBottomHubView.qml` | owned-first-party | modules | 600 | 3 | - | teclado, ratón | deshabilitado, movimiento | 11 |
| `modules/CortetsuBottomHubVisibility.qml` | owned-first-party | modules | 73 | 1 | - | - | - | 1 |
| `modules/CortetsuConfig.qml` | owned-first-party | modules | 1521 | 166 | CortetsuEqualizer, DesktopWidgets | - | deshabilitado | 115 |
| `modules/CortetsuHoverSurfaceController.qml` | owned-first-party | modules | 136 | 2 | - | - | - | 6 |
| `modules/CortetsuHypr.qml` | owned-first-party | modules | 557 | 56 | CortetsuToaster | - | - | 29 |
| `modules/CortetsuHyprEventStream.qml` | owned-first-party | modules | 85 | 1 | - | - | - | 2 |
| `modules/CortetsuIcon.qml` | owned-first-party | modules | 7 | 129 | - | - | - | 8 |
| `modules/CortetsuIdleInhibitor.qml` | owned-first-party | modules | 42 | 4 | - | - | deshabilitado | 10 |
| `modules/CortetsuIsland.qml` | owned-first-party | modules | 133 | 7 | - | ratón | movimiento | 9 |
| `modules/CortetsuMask.qml` | owned-first-party | modules | 8 | 3 | - | - | - | 2 |
| `modules/CortetsuMediaSegment.qml` | owned-first-party | modules | 190 | 2 | - | teclado, ratón | - | 0 |
| `modules/CortetsuModeSegment.qml` | owned-first-party | modules | 98 | 1 | - | ratón | - | 11 |
| `modules/CortetsuMoreSegment.qml` | owned-first-party | modules | 56 | 1 | - | teclado, ratón | - | 0 |
| `modules/CortetsuNetwork.qml` | owned-first-party | modules | 17 | 7 | ConnectivityWifi | - | - | 11 |
| `modules/CortetsuNotifications.qml` | owned-first-party | modules | 173 | 10 | Notifs | - | deshabilitado | 15 |
| `modules/CortetsuOverlayConfig.qml` | owned-first-party | modules | 36 | 3 | - | - | deshabilitado | 2 |
| `modules/CortetsuPinButton.qml` | owned-first-party | modules | 16 | 3 | - | - | - | 0 |
| `modules/CortetsuPlayerPicker.qml` | owned-first-party | modules | 31 | 2 | Players | ratón | - | 0 |
| `modules/CortetsuPolicyBridge.qml` | owned-first-party | modules | 345 | 1 | - | - | deshabilitado | 3 |
| `modules/CortetsuRecorder.qml` | owned-first-party | modules | 136 | 6 | - | - | - | 9 |
| `modules/CortetsuRegional.qml` | owned-first-party | modules | 76 | 36 | - | - | - | 4 |
| `modules/CortetsuRetryTimer.qml` | owned-first-party | modules | 24 | 2 | - | - | - | 3 |
| `modules/CortetsuScreenState.qml` | owned-first-party | modules | 117 | 1 | - | - | - | 10 |
| `modules/CortetsuScreens.qml` | owned-first-party | modules | 15 | 24 | - | - | - | 13 |
| `modules/CortetsuSearchBar.qml` | owned-first-party | modules | 103 | 18 | - | teclado, ratón | movimiento | 5 |
| `modules/CortetsuShellState.qml` | owned-first-party | modules | 203 | 62 | - | - | - | 50 |
| `modules/CortetsuShortcut.qml` | owned-first-party | modules | 8 | 11 | - | - | - | 11 |
| `modules/CortetsuSpectrumView.qml` | owned-first-party | modules | 111 | 5 | CortetsuSpectrum | - | - | 2 |
| `modules/CortetsuStateLayer.qml` | owned-first-party | modules | 11 | 3 | - | ratón | deshabilitado | 4 |
| `modules/CortetsuStatusSegment.qml` | owned-first-party | modules | 470 | 1 | CortetsuPower, Time | teclado, ratón | deshabilitado | 16 |
| `modules/CortetsuSurface.qml` | owned-first-party | modules | 8 | 66 | - | - | - | 14 |
| `modules/CortetsuText.qml` | owned-first-party | modules | 8 | 231 | - | - | - | 10 |
| `modules/CortetsuTraySegment.qml` | owned-first-party | modules | 194 | 1 | - | teclado, ratón | deshabilitado | 13 |
| `modules/CortetsuWallpapers.qml` | owned-first-party | modules | 528 | 19 | CortetsuColours, GameMode, Orbital | - | deshabilitado | 29 |
| `modules/CortetsuWorkspaceDots.qml` | owned-first-party | modules | 179 | 1 | - | teclado, ratón | deshabilitado, movimiento | 11 |
| `modules/CrashWatch.qml` | owned-first-party | modules | 29 | 2 | CortetsuProcessLauncher | - | - | 1 |
| `modules/CursorKeeper.qml` | owned-first-party | modules | 44 | 1 | - | - | - | 0 |
| `modules/DashboardHost.qml` | owned-first-party | modules | 65 | 5 | - | - | deshabilitado | 10 |
| `modules/DesktopWidgetsController.qml` | owned-first-party | modules | 11 | 1 | - | - | - | 1 |
| `modules/DisplayController.qml` | owned-first-party | modules | 10 | 1 | - | - | - | 8 |
| `modules/FileChooserHost.qml` | owned-first-party | modules | 175 | 1 | - | - | - | 2 |
| `modules/GameLogs.qml` | owned-first-party | modules | 66 | 3 | - | - | - | 1 |
| `modules/GameReplay.qml` | owned-first-party | modules | 69 | 2 | CortetsuToaster | - | - | 1 |
| `modules/GestureShortcuts.qml` | owned-first-party | modules | 80 | 1 | Apps, Players | - | - | 2 |
| `modules/HardwareController.qml` | owned-first-party | modules | 76 | 1 | - | - | - | 7 |
| `modules/HookEvents.qml` | owned-first-party | modules | 65 | 2 | CortetsuColours, CortetsuContexts, CortetsuProcessLauncher, SystemUpgrade | - | - | 1 |
| `modules/HubButton.qml` | owned-first-party | modules | 238 | 4 | - | teclado, ratón | deshabilitado, movimiento | 11 |
| `modules/HubEditHost.qml` | owned-first-party | modules | 48 | 2 | CortetsuToaster | - | - | 0 |
| `modules/HubEditMode.qml` | owned-first-party | modules | 272 | 2 | - | teclado, ratón | deshabilitado, movimiento | 0 |
| `modules/HubEditState.qml` | owned-first-party | modules | 65 | 4 | - | - | - | 0 |
| `modules/HubFlow.qml` | owned-first-party | modules | 27 | 7 | - | - | - | 0 |
| `modules/HubGlide.qml` | owned-first-party | modules | 11 | 1 | - | - | movimiento | 0 |
| `modules/HubIpc.qml` | owned-first-party | modules | 235 | 1 | Players | - | - | 7 |
| `modules/HubLean.qml` | owned-first-party | modules | 17 | 2 | - | - | movimiento | 0 |
| `modules/HubRevealEdges.qml` | owned-first-party | modules | 70 | 1 | - | - | deshabilitado | 0 |
| `modules/HubToasts.qml` | owned-first-party | modules | 45 | 1 | - | - | - | 3 |
| `modules/IdleMonitors.qml` | owned-first-party | modules | 159 | 2 | CortetsuPower, CortetsuSession, Players | - | deshabilitado | 5 |
| `modules/KeptCopy.qml` | owned-first-party | modules | 189 | 2 | - | - | - | 4 |
| `modules/KeyboardsController.qml` | owned-first-party | modules | 10 | 1 | - | - | - | 0 |
| `modules/LauncherHost.qml` | owned-first-party | modules | 158 | 4 | - | ratón | deshabilitado, movimiento | 13 |
| `modules/LidMonitor.qml` | owned-first-party | modules | 86 | 1 | - | - | - | 1 |
| `modules/LongJobs.qml` | owned-first-party | modules | 35 | 2 | - | - | - | 1 |
| `modules/MiniOsdController.qml` | owned-first-party | modules | 46 | 1 | - | - | - | 1 |
| `modules/OverviewController.qml` | owned-first-party | modules | 78 | 2 | - | - | - | 13 |
| `modules/PolkitHost.qml` | owned-first-party | modules | 83 | 1 | - | - | - | 1 |
| `modules/RetainedSurfaceController.qml` | owned-first-party | modules | 63 | 10 | - | - | - | 11 |
| `modules/RetainedSurfacesHost.qml` | owned-first-party | modules | 139 | 2 | - | ratón | deshabilitado | 13 |
| `modules/SecretPromptHost.qml` | owned-first-party | modules | 194 | 1 | - | - | - | 1 |
| `modules/ServiceLoader.qml` | owned-first-party | modules | 30 | 1 | - | - | - | 4 |
| `modules/SessionHost.qml` | owned-first-party | modules | 140 | 1 | - | ratón | deshabilitado | 11 |
| `modules/SettingsHost.qml` | owned-first-party | modules | 114 | 2 | - | - | - | 6 |
| `modules/ShellLifecycle.qml` | owned-first-party | modules | 190 | 1 | CortetsuRules | - | - | 15 |
| `modules/Shortcuts.qml` | owned-first-party | modules | 134 | 2 | CortetsuToaster | - | - | 20 |
| `modules/StatusPill.qml` | owned-first-party | modules | 270 | 1 | - | teclado, ratón | movimiento | 9 |
| `modules/SurfaceWindowsHost.qml` | owned-first-party | modules | 155 | 3 | - | - | deshabilitado | 3 |
| `modules/SwitcherController.qml` | owned-first-party | modules | 429 | 3 | - | - | deshabilitado | 3 |
| `modules/VariantsController.qml` | owned-first-party | modules | 36 | 2 | - | - | - | 1 |
| `modules/WaitingAgents.qml` | owned-first-party | modules | 113 | 2 | - | - | deshabilitado | 1 |
| `modules/WallpaperController.qml` | owned-first-party | modules | 14 | 4 | - | - | - | 10 |
| `modules/WarmUp.qml` | owned-first-party | modules | 50 | 12 | - | - | - | 6 |
| `modules/alarm/Alarm.qml` | owned-first-party | modules/alarm | 121 | 3 | - | - | - | 3 |
| `modules/alarm/AlarmCard.qml` | owned-first-party | modules/alarm | 263 | 1 | - | ratón | deshabilitado | 2 |
| `modules/alarm/AlarmField.qml` | owned-first-party | modules/alarm | 44 | 2 | - | teclado | - | 0 |
| `modules/areapicker/AnnotationEditor.qml` | owned-first-party | modules/areapicker | 512 | 1 | - | teclado, ratón | deshabilitado | 3 |
| `modules/areapicker/AreaPicker.qml` | owned-first-party | modules/areapicker | 439 | 3 | CortetsuProcessLauncher, CortetsuToaster | - | - | 4 |
| `modules/areapicker/Picker.qml` | owned-first-party | modules/areapicker | 278 | 1 | - | teclado, ratón | deshabilitado, movimiento | 2 |
| `modules/areapicker/ScreenshotPreview.qml` | owned-first-party | modules/areapicker | 231 | 1 | - | ratón | deshabilitado | 4 |
| `modules/background/Background.qml` | owned-first-party | modules/background | 105 | 3 | Orbital, ShellState | - | - | 8 |
| `modules/background/Visualiser.qml` | owned-first-party | modules/background | 49 | 1 | CortetsuSpectrum | - | movimiento | 2 |
| `modules/background/Wallpaper.qml` | owned-first-party | modules/background | 38 | 27 | - | - | - | 27 |
| `modules/background/WallpaperDim.qml` | owned-first-party | modules/background | 35 | 1 | - | - | deshabilitado, movimiento | 2 |
| `modules/background/WallpaperDimLayer.qml` | owned-first-party | modules/background | 48 | 1 | - | - | - | 2 |
| `modules/bar/BarWrapper.qml` | owned-first-party | modules/bar | 23 | 4 | - | - | deshabilitado | 7 |
| `modules/bar/popouts/ClipWrapper.qml` | owned-first-party | modules/bar/popouts | 89 | 2 | - | ratón | movimiento | 9 |
| `modules/bar/popouts/Content.qml` | owned-first-party | modules/bar/popouts | 204 | 30 | CortetsuTokens | - | movimiento | 85 |
| `modules/bar/popouts/CortetsuActiveWindowPopup.qml` | owned-first-party | modules/bar/popouts | 54 | 1 | - | ratón | - | 1 |
| `modules/bar/popouts/CortetsuAudioPopup.qml` | owned-first-party | modules/bar/popouts | 186 | 2 | - | ratón | vacío/error, deshabilitado | 6 |
| `modules/bar/popouts/CortetsuBatteryPopup.qml` | owned-first-party | modules/bar/popouts | 175 | 2 | CortetsuPower | - | - | 6 |
| `modules/bar/popouts/CortetsuBluetoothPopup.qml` | owned-first-party | modules/bar/popouts | 125 | 2 | ConnectivityBluetooth | ratón | vacío/error, deshabilitado | 5 |
| `modules/bar/popouts/CortetsuDetachedPopup.qml` | owned-first-party | modules/bar/popouts | 49 | 2 | - | ratón | - | 1 |
| `modules/bar/popouts/CortetsuHubMorePopup.qml` | owned-first-party | modules/bar/popouts | 101 | 1 | - | ratón | - | 0 |
| `modules/bar/popouts/CortetsuKeyboardPopup.qml` | owned-first-party | modules/bar/popouts | 55 | 3 | - | ratón | vacío/error, deshabilitado | 2 |
| `modules/bar/popouts/CortetsuLockStatusPopup.qml` | owned-first-party | modules/bar/popouts | 49 | 2 | Hypr | - | - | 2 |
| `modules/bar/popouts/CortetsuMediaPopup.qml` | owned-first-party | modules/bar/popouts | 172 | 1 | Lyrics, Players | ratón | deshabilitado | 1 |
| `modules/bar/popouts/CortetsuNetworkPopup.qml` | owned-first-party | modules/bar/popouts | 208 | 2 | Connectivity | ratón | vacío/error, deshabilitado | 5 |
| `modules/bar/popouts/CortetsuPopoutHeader.qml` | owned-first-party | modules/bar/popouts | 86 | 8 | - | ratón | - | 2 |
| `modules/bar/popouts/CortetsuTrayMenu.qml` | owned-first-party | modules/bar/popouts | 429 | 1 | - | teclado, ratón | deshabilitado, movimiento | 7 |
| `modules/bar/popouts/CortetsuWifiPasswordPopup.qml` | owned-first-party | modules/bar/popouts | 141 | 1 | Connectivity | teclado, ratón | deshabilitado | 2 |
| `modules/bar/popouts/CortetsuWindowInfoPopup.qml` | owned-first-party | modules/bar/popouts | 195 | 1 | - | teclado, ratón | deshabilitado | 1 |
| `modules/bar/popouts/CortetsuWindowPreview.qml` | owned-first-party | modules/bar/popouts | 293 | 1 | - | ratón | - | 2 |
| `modules/bar/popouts/PopoutState.qml` | owned-first-party | modules/bar/popouts | 26 | 5 | - | - | - | 4 |
| `modules/bar/popouts/Wrapper.qml` | owned-first-party | modules/bar/popouts | 267 | 7 | - | teclado, ratón | deshabilitado, movimiento | 54 |
| `modules/bar/popouts/kblayout/KbLayoutModel.qml` | owned-first-party | modules/bar/popouts | 197 | 1 | CortetsuToaster | - | - | 1 |
| `modules/calendar/CalendarService.qml` | owned-first-party | modules/calendar | 157 | 7 | - | - | deshabilitado | 9 |
| `modules/calendar/Content.qml` | owned-first-party | modules/calendar | 265 | 30 | - | teclado, ratón | deshabilitado | 85 |
| `modules/calendar/PomodoroCard.qml` | owned-first-party | modules/calendar | 110 | 1 | - | ratón | deshabilitado | 5 |
| `modules/calendar/TasksChip.qml` | owned-first-party | modules/calendar | 17 | 1 | - | ratón | - | 1 |
| `modules/calendar/Wrapper.qml` | owned-first-party | modules/calendar | 40 | 7 | - | teclado | movimiento | 54 |
| `modules/center/CenterAwaits.qml` | owned-first-party | modules/center | 67 | 2 | - | ratón | - | 0 |
| `modules/center/CenterBadge.qml` | owned-first-party | modules/center | 27 | 7 | - | - | - | 0 |
| `modules/center/CenterClient.qml` | owned-first-party | modules/center | 138 | 26 | - | - | vacío/error | 0 |
| `modules/center/CenterEntry.qml` | owned-first-party | modules/center | 21 | 3 | - | - | - | 0 |
| `modules/center/CenterFilter.qml` | owned-first-party | modules/center | 18 | 8 | - | teclado | - | 0 |
| `modules/center/CenterHeader.qml` | owned-first-party | modules/center | 104 | 1 | - | teclado, ratón | deshabilitado | 2 |
| `modules/center/CenterHeading.qml` | owned-first-party | modules/center | 17 | 12 | - | - | - | 0 |
| `modules/center/CenterKeep.qml` | owned-first-party | modules/center | 45 | 3 | - | - | - | 0 |
| `modules/center/CenterList.qml` | owned-first-party | modules/center | 83 | 14 | - | teclado | vacío/error | 0 |
| `modules/center/CenterLog.qml` | owned-first-party | modules/center | 89 | 2 | CortetsuTokens | ratón | - | 0 |
| `modules/center/CenterNotice.qml` | owned-first-party | modules/center | 97 | 1 | - | ratón | movimiento | 0 |
| `modules/center/CenterOff.qml` | owned-first-party | modules/center | 85 | 1 | - | ratón | - | 0 |
| `modules/center/CenterOptions.qml` | owned-first-party | modules/center | 111 | 1 | - | - | deshabilitado | 0 |
| `modules/center/CenterPage.qml` | owned-first-party | modules/center | 34 | 21 | - | teclado | - | 0 |
| `modules/center/CenterRow.qml` | owned-first-party | modules/center | 146 | 19 | - | teclado, ratón | deshabilitado, movimiento | 0 |
| `modules/center/CenterSearch.qml` | owned-first-party | modules/center | 76 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/CenterSidebar.qml` | owned-first-party | modules/center | 165 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/CenterTabs.qml` | owned-first-party | modules/center | 18 | 4 | - | - | - | 0 |
| `modules/center/CenterTask.qml` | owned-first-party | modules/center | 64 | 3 | - | - | - | 0 |
| `modules/center/CenterTone.qml` | owned-first-party | modules/center | 13 | 8 | - | - | - | 0 |
| `modules/center/CenterWaiting.qml` | owned-first-party | modules/center | 21 | 11 | - | - | vacío/error | 0 |
| `modules/center/Content.qml` | owned-first-party | modules/center | 374 | 30 | CortetsuProcessLauncher, CortetsuToaster | teclado, ratón | vacío/error | 85 |
| `modules/center/EventPanel.qml` | owned-first-party | modules/center | 58 | 1 | - | ratón | vacío/error | 0 |
| `modules/center/GoogleAccount.qml` | owned-first-party | modules/center | 41 | 2 | - | ratón | - | 0 |
| `modules/center/MapView.qml` | owned-first-party | modules/center | 152 | 1 | - | teclado, ratón | - | 1 |
| `modules/center/MiniMonth.qml` | owned-first-party | modules/center | 89 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/PlanDialog.qml` | owned-first-party | modules/center | 254 | 1 | - | teclado, ratón | vacío/error, deshabilitado | 0 |
| `modules/center/QuickAdd.qml` | owned-first-party | modules/center | 94 | 3 | - | teclado, ratón | deshabilitado | 0 |
| `modules/center/StudyBlock.qml` | owned-first-party | modules/center | 62 | 2 | - | teclado, ratón | - | 0 |
| `modules/center/WeekGrid.qml` | owned-first-party | modules/center | 168 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/Wrapper.qml` | owned-first-party | modules/center | 47 | 7 | - | - | movimiento | 54 |
| `modules/center/sections/AurSection.qml` | dead | modules/center | 214 | 0 | SystemUpgrade | teclado, ratón | deshabilitado | 1 |
| `modules/center/sections/CalendarSection.qml` | dead | modules/center | 175 | 0 | - | teclado, ratón | - | 2 |
| `modules/center/sections/ClimateSection.qml` | dead | modules/center | 158 | 0 | - | teclado, ratón | vacío/error | 1 |
| `modules/center/sections/GitHubHome.qml` | owned-first-party | modules/center | 80 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/sections/GitHubItem.qml` | owned-first-party | modules/center | 110 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/sections/GitHubRepo.qml` | owned-first-party | modules/center | 150 | 1 | - | teclado, ratón | - | 0 |
| `modules/center/sections/GitHubRun.qml` | owned-first-party | modules/center | 107 | 1 | - | teclado, ratón | - | 1 |
| `modules/center/sections/GitHubSection.qml` | dead | modules/center | 48 | 0 | - | teclado | - | 1 |
| `modules/center/sections/GitHubStart.qml` | owned-first-party | modules/center | 87 | 1 | CortetsuProcessLauncher, Projects | teclado, ratón | - | 0 |
| `modules/center/sections/HomeSection.qml` | dead | modules/center | 104 | 0 | - | teclado, ratón | - | 0 |
| `modules/center/sections/NewsSection.qml` | dead | modules/center | 89 | 0 | - | teclado, ratón | vacío/error | 1 |
| `modules/center/sections/SecuritySection.qml` | dead | modules/center | 164 | 0 | - | teclado, ratón | vacío/error | 1 |
| `modules/center/sections/SyncSection.qml` | dead | modules/center | 154 | 0 | CortetsuTokens | teclado, ratón | deshabilitado | 1 |
| `modules/center/sections/TailscaleSection.qml` | dead | modules/center | 116 | 0 | - | teclado, ratón | deshabilitado | 1 |
| `modules/center/sections/TasksSection.qml` | dead | modules/center | 156 | 0 | - | teclado, ratón | vacío/error | 1 |
| `modules/center/sections/VercelDeployment.qml` | owned-first-party | modules/center | 67 | 1 | - | teclado, ratón | - | 1 |
| `modules/center/sections/VercelHome.qml` | owned-first-party | modules/center | 128 | 1 | - | teclado, ratón | vacío/error | 0 |
| `modules/center/sections/VercelProject.qml` | owned-first-party | modules/center | 87 | 1 | - | ratón | - | 0 |
| `modules/center/sections/VercelSection.qml` | dead | modules/center | 48 | 0 | - | teclado | - | 1 |
| `modules/center/sections/WarpSection.qml` | dead | modules/center | 97 | 0 | - | teclado, ratón | movimiento | 1 |
| `modules/center/sections/WeatherSection.qml` | owned-first-party | modules/center | 218 | 1 | Weather | teclado, ratón | deshabilitado | 1 |
| `modules/center/sections/WorkshopSection.qml` | dead | modules/center | 72 | 0 | - | teclado, ratón | - | 1 |
| `modules/cheatsheet/Content.qml` | owned-first-party | modules/cheatsheet | 338 | 30 | - | teclado, ratón | vacío/error | 85 |
| `modules/cheatsheet/Wrapper.qml` | owned-first-party | modules/cheatsheet | 47 | 7 | - | - | movimiento | 54 |
| `modules/claude/Content.qml` | owned-first-party | modules/claude | 337 | 30 | CortetsuClaude, CortetsuProcessLauncher, CortetsuToaster | teclado, ratón | vacío/error, deshabilitado | 85 |
| `modules/claude/Wrapper.qml` | owned-first-party | modules/claude | 51 | 7 | - | - | movimiento | 54 |
| `modules/clipboard/ClipboardItem.qml` | owned-first-party | modules/clipboard | 369 | 1 | - | teclado, ratón | movimiento | 3 |
| `modules/clipboard/Content.qml` | owned-first-party | modules/clipboard | 879 | 30 | ClipboardGuard | teclado, ratón | deshabilitado, movimiento | 85 |
| `modules/clipboard/Wrapper.qml` | owned-first-party | modules/clipboard | 112 | 7 | - | - | movimiento | 54 |
| `modules/dashboard/Dash.qml` | owned-first-party | modules/dashboard | 501 | 2 | CortetsuPower, Cpu, Gpu, Lyrics, Memory, NetworkUsage, Storage, Time, Weather | teclado, ratón | deshabilitado, movimiento | 12 |
| `modules/dashboard/DashCover.qml` | owned-first-party | modules/dashboard | 46 | 1 | - | - | - | 0 |
| `modules/dashboard/DashGauge.qml` | owned-first-party | modules/dashboard | 55 | 1 | - | - | - | 1 |
| `modules/dashboard/DashHourChart.qml` | owned-first-party | modules/dashboard | 79 | 2 | - | - | - | 1 |
| `modules/dashboard/DashInk.qml` | owned-first-party | modules/dashboard | 19 | 8 | - | - | - | 2 |
| `modules/dashboard/DashLabel.qml` | owned-first-party | modules/dashboard | 21 | 5 | - | - | - | 1 |
| `modules/dashboard/DashLyricLines.qml` | owned-first-party | modules/dashboard | 44 | 1 | Lyrics | - | - | 1 |
| `modules/dashboard/DashLyrics.qml` | owned-first-party | modules/dashboard | 107 | 1 | Lyrics, Players | ratón | deshabilitado, movimiento | 1 |
| `modules/dashboard/DashMediaPlayer.qml` | owned-first-party | modules/dashboard | 151 | 1 | Players | - | - | 2 |
| `modules/dashboard/DashNote.qml` | owned-first-party | modules/dashboard | 42 | 3 | - | - | - | 1 |
| `modules/dashboard/DashQuickControls.qml` | owned-first-party | modules/dashboard | 136 | 1 | CortetsuContexts, GameMode, Notifs | teclado, ratón | deshabilitado | 0 |
| `modules/dashboard/DashRate.qml` | owned-first-party | modules/dashboard | 29 | 1 | NetworkUsage | - | - | 1 |
| `modules/dashboard/DashRule.qml` | owned-first-party | modules/dashboard | 20 | 2 | - | - | - | 0 |
| `modules/dashboard/DashWeatherSummary.qml` | owned-first-party | modules/dashboard | 42 | 1 | Weather | - | - | 2 |
| `modules/dashboard/DashboardLayer.qml` | owned-first-party | modules/dashboard | 88 | 1 | - | teclado, ratón | deshabilitado, movimiento | 3 |
| `modules/dashboard/Focus.qml` | owned-first-party | modules/dashboard | 143 | 7 | - | ratón | deshabilitado | 7 |
| `modules/dashboard/Today.qml` | owned-first-party | modules/dashboard | 176 | 2 | - | teclado, ratón | - | 7 |
| `modules/desktop/DesktopWidget.qml` | owned-first-party | modules/desktop | 169 | 19 | DesktopWidgets | - | - | 3 |
| `modules/desktop/DesktopWidgetLayer.qml` | owned-first-party | modules/desktop | 44 | 1 | DesktopWidgets | - | - | 2 |
| `modules/desktop/Editor.qml` | owned-first-party | modules/desktop | 596 | 3 | DesktopScenes, DesktopWidgets | teclado, ratón | vacío/error, deshabilitado | 4 |
| `modules/desktop/EditorWrapper.qml` | owned-first-party | modules/desktop | 50 | 1 | DesktopScenes, DesktopWidgets | - | movimiento | 2 |
| `modules/desktop/ScenePreviewSummary.qml` | owned-first-party | modules/desktop | 92 | 1 | DesktopScenes | ratón | - | 1 |
| `modules/desktop/ServiceUse.qml` | owned-first-party | modules/desktop | 35 | 14 | - | - | - | 4 |
| `modules/desktop/widgets/ActionsWidget.qml` | owned-first-party | modules/desktop | 44 | 1 | DesktopWidgets | ratón | deshabilitado | 0 |
| `modules/desktop/widgets/AgendaWidget.qml` | owned-first-party | modules/desktop | 81 | 1 | Time | - | - | 1 |
| `modules/desktop/widgets/BatteryWidget.qml` | owned-first-party | modules/desktop | 57 | 1 | CortetsuPower | - | - | 0 |
| `modules/desktop/widgets/ClockWidget.qml` | owned-first-party | modules/desktop | 178 | 1 | Time | - | deshabilitado | 0 |
| `modules/desktop/widgets/DateWidget.qml` | owned-first-party | modules/desktop | 83 | 1 | Time | - | - | 0 |
| `modules/desktop/widgets/FocusWidget.qml` | owned-first-party | modules/desktop | 84 | 1 | - | ratón | deshabilitado | 0 |
| `modules/desktop/widgets/MediaWidget.qml` | owned-first-party | modules/desktop | 35 | 1 | Players | - | - | 0 |
| `modules/desktop/widgets/MetricWidget.qml` | owned-first-party | modules/desktop | 48 | 1 | Cpu, Gpu, Memory | - | - | 0 |
| `modules/desktop/widgets/MonitorsWidget.qml` | owned-first-party | modules/desktop | 93 | 1 | - | ratón | deshabilitado | 0 |
| `modules/desktop/widgets/NetworkWidget.qml` | owned-first-party | modules/desktop | 78 | 1 | NetworkUsage | - | - | 1 |
| `modules/desktop/widgets/NoteWidget.qml` | owned-first-party | modules/desktop | 23 | 1 | - | - | - | 0 |
| `modules/desktop/widgets/OrbitalWidget.qml` | owned-first-party | modules/desktop | 48 | 1 | DesktopWidgets, Orbital | ratón | deshabilitado | 1 |
| `modules/desktop/widgets/SoundWidget.qml` | owned-first-party | modules/desktop | 83 | 1 | Players | ratón | - | 0 |
| `modules/desktop/widgets/StorageWidget.qml` | owned-first-party | modules/desktop | 57 | 1 | NetworkUsage, Storage | - | - | 0 |
| `modules/desktop/widgets/SystemWidget.qml` | owned-first-party | modules/desktop | 73 | 1 | Cpu, Gpu, Memory | - | - | 0 |
| `modules/desktop/widgets/TemperatureWidget.qml` | owned-first-party | modules/desktop | 34 | 1 | Cpu, Gpu | - | - | 0 |
| `modules/desktop/widgets/WeatherWidget.qml` | owned-first-party | modules/desktop | 70 | 1 | Weather | - | - | 1 |
| `modules/display/Wrapper.qml` | owned-first-party | modules/display | 34 | 7 | - | - | - | 54 |
| `modules/drawers/ContentWindow.qml` | owned-first-party | modules/drawers | 340 | 5 | Hypr, ShellState | - | deshabilitado, movimiento | 25 |
| `modules/drawers/Drawers.qml` | owned-first-party | modules/drawers | 25 | 1 | - | - | - | 1 |
| `modules/drawers/Exclusions.qml` | owned-first-party | modules/drawers | 32 | 2 | - | - | - | 0 |
| `modules/drawers/HoverPreviewTracker.qml` | owned-first-party | modules/drawers | 74 | 2 | - | ratón | deshabilitado | 0 |
| `modules/drawers/Interactions.qml` | owned-first-party | modules/drawers | 295 | 3 | - | ratón | deshabilitado | 11 |
| `modules/drawers/Panels.qml` | owned-first-party | modules/drawers | 294 | 8 | - | - | movimiento | 30 |
| `modules/drawers/Regions.qml` | owned-first-party | modules/drawers | 95 | 1 | - | - | - | 6 |
| `modules/filechooser/FileChooserCycle.qml` | owned-first-party | modules/filechooser | 88 | 1 | - | teclado, ratón | - | 0 |
| `modules/filechooser/FileChooserDialog.qml` | owned-first-party | modules/filechooser | 1060 | 1 | - | teclado, ratón | vacío/error, deshabilitado | 1 |
| `modules/filechooser/FileChooserRow.qml` | owned-first-party | modules/filechooser | 100 | 1 | - | ratón | - | 0 |
| `modules/hardware/CapabilitiesPanel.qml` | owned-first-party | modules/hardware | 94 | 1 | - | ratón | - | 0 |
| `modules/hardware/Content.qml` | owned-first-party | modules/hardware | 396 | 30 | CortetsuProcessLauncher | teclado, ratón | - | 85 |
| `modules/hardware/EnergyPage.qml` | owned-first-party | modules/hardware | 269 | 1 | - | - | - | 2 |
| `modules/hardware/FactRow.qml` | owned-first-party | modules/hardware | 54 | 8 | - | ratón | deshabilitado | 0 |
| `modules/hardware/GamesList.qml` | owned-first-party | modules/hardware | 70 | 1 | - | - | - | 0 |
| `modules/hardware/GamingPage.qml` | owned-first-party | modules/hardware | 192 | 1 | CortetsuContexts, GameMode, Orbital | ratón | deshabilitado | 1 |
| `modules/hardware/GpuUsers.qml` | owned-first-party | modules/hardware | 130 | 1 | Orbital, ProcessIcons | ratón | deshabilitado | 1 |
| `modules/hardware/HardwareHealthProbe.qml` | owned-first-party | modules/hardware | 101 | 1 | - | - | - | 1 |
| `modules/hardware/HardwareTelemetry.qml` | owned-first-party | modules/hardware | 197 | 1 | - | - | - | 3 |
| `modules/hardware/HistoryGraph.qml` | owned-first-party | modules/hardware | 328 | 2 | - | ratón | deshabilitado | 0 |
| `modules/hardware/IOPage.qml` | owned-first-party | modules/hardware | 340 | 2 | CortetsuProcessLauncher | - | - | 1 |
| `modules/hardware/OverviewPage.qml` | owned-first-party | modules/hardware | 307 | 1 | - | - | vacío/error | 1 |
| `modules/hardware/Panel.qml` | owned-first-party | modules/hardware | 27 | 19 | - | - | - | 4 |
| `modules/hardware/PerformancePage.qml` | owned-first-party | modules/hardware | 174 | 1 | - | - | - | 0 |
| `modules/hardware/PortsPanel.qml` | owned-first-party | modules/hardware | 375 | 1 | - | teclado, ratón | vacío/error, deshabilitado | 3 |
| `modules/hardware/PortsProbe.qml` | owned-first-party | modules/hardware | 150 | 1 | - | - | - | 1 |
| `modules/hardware/PowerAutomationPage.qml` | owned-first-party | modules/hardware | 514 | 1 | - | ratón | deshabilitado | 2 |
| `modules/hardware/PowerPage.qml` | owned-first-party | modules/hardware | 294 | 2 | - | - | deshabilitado | 2 |
| `modules/hardware/ProcessesPage.qml` | owned-first-party | modules/hardware | 673 | 1 | ProcessIcons | teclado, ratón | vacío/error, deshabilitado | 2 |
| `modules/hardware/ProfileChoice.qml` | owned-first-party | modules/hardware | 123 | 2 | - | teclado, ratón | deshabilitado, movimiento | 1 |
| `modules/hardware/SensorsPage.qml` | owned-first-party | modules/hardware | 319 | 1 | - | - | - | 0 |
| `modules/hardware/ShellDiagnosis.qml` | owned-first-party | modules/hardware | 125 | 1 | CortetsuSpectrum, Cpu, Gpu, Memory, NetworkUsage, Storage | ratón | - | 2 |
| `modules/hardware/StartupPage.qml` | owned-first-party | modules/hardware | 496 | 1 | ProcessIcons | teclado, ratón | vacío/error, deshabilitado | 3 |
| `modules/hardware/SystemPage.qml` | owned-first-party | modules/hardware | 200 | 1 | - | ratón | - | 0 |
| `modules/hardware/VolumesPanel.qml` | owned-first-party | modules/hardware | 455 | 1 | - | teclado, ratón | vacío/error, deshabilitado | 2 |
| `modules/hardware/Wrapper.qml` | owned-first-party | modules/hardware | 50 | 7 | - | - | movimiento | 54 |
| `modules/hardware/summary/CapacityBlock.qml` | owned-first-party | modules/hardware | 80 | 1 | - | - | - | 1 |
| `modules/hardware/summary/ContextLink.qml` | owned-first-party | modules/hardware | 53 | 1 | - | - | - | 0 |
| `modules/hardware/summary/CpuBlock.qml` | owned-first-party | modules/hardware | 89 | 1 | - | - | - | 0 |
| `modules/hardware/summary/FailedUnits.qml` | owned-first-party | modules/hardware | 126 | 1 | ProcessIcons | ratón | - | 1 |
| `modules/hardware/summary/GpuRow.qml` | owned-first-party | modules/hardware | 72 | 1 | - | - | - | 0 |
| `modules/hardware/summary/HealthBanner.qml` | owned-first-party | modules/hardware | 322 | 1 | - | ratón | deshabilitado | 1 |
| `modules/hardware/summary/NavBlock.qml` | owned-first-party | modules/hardware | 94 | 6 | - | teclado, ratón | movimiento | 1 |
| `modules/hardware/summary/ProcessBlock.qml` | owned-first-party | modules/hardware | 136 | 1 | ProcessIcons | - | - | 0 |
| `modules/hardware/summary/SeverityIcon.qml` | owned-first-party | modules/hardware | 16 | 4 | - | - | - | 0 |
| `modules/hardware/summary/Sparkline.qml` | owned-first-party | modules/hardware | 55 | 1 | - | - | - | 0 |
| `modules/hardware/summary/SummaryFacts.qml` | owned-first-party | modules/hardware | 42 | 3 | - | - | - | 0 |
| `modules/hardware/summary/SummaryLabel.qml` | owned-first-party | modules/hardware | 49 | 14 | - | - | - | 0 |
| `modules/keyboards/Content.qml` | owned-first-party | modules/keyboards | 535 | 30 | - | teclado, ratón | vacío/error, deshabilitado, movimiento | 85 |
| `modules/keyboards/DeviceList.qml` | owned-first-party | modules/keyboards | 116 | 1 | - | ratón | - | 0 |
| `modules/keyboards/EditorPanel.qml` | owned-first-party | modules/keyboards | 487 | 1 | - | ratón | vacío/error, deshabilitado, movimiento | 0 |
| `modules/keyboards/KeyCap.qml` | owned-first-party | modules/keyboards | 45 | 2 | - | - | - | 1 |
| `modules/keyboards/KeyCaps.qml` | owned-first-party | modules/keyboards | 40 | 3 | - | - | - | 1 |
| `modules/keyboards/KeyboardsBackend.qml` | owned-first-party | modules/keyboards | 284 | 1 | - | - | - | 2 |
| `modules/keyboards/ProbeBar.qml` | owned-first-party | modules/keyboards | 78 | 1 | - | ratón | deshabilitado | 0 |
| `modules/keyboards/SelectableRow.qml` | owned-first-party | modules/keyboards | 118 | 1 | - | teclado, ratón | - | 1 |
| `modules/keyboards/Wrapper.qml` | owned-first-party | modules/keyboards | 49 | 7 | - | - | movimiento | 54 |
| `modules/launcher/AppList.qml` | owned-first-party | modules/launcher | 1231 | 4 | Actions, Apps, Calc, CortetsuProcessLauncher, Emojis, Files, M3Variants, Projects, Schemes, TmuxSessions | ratón | deshabilitado | 12 |
| `modules/launcher/Content.qml` | owned-first-party | modules/launcher | 488 | 30 | Actions, Apps, CortetsuProcessLauncher | teclado, ratón | - | 85 |
| `modules/launcher/ContentList.qml` | owned-first-party | modules/launcher | 214 | 1 | Files, Projects, TmuxSessions | teclado | vacío/error, movimiento | 8 |
| `modules/launcher/LauncherAppDialog.qml` | owned-first-party | modules/launcher | 24 | 1 | - | - | - | 0 |
| `modules/launcher/LauncherFavourites.qml` | owned-first-party | modules/launcher | 106 | 1 | - | teclado, ratón | - | 0 |
| `modules/launcher/LauncherNav.qml` | owned-first-party | modules/launcher | 80 | 1 | - | teclado, ratón | - | 0 |
| `modules/launcher/LauncherSide.qml` | owned-first-party | modules/launcher | 191 | 1 | Apps, Cpu, Memory, Storage | teclado, ratón | - | 0 |
| `modules/launcher/WallpaperItem.qml` | owned-first-party | modules/launcher | 91 | 1 | - | ratón | deshabilitado, movimiento | 4 |
| `modules/launcher/WallpaperList.qml` | owned-first-party | modules/launcher | 87 | 1 | - | - | - | 5 |
| `modules/launcher/services/Actions.qml` | owned-first-party | modules/launcher | 290 | 5 | Apps, CortetsuContexts, CortetsuPower, CortetsuProcessLauncher, CortetsuSession, DesktopScenes, Orbital | ratón | deshabilitado | 11 |
| `modules/launcher/services/Apps.qml` | owned-first-party | modules/launcher | 229 | 11 | CortetsuProcessLauncher, CortetsuToaster | - | - | 7 |
| `modules/launcher/services/Calc.qml` | owned-first-party | modules/launcher | 114 | 1 | Files | - | - | 5 |
| `modules/launcher/services/Emojis.qml` | owned-first-party | modules/launcher | 55 | 2 | CortetsuToaster | ratón | - | 0 |
| `modules/launcher/services/Files.qml` | owned-first-party | modules/launcher | 143 | 4 | CortetsuProcessLauncher | ratón | - | 9 |
| `modules/launcher/services/M3Variants.qml` | owned-first-party | modules/launcher | 93 | 3 | CortetsuColours | ratón | - | 4 |
| `modules/launcher/services/Projects.qml` | owned-first-party | modules/launcher | 362 | 4 | CortetsuProcessLauncher, DesktopScenes | ratón | - | 4 |
| `modules/launcher/services/Schemes.qml` | owned-first-party | modules/launcher | 240 | 3 | CortetsuColours, CortetsuThemes, M3Variants | ratón | - | 4 |
| `modules/launcher/services/TmuxSessions.qml` | owned-first-party | modules/launcher | 85 | 2 | CortetsuProcessLauncher, Projects | ratón | - | 1 |
| `modules/lock/Lock.qml` | owned-first-party | modules/lock | 121 | 9 | - | - | - | 13 |
| `modules/lock/LockBlackHole.qml` | owned-first-party | modules/lock | 77 | 1 | - | - | - | 1 |
| `modules/lock/LockBubble.qml` | owned-first-party | modules/lock | 61 | 1 | - | - | - | 0 |
| `modules/lock/LockCard.qml` | owned-first-party | modules/lock | 602 | 2 | CortetsuPower, Cpu, Gpu, Memory, NetworkUsage, Players, Storage, Time, Weather | ratón | deshabilitado, movimiento | 9 |
| `modules/lock/LockClock.qml` | owned-first-party | modules/lock | 29 | 4 | - | - | - | 1 |
| `modules/lock/LockMissed.qml` | owned-first-party | modules/lock | 139 | 1 | Notifs | - | - | 1 |
| `modules/lock/LockMusicCard.qml` | owned-first-party | modules/lock | 198 | 1 | Lyrics, Players | ratón | deshabilitado | 2 |
| `modules/lock/LockSessionControls.qml` | owned-first-party | modules/lock | 105 | 1 | - | teclado, ratón | - | 1 |
| `modules/lock/LockSky.qml` | owned-first-party | modules/lock | 103 | 1 | - | - | - | 1 |
| `modules/lock/LockSurface.qml` | owned-first-party | modules/lock | 150 | 2 | CortetsuPower | teclado | deshabilitado | 8 |
| `modules/lock/LockUsageCard.qml` | owned-first-party | modules/lock | 112 | 1 | - | - | - | 1 |
| `modules/lock/Pam.qml` | owned-first-party | modules/lock | 304 | 3 | - | - | deshabilitado | 6 |
| `modules/notifications/Notification.qml` | owned-first-party | modules/notifications | 381 | 4 | Players | teclado, ratón | movimiento | 12 |
| `modules/notifications/Wrapper.qml` | owned-first-party | modules/notifications | 195 | 7 | Notifs | ratón | movimiento | 54 |
| `modules/osd/Content.qml` | owned-first-party | modules/osd | 71 | 30 | - | ratón | - | 85 |
| `modules/osd/FullContent.qml` | owned-first-party | modules/osd | 834 | 1 | Brightness, Connectivity, CortetsuContexts, CortetsuPower, DisplayCalibration, GameMode, Orbital, Players, ShellState | ratón | deshabilitado | 18 |
| `modules/osd/LevelRow.qml` | owned-first-party | modules/osd | 87 | 1 | - | ratón | deshabilitado | 0 |
| `modules/osd/MiniFloating.qml` | owned-first-party | modules/osd | 83 | 3 | - | - | - | 4 |
| `modules/osd/MiniGlyph.qml` | owned-first-party | modules/osd | 44 | 2 | - | - | - | 1 |
| `modules/osd/MiniMinimal.qml` | owned-first-party | modules/osd | 86 | 2 | - | - | - | 4 |
| `modules/osd/MiniReading.qml` | owned-first-party | modules/osd | 66 | 5 | - | - | movimiento | 3 |
| `modules/osd/MiniSlider.qml` | owned-first-party | modules/osd | 104 | 3 | - | - | - | 5 |
| `modules/osd/QuickCard.qml` | owned-first-party | modules/osd | 83 | 1 | - | ratón | - | 0 |
| `modules/osd/Wrapper.qml` | owned-first-party | modules/osd | 206 | 7 | Brightness, Players | - | movimiento | 54 |
| `modules/overview/Content.qml` | owned-first-party | modules/overview | 1029 | 30 | - | teclado, ratón | vacío/error | 85 |
| `modules/overview/WindowCard.qml` | owned-first-party | modules/overview | 615 | 1 | - | teclado, ratón | movimiento | 7 |
| `modules/overview/Wrapper.qml` | owned-first-party | modules/overview | 48 | 7 | - | - | movimiento | 54 |
| `modules/polkit/PolkitDialog.qml` | owned-first-party | modules/polkit | 225 | 1 | - | teclado, ratón | deshabilitado | 3 |
| `modules/pomodoro/Pomodoro.qml` | owned-first-party | modules/pomodoro | 109 | 10 | CortetsuToaster | - | - | 15 |
| `modules/pomodoro/TimerEntry.qml` | owned-first-party | modules/pomodoro | 112 | 1 | - | teclado, ratón | deshabilitado | 0 |
| `modules/prompt/SecretPrompt.qml` | owned-first-party | modules/prompt | 295 | 1 | - | teclado, ratón | deshabilitado | 3 |
| `modules/screenshare/ScreenShare.qml` | owned-first-party | modules/screenshare | 200 | 1 | - | - | - | 0 |
| `modules/screenshare/ScreenSharePanel.qml` | owned-first-party | modules/screenshare | 382 | 1 | - | teclado, ratón | vacío/error, deshabilitado, movimiento | 3 |
| `modules/screenshare/ScreenSharePicker.qml` | owned-first-party | modules/screenshare | 53 | 1 | - | - | - | 2 |
| `modules/session/Content.qml` | owned-first-party | modules/session | 285 | 30 | CortetsuSession | ratón | deshabilitado | 85 |
| `modules/session/Wrapper.qml` | owned-first-party | modules/session | 33 | 7 | - | - | movimiento | 54 |
| `modules/settings/Content.qml` | owned-first-party | modules/settings | 391 | 30 | - | teclado, ratón | deshabilitado, movimiento | 85 |
| `modules/settings/NetworkPage.qml` | owned-first-party | modules/settings | 272 | 1 | Connectivity, CortetsuSettingsNetwork | ratón | deshabilitado | 4 |
| `modules/settings/Nexus.qml` | owned-first-party | modules/settings | 377 | 2 | - | teclado, ratón | vacío/error, movimiento | 4 |
| `modules/settings/NexusResult.qml` | owned-first-party | modules/settings | 83 | 1 | - | teclado, ratón | - | 0 |
| `modules/settings/NexusRow.qml` | owned-first-party | modules/settings | 168 | 1 | - | teclado, ratón | movimiento | 0 |
| `modules/settings/PageRegistry.qml` | owned-first-party | modules/settings | 48 | 3 | - | - | - | 3 |
| `modules/settings/SettingsContext.qml` | owned-first-party | modules/settings | 180 | 1 | Brightness, Connectivity, CortetsuPower, CortetsuThemes, Hypr, Schemes, ShellState | - | - | 7 |
| `modules/settings/SettingsController.qml` | owned-first-party | modules/settings | 203 | 18 | - | - | - | 9 |
| `modules/settings/SettingsHeader.qml` | owned-first-party | modules/settings | 88 | 1 | - | ratón | - | 0 |
| `modules/settings/bluetooth/BluetoothPage.qml` | owned-first-party | modules/settings/bluetooth | 198 | 2 | - | - | vacío/error, deshabilitado | 3 |
| `modules/settings/bluetooth/DeviceDetailPanel.qml` | owned-first-party | modules/settings/bluetooth | 361 | 1 | - | ratón | vacío/error, deshabilitado | 1 |
| `modules/settings/bluetooth/DeviceListPanel.qml` | owned-first-party | modules/settings/bluetooth | 276 | 1 | - | teclado, ratón | vacío/error | 0 |
| `modules/settings/controls/EqCurve.qml` | owned-first-party | modules/settings/controls | 111 | 1 | - | - | - | 1 |
| `modules/settings/controls/HubAnchorPicker.qml` | owned-first-party | modules/settings/controls | 135 | 1 | - | teclado, ratón | deshabilitado | 1 |
| `modules/settings/controls/ResetButton.qml` | owned-first-party | modules/settings/controls | 48 | 2 | - | ratón | - | 0 |
| `modules/settings/controls/RevealHighlight.qml` | owned-first-party | modules/settings/controls | 45 | 1 | - | - | movimiento | 0 |
| `modules/settings/controls/SaveIndicator.qml` | owned-first-party | modules/settings/controls | 59 | 1 | - | - | movimiento | 1 |
| `modules/settings/controls/SettingActionRow.qml` | owned-first-party | modules/settings/controls | 63 | 40 | - | ratón | deshabilitado | 1 |
| `modules/settings/controls/SettingFact.qml` | owned-first-party | modules/settings/controls | 45 | 1 | CortetsuTokens | - | - | 0 |
| `modules/settings/controls/SettingKeycapRow.qml` | owned-first-party | modules/settings/controls | 58 | 1 | CortetsuTokens | - | - | 0 |
| `modules/settings/controls/SettingNavRow.qml` | owned-first-party | modules/settings/controls | 43 | 5 | - | ratón | - | 2 |
| `modules/settings/controls/SettingRow.qml` | owned-first-party | modules/settings/controls | 201 | 13 | - | teclado, ratón | deshabilitado, movimiento | 2 |
| `modules/settings/controls/SettingSegmented.qml` | owned-first-party | modules/settings/controls | 115 | 7 | - | teclado, ratón | deshabilitado | 1 |
| `modules/settings/controls/SettingSelect.qml` | owned-first-party | modules/settings/controls | 269 | 1 | - | teclado, ratón | deshabilitado, movimiento | 1 |
| `modules/settings/controls/SettingSelectRow.qml` | owned-first-party | modules/settings/controls | 66 | 18 | - | - | deshabilitado | 3 |
| `modules/settings/controls/SettingSliderRow.qml` | owned-first-party | modules/settings/controls | 68 | 18 | - | ratón | deshabilitado | 2 |
| `modules/settings/controls/SettingTextRow.qml` | owned-first-party | modules/settings/controls | 57 | 12 | - | teclado | deshabilitado | 0 |
| `modules/settings/controls/SettingToggleRow.qml` | owned-first-party | modules/settings/controls | 53 | 36 | - | teclado, ratón | deshabilitado | 4 |
| `modules/settings/controls/SettingValueRow.qml` | owned-first-party | modules/settings/controls | 31 | 34 | CortetsuTokens | - | - | 3 |
| `modules/settings/controls/SettingsCard.qml` | owned-first-party | modules/settings/controls | 15 | 4 | - | - | - | 1 |
| `modules/settings/controls/SettingsColumns.qml` | owned-first-party | modules/settings/controls | 37 | 7 | - | - | - | 1 |
| `modules/settings/controls/SettingsFlow.qml` | owned-first-party | modules/settings/controls | 10 | 15 | - | - | - | 0 |
| `modules/settings/controls/SettingsGroup.qml` | owned-first-party | modules/settings/controls | 232 | 61 | - | teclado, ratón | deshabilitado, movimiento | 1 |
| `modules/settings/controls/SettingsPage.qml` | owned-first-party | modules/settings/controls | 36 | 30 | - | - | - | 0 |
| `modules/settings/controls/StoredFileRows.qml` | owned-first-party | modules/settings/controls | 76 | 2 | - | - | - | 0 |
| `modules/settings/controls/ThemePreview.qml` | owned-first-party | modules/settings/controls | 172 | 2 | - | - | - | 0 |
| `modules/settings/controls/ThemeSwatch.qml` | owned-first-party | modules/settings/controls | 75 | 1 | - | - | - | 0 |
| `modules/settings/controls/VariantPicker.qml` | owned-first-party | modules/settings/controls | 189 | 7 | - | teclado, ratón | deshabilitado | 0 |
| `modules/settings/display/DisplayArrangement.qml` | owned-first-party | modules/settings/display | 158 | 1 | - | teclado, ratón | vacío/error | 2 |
| `modules/settings/display/DisplayColour.qml` | owned-first-party | modules/settings/display | 206 | 1 | DisplayCalibration, DisplayVibrance, Nvibrant | - | deshabilitado | 1 |
| `modules/settings/display/DisplayIdentify.qml` | owned-first-party | modules/settings/display | 60 | 1 | - | - | - | 0 |
| `modules/settings/display/DisplayInfoBar.qml` | owned-first-party | modules/settings/display | 110 | 1 | - | ratón | deshabilitado | 0 |
| `modules/settings/display/DisplayPage.qml` | owned-first-party | modules/settings/display | 349 | 2 | Nvibrant | ratón | deshabilitado | 1 |
| `modules/settings/network/NetworkDetailPanel.qml` | owned-first-party | modules/settings/network | 337 | 1 | CortetsuSettingsNetwork, NetworkUsage | ratón | vacío/error, deshabilitado | 1 |
| `modules/settings/network/NetworkHero.qml` | owned-first-party | modules/settings/network | 132 | 1 | CortetsuSettingsNetwork | ratón | deshabilitado | 0 |
| `modules/settings/network/NetworkListPanel.qml` | owned-first-party | modules/settings/network | 272 | 1 | CortetsuSettingsNetwork | teclado, ratón | vacío/error, deshabilitado | 0 |
| `modules/settings/network/SignalBars.qml` | owned-first-party | modules/settings/network | 29 | 2 | - | - | - | 0 |
| `modules/settings/pages/AboutPage.qml` | owned-first-party | modules/settings/pages | 177 | 1 | - | - | - | 0 |
| `modules/settings/pages/AutomationPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/BackgroundPage.qml` | owned-first-party | modules/settings/pages | 15 | 1 | - | - | - | 0 |
| `modules/settings/pages/BluetoothPage.qml` | owned-first-party | modules/settings/pages | 14 | 1 | - | - | - | 3 |
| `modules/settings/pages/BottomhubPage.qml` | owned-first-party | modules/settings/pages | 13 | 1 | - | - | - | 0 |
| `modules/settings/pages/CapturePage.qml` | owned-first-party | modules/settings/pages | 16 | 1 | - | - | - | 0 |
| `modules/settings/pages/ClockPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/ContextsPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/DiagnosticsPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/DisplayPage.qml` | owned-first-party | modules/settings/pages | 14 | 1 | - | - | - | 1 |
| `modules/settings/pages/HomePage.qml` | owned-first-party | modules/settings/pages | 207 | 2 | - | ratón | - | 2 |
| `modules/settings/pages/IconsPage.qml` | owned-first-party | modules/settings/pages | 13 | 1 | - | - | - | 0 |
| `modules/settings/pages/InputPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/LauncherPage.qml` | owned-first-party | modules/settings/pages | 13 | 1 | - | - | - | 0 |
| `modules/settings/pages/LibraryPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/MotionPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/NotificationsPage.qml` | owned-first-party | modules/settings/pages | 13 | 1 | - | - | - | 0 |
| `modules/settings/pages/PowerPage.qml` | owned-first-party | modules/settings/pages | 12 | 2 | - | - | - | 2 |
| `modules/settings/pages/PrivacyPage.qml` | owned-first-party | modules/settings/pages | 16 | 1 | - | - | - | 0 |
| `modules/settings/pages/ProfilesPage.qml` | owned-first-party | modules/settings/pages | 16 | 1 | - | - | - | 0 |
| `modules/settings/pages/ScreensPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/ShortcutsPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/SoundPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/SyncPage.qml` | owned-first-party | modules/settings/pages | 15 | 1 | - | - | - | 0 |
| `modules/settings/pages/ThemesPage.qml` | owned-first-party | modules/settings/pages | 21 | 1 | - | - | - | 0 |
| `modules/settings/pages/TouchpadPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/UpdatesPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/WeatherPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/pages/WifiPage.qml` | owned-first-party | modules/settings/pages | 14 | 1 | - | - | - | 0 |
| `modules/settings/pages/WindowsPage.qml` | owned-first-party | modules/settings/pages | 12 | 1 | - | - | - | 0 |
| `modules/settings/sections/AccessibilitySection.qml` | owned-first-party | modules/settings/sections | 97 | 1 | - | - | deshabilitado | 1 |
| `modules/settings/sections/AudioSection.qml` | owned-first-party | modules/settings/sections | 346 | 1 | CortetsuEqualizer, CortetsuSpectrum | ratón | vacío/error, deshabilitado | 1 |
| `modules/settings/sections/AutomationSection.qml` | owned-first-party | modules/settings/sections | 159 | 1 | - | - | deshabilitado | 2 |
| `modules/settings/sections/BarVariantPicker.qml` | owned-first-party | modules/settings/sections | 27 | 1 | - | - | - | 1 |
| `modules/settings/sections/BottomHubSection.qml` | owned-first-party | modules/settings/sections | 340 | 1 | - | - | - | 1 |
| `modules/settings/sections/ClipboardPrivacyGroup.qml` | owned-first-party | modules/settings/sections | 100 | 1 | ClipboardGuard | - | deshabilitado | 0 |
| `modules/settings/sections/ClockUnitsSection.qml` | owned-first-party | modules/settings/sections | 38 | 1 | - | - | - | 0 |
| `modules/settings/sections/ComponentGallerySection.qml` | owned-first-party | modules/settings/sections | 165 | 1 | - | - | vacío/error, deshabilitado | 1 |
| `modules/settings/sections/ContextsSection.qml` | owned-first-party | modules/settings/sections | 396 | 1 | CortetsuContexts, DesktopScenes, Orbital | - | deshabilitado | 0 |
| `modules/settings/sections/DashboardSection.qml` | owned-first-party | modules/settings/sections | 166 | 1 | Weather | - | deshabilitado | 1 |
| `modules/settings/sections/DecisionsGroup.qml` | owned-first-party | modules/settings/sections | 133 | 1 | CortetsuContexts, CortetsuRules, DecisionLog | ratón | - | 0 |
| `modules/settings/sections/DiagnosticsSection.qml` | owned-first-party | modules/settings/sections | 134 | 1 | - | - | - | 2 |
| `modules/settings/sections/HooksGroup.qml` | owned-first-party | modules/settings/sections | 76 | 1 | CortetsuProcessLauncher | - | deshabilitado | 1 |
| `modules/settings/sections/HubSample.qml` | owned-first-party | modules/settings/sections | 32 | 3 | - | - | - | 2 |
| `modules/settings/sections/HubShapePicker.qml` | owned-first-party | modules/settings/sections | 27 | 1 | - | - | - | 1 |
| `modules/settings/sections/IconSourcesSection.qml` | owned-first-party | modules/settings/sections | 73 | 1 | IconThemes | - | - | 0 |
| `modules/settings/sections/IconThemeSection.qml` | owned-first-party | modules/settings/sections | 164 | 1 | IconThemes | teclado, ratón | vacío/error | 0 |
| `modules/settings/sections/InputSection.qml` | owned-first-party | modules/settings/sections | 38 | 1 | - | - | - | 0 |
| `modules/settings/sections/IntegrationsList.qml` | owned-first-party | modules/settings/sections | 32 | 1 | Orbital | - | - | 1 |
| `modules/settings/sections/IntegrationsSection.qml` | owned-first-party | modules/settings/sections | 46 | 1 | CortetsuThemes | - | deshabilitado | 0 |
| `modules/settings/sections/KeptCopySection.qml` | owned-first-party | modules/settings/sections | 54 | 1 | CortetsuContexts | - | - | 0 |
| `modules/settings/sections/LauncherSection.qml` | owned-first-party | modules/settings/sections | 221 | 1 | - | ratón | deshabilitado | 2 |
| `modules/settings/sections/LauncherVariantPicker.qml` | owned-first-party | modules/settings/sections | 74 | 1 | - | - | - | 1 |
| `modules/settings/sections/LockVariantPicker.qml` | owned-first-party | modules/settings/sections | 48 | 1 | - | - | - | 1 |
| `modules/settings/sections/NotificationVariantPicker.qml` | owned-first-party | modules/settings/sections | 83 | 1 | - | teclado | - | 1 |
| `modules/settings/sections/NotificationsSection.qml` | owned-first-party | modules/settings/sections | 270 | 1 | Integrations | - | deshabilitado | 2 |
| `modules/settings/sections/OsdSection.qml` | owned-first-party | modules/settings/sections | 26 | 1 | - | - | - | 0 |
| `modules/settings/sections/OsdVariantPicker.qml` | owned-first-party | modules/settings/sections | 67 | 2 | - | - | - | 1 |
| `modules/settings/sections/OverviewSection.qml` | owned-first-party | modules/settings/sections | 166 | 1 | - | - | - | 0 |
| `modules/settings/sections/PermissionsGroup.qml` | owned-first-party | modules/settings/sections | 59 | 1 | - | - | - | 1 |
| `modules/settings/sections/PowerSection.qml` | owned-first-party | modules/settings/sections | 297 | 1 | CortetsuPower, CortetsuSession | - | deshabilitado | 0 |
| `modules/settings/sections/PrivacySection.qml` | owned-first-party | modules/settings/sections | 110 | 1 | CortetsuProcessLauncher, DecisionLog, HyprWindowStyle | - | - | 1 |
| `modules/settings/sections/PrivateAppsGroup.qml` | owned-first-party | modules/settings/sections | 56 | 1 | HyprWindowStyle | - | - | 0 |
| `modules/settings/sections/RecorderSection.qml` | owned-first-party | modules/settings/sections | 35 | 1 | - | - | - | 0 |
| `modules/settings/sections/RecordingsSection.qml` | owned-first-party | modules/settings/sections | 70 | 1 | CortetsuProcessLauncher | - | - | 1 |
| `modules/settings/sections/RelatedSection.qml` | owned-first-party | modules/settings/sections | 31 | 2 | - | - | - | 0 |
| `modules/settings/sections/RulesGroup.qml` | owned-first-party | modules/settings/sections | 242 | 1 | CortetsuContexts, CortetsuRules, DesktopScenes | ratón | deshabilitado | 0 |
| `modules/settings/sections/SceneMap.qml` | owned-first-party | modules/settings/sections | 89 | 1 | DesktopScenes, DesktopWidgets | - | - | 0 |
| `modules/settings/sections/ScenesSection.qml` | owned-first-party | modules/settings/sections | 339 | 1 | DesktopScenes, DesktopWidgets | ratón | deshabilitado | 1 |
| `modules/settings/sections/SchemeSection.qml` | owned-first-party | modules/settings/sections | 232 | 1 | CortetsuColours, CortetsuThemes, M3Variants, Schemes | ratón | vacío/error, deshabilitado | 1 |
| `modules/settings/sections/ScreensSection.qml` | owned-first-party | modules/settings/sections | 327 | 1 | - | - | deshabilitado | 1 |
| `modules/settings/sections/ScreenshotSection.qml` | owned-first-party | modules/settings/sections | 35 | 1 | - | - | - | 0 |
| `modules/settings/sections/ShortcutsSection.qml` | owned-first-party | modules/settings/sections | 164 | 1 | - | - | vacío/error | 2 |
| `modules/settings/sections/StreamRoute.qml` | owned-first-party | modules/settings/sections | 24 | 1 | - | - | - | 0 |
| `modules/settings/sections/SwitcherVariantPicker.qml` | owned-first-party | modules/settings/sections | 59 | 1 | - | - | - | 1 |
| `modules/settings/sections/ThemeGallery.qml` | owned-first-party | modules/settings/sections | 326 | 1 | CortetsuThemes | teclado, ratón | deshabilitado | 0 |
| `modules/settings/sections/ThemeGeometrySection.qml` | owned-first-party | modules/settings/sections | 71 | 1 | CortetsuThemes | - | deshabilitado | 0 |
| `modules/settings/sections/ThemeOptionsSection.qml` | owned-first-party | modules/settings/sections | 44 | 1 | CortetsuColours, CortetsuThemes | - | deshabilitado | 0 |
| `modules/settings/sections/ThemeProfileSection.qml` | owned-first-party | modules/settings/sections | 55 | 1 | CortetsuThemes | - | deshabilitado | 0 |
| `modules/settings/sections/ThemeResetSection.qml` | owned-first-party | modules/settings/sections | 20 | 1 | CortetsuThemes | - | - | 0 |
| `modules/settings/sections/TouchpadSection.qml` | owned-first-party | modules/settings/sections | 233 | 1 | Apps, HyprWindowStyle | - | - | 0 |
| `modules/settings/sections/UpdatesAdvisories.qml` | owned-first-party | modules/settings/sections | 259 | 2 | - | ratón | - | 1 |
| `modules/settings/sections/UpdatesCells.qml` | owned-first-party | modules/settings/sections | 24 | 2 | - | - | - | 0 |
| `modules/settings/sections/UpdatesHero.qml` | owned-first-party | modules/settings/sections | 127 | 1 | SystemUpgrade | - | - | 1 |
| `modules/settings/sections/UpdatesHistory.qml` | owned-first-party | modules/settings/sections | 190 | 1 | - | ratón | - | 1 |
| `modules/settings/sections/UpdatesIntegrations.qml` | owned-first-party | modules/settings/sections | 131 | 1 | CortetsuProcessLauncher | - | deshabilitado | 1 |
| `modules/settings/sections/UpdatesProgress.qml` | owned-first-party | modules/settings/sections | 174 | 1 | SystemUpgrade | - | - | 1 |
| `modules/settings/sections/UpdatesSection.qml` | owned-first-party | modules/settings/sections | 348 | 3 | SystemUpgrade | - | - | 3 |
| `modules/settings/sections/VisualiserSection.qml` | owned-first-party | modules/settings/sections | 60 | 1 | - | - | deshabilitado | 0 |
| `modules/settings/sections/WaitingAgentsGroup.qml` | owned-first-party | modules/settings/sections | 107 | 1 | - | - | - | 2 |
| `modules/settings/sections/WallpaperSection.qml` | owned-first-party | modules/settings/sections | 311 | 1 | Orbital | ratón | deshabilitado | 2 |
| `modules/settings/sections/WeatherSection.qml` | owned-first-party | modules/settings/sections | 86 | 1 | Weather | - | - | 1 |
| `modules/settings/sections/WhyGroup.qml` | owned-first-party | modules/settings/sections | 80 | 1 | CortetsuContexts, CortetsuRules, DecisionLog, DesktopScenes | - | - | 0 |
| `modules/settings/sections/WidgetsSection.qml` | owned-first-party | modules/settings/sections | 136 | 1 | DesktopWidgets | ratón | - | 1 |
| `modules/settings/sections/WindowLevelRow.qml` | owned-first-party | modules/settings/sections | 33 | 1 | HyprWindowStyle | - | - | 0 |
| `modules/settings/sections/WindowsSection.qml` | owned-first-party | modules/settings/sections | 117 | 1 | - | - | deshabilitado | 0 |
| `modules/sidebar/Content.qml` | owned-first-party | modules/sidebar | 562 | 30 | Notifs | teclado, ratón | vacío/error | 85 |
| `modules/sidebar/SideCard.qml` | owned-first-party | modules/sidebar | 107 | 2 | - | teclado, ratón | - | 0 |
| `modules/sidebar/Wrapper.qml` | owned-first-party | modules/sidebar | 60 | 7 | - | - | movimiento | 54 |
| `modules/switcher/SwitcherCard.qml` | owned-first-party | modules/switcher | 223 | 1 | - | ratón | movimiento | 0 |
| `modules/switcher/SwitcherIcons.qml` | owned-first-party | modules/switcher | 247 | 3 | - | ratón | movimiento | 2 |
| `modules/switcher/SwitcherStrip.qml` | owned-first-party | modules/switcher | 169 | 3 | - | ratón | deshabilitado, movimiento | 1 |
| `modules/switcher/SwitcherSurface.qml` | owned-first-party | modules/switcher | 99 | 1 | - | teclado, ratón | - | 1 |
| `modules/switcher/SwitcherWheel.qml` | owned-first-party | modules/switcher | 22 | 2 | - | ratón | - | 0 |
| `modules/utilities/toasts/ToastItem.qml` | owned-first-party | modules/utilities | 115 | 1 | - | teclado, ratón | - | 2 |
| `modules/utilities/toasts/Toasts.qml` | owned-first-party | modules/utilities | 73 | 2 | CortetsuToaster | teclado | movimiento | 5 |
| `modules/wallpaper/Content.qml` | owned-first-party | modules/wallpaper | 975 | 30 | CortetsuColours, CortetsuProcessLauncher, Orbital | teclado, ratón | deshabilitado, movimiento | 85 |
| `modules/wallpaper/OctagonFrame.qml` | owned-first-party | modules/wallpaper | 29 | 2 | - | - | - | 1 |
| `modules/wallpaper/OrbitalField.qml` | owned-first-party | modules/wallpaper | 22 | 3 | - | - | - | 0 |
| `modules/wallpaper/SteamLibrary.qml` | owned-first-party | modules/wallpaper | 886 | 2 | Orbital | teclado, ratón | deshabilitado, movimiento | 7 |
| `modules/wallpaper/SteamPlayback.qml` | owned-first-party | modules/wallpaper | 536 | 2 | CortetsuColours, Orbital | ratón | deshabilitado | 1 |
| `modules/wallpaper/WallhavenBrowser.qml` | owned-first-party | modules/wallpaper | 337 | 1 | CortetsuProcessLauncher | teclado, ratón | deshabilitado, movimiento | 2 |
| `modules/wallpaper/WallhavenTab.qml` | owned-first-party | modules/wallpaper | 19 | 1 | - | - | - | 1 |
| `modules/wallpaper/WallpaperKindPill.qml` | owned-first-party | modules/wallpaper | 34 | 1 | - | - | - | 0 |
| `modules/wallpaper/WallpaperRotation.qml` | owned-first-party | modules/wallpaper | 236 | 3 | - | - | deshabilitado | 7 |
| `modules/wallpaper/WallpaperStage.qml` | owned-first-party | modules/wallpaper | 175 | 1 | - | - | deshabilitado | 2 |
| `modules/wallpaper/WallpaperTile.qml` | owned-first-party | modules/wallpaper | 86 | 2 | - | - | deshabilitado | 2 |
| `modules/wallpaper/WeButton.qml` | owned-first-party | modules/wallpaper | 98 | 14 | - | teclado, ratón | deshabilitado | 0 |
| `modules/wallpaper/WeCheck.qml` | owned-first-party | modules/wallpaper | 75 | 5 | - | teclado, ratón | deshabilitado | 1 |
| `modules/wallpaper/WeCombo.qml` | owned-first-party | modules/wallpaper | 77 | 4 | - | teclado, ratón | - | 0 |
| `modules/wallpaper/WeDetailPanel.qml` | owned-first-party | modules/wallpaper | 313 | 2 | - | teclado, ratón | deshabilitado | 1 |
| `modules/wallpaper/WeDiscoverRows.qml` | owned-first-party | modules/wallpaper | 206 | 1 | - | ratón | deshabilitado | 1 |
| `modules/wallpaper/WeDropdown.qml` | owned-first-party | modules/wallpaper | 124 | 2 | - | teclado, ratón | - | 0 |
| `modules/wallpaper/WeFieldset.qml` | owned-first-party | modules/wallpaper | 40 | 3 | - | - | - | 0 |
| `modules/wallpaper/WeFilterSidebar.qml` | owned-first-party | modules/wallpaper | 42 | 2 | - | ratón | deshabilitado | 0 |
| `modules/wallpaper/WeFooter.qml` | owned-first-party | modules/wallpaper | 93 | 1 | - | ratón | deshabilitado | 0 |
| `modules/wallpaper/WeGroupBox.qml` | owned-first-party | modules/wallpaper | 47 | 1 | - | - | - | 0 |
| `modules/wallpaper/WeHeader.qml` | owned-first-party | modules/wallpaper | 150 | 1 | - | ratón | - | 0 |
| `modules/wallpaper/WeIcon.qml` | owned-first-party | modules/wallpaper | 11 | 7 | - | - | - | 1 |
| `modules/wallpaper/WePager.qml` | owned-first-party | modules/wallpaper | 84 | 2 | - | teclado, ratón | deshabilitado | 0 |
| `modules/wallpaper/WePerPage.qml` | owned-first-party | modules/wallpaper | 21 | 2 | - | - | - | 0 |
| `modules/wallpaper/WePropertyDivider.qml` | owned-first-party | modules/wallpaper | 22 | 1 | - | - | - | 0 |
| `modules/wallpaper/WePropertyGroup.qml` | owned-first-party | modules/wallpaper | 69 | 1 | - | teclado, ratón | - | 0 |
| `modules/wallpaper/WePropertyRow.qml` | owned-first-party | modules/wallpaper | 47 | 2 | - | - | - | 0 |
| `modules/wallpaper/WeQualityDialog.qml` | owned-first-party | modules/wallpaper | 136 | 1 | Orbital | teclado, ratón | - | 0 |
| `modules/wallpaper/WeScreenDialog.qml` | owned-first-party | modules/wallpaper | 319 | 1 | Orbital | teclado, ratón | deshabilitado | 0 |
| `modules/wallpaper/WeScrollBar.qml` | owned-first-party | modules/wallpaper | 18 | 5 | - | - | - | 0 |
| `modules/wallpaper/WeSearch.qml` | owned-first-party | modules/wallpaper | 66 | 2 | - | teclado, ratón | deshabilitado | 0 |
| `modules/wallpaper/WeSection.qml` | owned-first-party | modules/wallpaper | 68 | 2 | - | teclado, ratón | - | 1 |
| `modules/wallpaper/WeSectionHeader.qml` | owned-first-party | modules/wallpaper | 38 | 1 | - | - | - | 0 |
| `modules/wallpaper/WeSlider.qml` | owned-first-party | modules/wallpaper | 83 | 2 | - | teclado, ratón | deshabilitado | 0 |
| `modules/wallpaper/WeState.qml` | owned-first-party | modules/wallpaper | 70 | 3 | - | ratón | vacío/error, movimiento | 2 |
| `modules/wallpaper/WeTagSection.qml` | owned-first-party | modules/wallpaper | 38 | 1 | - | ratón | - | 0 |
| `modules/wallpaper/WeTile.qml` | owned-first-party | modules/wallpaper | 133 | 3 | - | ratón | deshabilitado | 1 |
| `modules/wallpaper/WeToolbar.qml` | owned-first-party | modules/wallpaper | 98 | 2 | - | teclado, ratón | - | 0 |
| `modules/wallpaper/WorkshopBrowser.qml` | owned-first-party | modules/wallpaper | 562 | 4 | CortetsuProcessLauncher | teclado, ratón | deshabilitado | 3 |
| `modules/wallpaper/WorkshopQuery.qml` | owned-first-party | modules/wallpaper | 84 | 2 | - | - | - | 1 |
| `modules/wallpaper/WorkshopTab.qml` | owned-first-party | modules/wallpaper | 25 | 2 | - | - | - | 1 |
| `modules/wallpaper/Wrapper.qml` | owned-first-party | modules/wallpaper | 49 | 7 | - | - | movimiento | 54 |
| `modules/wallpaper/tests/tst_Orbit.qml` | harness/test | modules/wallpaper | 148 | 0 | - | - | - | 1 |
| `modules/worldclock/WorldClock.qml` | owned-first-party | modules/worldclock | 193 | 1 | - | - | - | 1 |
| `modules/worldclock/WorldClockCall.qml` | owned-first-party | modules/worldclock | 43 | 1 | - | - | - | 0 |
| `modules/worldclock/WorldClockCard.qml` | owned-first-party | modules/worldclock | 254 | 1 | - | teclado, ratón | deshabilitado | 1 |
| `platform-rs/templates/cached-shell.qml` | dead | platform-rs | 35 | 0 | - | - | - | 0 |
| `services/Audio.qml` | owned-first-party | services | 33 | 9 | - | - | - | 10 |
| `services/Brightness.qml` | owned-first-party | services | 270 | 5 | - | - | - | 6 |
| `services/ClipboardGuard.qml` | owned-first-party | services | 169 | 3 | - | - | - | 2 |
| `services/Connectivity.qml` | owned-first-party | services | 66 | 7 | CortetsuProcessLauncher, CortetsuToaster | - | - | 9 |
| `services/ConnectivityBluetooth.qml` | owned-first-party | services | 326 | 3 | - | - | deshabilitado | 6 |
| `services/ConnectivityNmAdapter.qml` | owned-first-party | services | 339 | 1 | - | - | - | 4 |
| `services/ConnectivityWifi.qml` | owned-first-party | services | 287 | 4 | - | - | deshabilitado | 15 |
| `services/CortetsuClaude.qml` | owned-first-party | services | 145 | 1 | CortetsuProcessLauncher, CortetsuToaster | - | - | 3 |
| `services/CortetsuColours.qml` | owned-first-party | services | 126 | 11 | CortetsuThemes | - | - | 29 |
| `services/CortetsuContexts.qml` | owned-first-party | services | 920 | 12 | CortetsuPower, CortetsuToaster, DecisionLog, DesktopScenes, GameMode, Notifs, Orbital, ShellState | - | - | 5 |
| `services/CortetsuEqualizer.qml` | owned-first-party | services | 120 | 3 | - | - | deshabilitado | 1 |
| `services/CortetsuPower.qml` | owned-first-party | services | 86 | 18 | - | - | - | 25 |
| `services/CortetsuProcessLauncher.qml` | owned-first-party | services | 37 | 25 | - | - | - | 5 |
| `services/CortetsuRules.qml` | owned-first-party | services | 279 | 6 | CortetsuContexts, CortetsuPower, CortetsuToaster, DecisionLog, DesktopScenes | - | deshabilitado | 3 |
| `services/CortetsuSession.qml` | owned-first-party | services | 316 | 8 | - | - | - | 10 |
| `services/CortetsuSettingsNetwork.qml` | owned-first-party | services | 167 | 4 | ConnectivityWifi | - | - | 2 |
| `services/CortetsuSpectrum.qml` | owned-first-party | services | 130 | 6 | - | - | - | 6 |
| `services/CortetsuThemes.qml` | owned-first-party | services | 270 | 10 | CortetsuColours | - | deshabilitado | 7 |
| `services/CortetsuToaster.qml` | owned-first-party | services | 30 | 23 | - | - | - | 16 |
| `services/CortetsuTokens.qml` | owned-first-party | services | 18 | 6 | - | - | - | 3 |
| `services/Cpu.qml` | owned-first-party | services | 75 | 9 | - | - | - | 7 |
| `services/DecisionLog.qml` | owned-first-party | services | 44 | 5 | - | - | - | 2 |
| `services/DesktopScenes.qml` | owned-first-party | services | 773 | 15 | CortetsuToaster, DesktopWidgets | - | deshabilitado | 9 |
| `services/DesktopWidgets.qml` | owned-first-party | services | 227 | 11 | CortetsuPower, Weather | - | - | 8 |
| `services/DisplayCalibration.qml` | owned-first-party | services | 188 | 3 | Time | - | deshabilitado | 2 |
| `services/DisplayModel.qml` | owned-first-party | services | 201 | 1 | - | - | - | 1 |
| `services/DisplayPresetStore.qml` | owned-first-party | services | 68 | 1 | - | - | - | 0 |
| `services/DisplayTransaction.qml` | owned-first-party | services | 161 | 3 | - | - | - | 2 |
| `services/DisplayVibrance.qml` | owned-first-party | services | 120 | 1 | - | - | - | 3 |
| `services/GameMode.qml` | owned-first-party | services | 160 | 6 | - | - | deshabilitado | 8 |
| `services/Gpu.qml` | owned-first-party | services | 57 | 7 | - | - | - | 6 |
| `services/GuardedFile.qml` | owned-first-party | services | 212 | 3 | - | - | - | 2 |
| `services/HelperWriteQueue.qml` | owned-first-party | services | 111 | 2 | - | - | - | 2 |
| `services/Hypr.qml` | owned-first-party | services | 41 | 3 | - | - | - | 6 |
| `services/HyprWindowStyle.qml` | owned-first-party | services | 88 | 6 | - | - | - | 2 |
| `services/IconThemes.qml` | owned-first-party | services | 196 | 4 | - | - | - | 1 |
| `services/Integrations.qml` | owned-first-party | services | 42 | 15 | - | - | deshabilitado | 8 |
| `services/Lyrics.qml` | owned-first-party | services | 178 | 6 | Players | - | - | 5 |
| `services/Memory.qml` | owned-first-party | services | 40 | 10 | - | - | - | 6 |
| `services/NetworkUsage.qml` | owned-first-party | services | 157 | 8 | - | - | - | 7 |
| `services/NotifData.qml` | owned-first-party | services | 145 | 4 | Connectivity, CortetsuProcessLauncher, Notifs | - | - | 9 |
| `services/Notifs.qml` | owned-first-party | services | 430 | 7 | CortetsuToaster | - | deshabilitado | 24 |
| `services/Nvibrant.qml` | owned-first-party | services | 124 | 2 | - | - | - | 2 |
| `services/Orbital.qml` | owned-first-party | services | 434 | 31 | CortetsuContexts, CortetsuPower, CortetsuToaster, GameMode | - | - | 33 |
| `services/Players.qml` | owned-first-party | services | 103 | 18 | CortetsuToaster | - | - | 9 |
| `services/ProcessIcons.qml` | owned-first-party | services | 65 | 5 | - | - | - | 0 |
| `services/Requests.qml` | owned-first-party | services | 92 | 1 | - | - | - | 7 |
| `services/ShellState.qml` | owned-first-party | services | 88 | 6 | - | - | - | 15 |
| `services/Storage.qml` | owned-first-party | services | 29 | 7 | - | - | - | 6 |
| `services/SystemUpgrade.qml` | owned-first-party | services | 151 | 5 | - | - | - | 5 |
| `services/Time.qml` | owned-first-party | services | 27 | 11 | - | - | deshabilitado | 8 |
| `services/VPN.qml` | owned-first-party | services | 500 | 3 | CortetsuToaster | - | - | 3 |
| `services/WatchProcess.qml` | owned-first-party | services | 33 | 4 | - | - | - | 3 |
| `services/Weather.qml` | owned-first-party | services | 62 | 12 | Integrations | - | - | 13 |
| `services/integrations/GitHubNotifications.qml` | owned-first-party | services | 52 | 2 | - | - | - | 2 |
| `services/integrations/VercelDeployments.qml` | owned-first-party | services | 54 | 1 | - | - | - | 2 |
| `services/integrations/WeatherFeed.qml` | owned-first-party | services | 127 | 3 | Requests, Weather | - | - | 3 |
| `services/integrations/WeatherWallpaper.qml` | owned-first-party | services | 82 | 1 | Orbital, Weather | - | deshabilitado | 2 |
| `shell.qml` | owned-first-party | (raíz) | 125 | 91 | - | - | deshabilitado | 263 |
| `tests/qml/areapicker/tst_AnnotationEditor.qml` | harness/test | tests | 265 | 0 | - | teclado | - | 1 |
| `tests/qml/areapicker/tst_ScreenshotPreview.qml` | harness/test | tests | 117 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/fixture_ScriptModelIdentity.qml` | harness/test | tests | 51 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_BottomHubDelegateChurn.qml` | harness/test | tests | 54 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_BottomHubDelegates.qml` | harness/test | tests | 244 | 0 | - | teclado, ratón | deshabilitado | 0 |
| `tests/qml/bottomhub/tst_BottomHubResolver.qml` | harness/test | tests | 323 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_BottomHubTrayPolicy.qml` | harness/test | tests | 87 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_HoverSurfaceController.qml` | harness/test | tests | 52 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_HubAnchor.qml` | harness/test | tests | 209 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_HubControls.qml` | harness/test | tests | 156 | 0 | - | teclado | - | 0 |
| `tests/qml/bottomhub/tst_HubIslands.qml` | harness/test | tests | 166 | 0 | - | teclado | - | 0 |
| `tests/qml/bottomhub/tst_TrayNavigation.qml` | harness/test | tests | 77 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/bottomhub/tst_TraySegment.qml` | harness/test | tests | 79 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_TrayStackOwnership.qml` | harness/test | tests | 77 | 0 | - | - | - | 0 |
| `tests/qml/bottomhub/tst_WindowPreview.qml` | harness/test | tests | 84 | 0 | - | - | - | 0 |
| `tests/qml/calendar/tst_CalendarModel.qml` | harness/test | tests | 139 | 0 | - | - | - | 0 |
| `tests/qml/calendar/tst_WorldClockModel.qml` | harness/test | tests | 157 | 0 | - | - | - | 0 |
| `tests/qml/center/tst_CalendarGrid.qml` | harness/test | tests | 86 | 0 | - | - | - | 0 |
| `tests/qml/center/tst_CenterCommands.qml` | harness/test | tests | 30 | 0 | - | - | - | 0 |
| `tests/qml/center/tst_CenterNav.qml` | harness/test | tests | 80 | 0 | - | - | - | 0 |
| `tests/qml/center/tst_MapModel.qml` | harness/test | tests | 37 | 0 | - | - | - | 0 |
| `tests/qml/claude/tst_ClaudeStream.qml` | harness/test | tests | 62 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_AccessibleControls.qml` | harness/test | tests | 159 | 0 | - | teclado, ratón | deshabilitado | 0 |
| `tests/qml/components/tst_ChoiceCardPreview.qml` | harness/test | tests | 44 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_CortetsuMediaCard.qml` | harness/test | tests | 155 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/components/tst_CortetsuMeter.qml` | harness/test | tests | 66 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_FactWidth.qml` | harness/test | tests | 26 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_IconParity.qml` | harness/test | tests | 160 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_InteractionShapes.qml` | harness/test | tests | 70 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_MotionTokens.qml` | harness/test | tests | 137 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_PremiumSobria.qml` | harness/test | tests | 89 | 0 | - | teclado | - | 0 |
| `tests/qml/components/tst_ProgressBar.qml` | harness/test | tests | 58 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_SchemeContrast.qml` | harness/test | tests | 69 | 0 | - | - | - | 0 |
| `tests/qml/components/tst_Slider.qml` | harness/test | tests | 112 | 0 | - | teclado | - | 0 |
| `tests/qml/components/tst_SpectrumLifecycle.qml` | harness/test | tests | 23 | 0 | CortetsuSpectrum | - | deshabilitado | 0 |
| `tests/qml/components/tst_StateLayer.qml` | harness/test | tests | 60 | 0 | - | ratón | deshabilitado | 0 |
| `tests/qml/components/tst_StateMessage.qml` | harness/test | tests | 89 | 0 | - | teclado | vacío/error | 0 |
| `tests/qml/focus/tst_DisabledControlFocus.qml` | harness/test | tests | 104 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/focus/tst_FocusKeeper.qml` | harness/test | tests | 181 | 0 | - | teclado | vacío/error, deshabilitado | 0 |
| `tests/qml/focus/tst_TabBarFocus.qml` | harness/test | tests | 47 | 0 | - | teclado | - | 0 |
| `tests/qml/hardware/tst_GpuUsers.qml` | harness/test | tests | 46 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_HardwareHealth.qml` | harness/test | tests | 219 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_HardwareNavigation.qml` | harness/test | tests | 42 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_HealthBanner.qml` | harness/test | tests | 334 | 0 | - | teclado | - | 0 |
| `tests/qml/hardware/tst_NavBlock.qml` | harness/test | tests | 78 | 0 | - | teclado | - | 0 |
| `tests/qml/hardware/tst_OmenFullscreen.qml` | harness/test | tests | 42 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_Ports.qml` | harness/test | tests | 107 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_PortsPanel.qml` | harness/test | tests | 194 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/hardware/tst_ProcessIcon.qml` | harness/test | tests | 127 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_ProcessSignal.qml` | harness/test | tests | 26 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_ProfileChoice.qml` | harness/test | tests | 54 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/hardware/tst_ServiceState.qml` | harness/test | tests | 23 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/hardware/tst_SystemInfo.qml` | harness/test | tests | 38 | 0 | - | - | - | 0 |
| `tests/qml/hardware/tst_Volumes.qml` | harness/test | tests | 90 | 0 | - | - | - | 0 |
| `tests/qml/hypr/tst_CortetsuHyprActions.qml` | harness/test | tests | 128 | 0 | - | - | - | 0 |
| `tests/qml/hypr/tst_CortetsuHyprEventPolicy.qml` | harness/test | tests | 110 | 0 | - | - | - | 0 |
| `tests/qml/hypr/tst_CortetsuToplevels.qml` | harness/test | tests | 152 | 0 | - | - | - | 0 |
| `tests/qml/keyboards/tst_CaptureFlow.qml` | harness/test | tests | 149 | 0 | - | - | - | 0 |
| `tests/qml/keyboards/tst_KeyCapture.qml` | harness/test | tests | 58 | 0 | - | - | - | 0 |
| `tests/qml/keyboards/tst_Model.qml` | harness/test | tests | 103 | 0 | - | - | - | 0 |
| `tests/qml/launcher/tst_AppSearch.qml` | harness/test | tests | 57 | 0 | - | - | - | 0 |
| `tests/qml/launcher/tst_CalcHistory.qml` | harness/test | tests | 76 | 0 | - | - | - | 0 |
| `tests/qml/launcher/tst_EmojiSearch.qml` | harness/test | tests | 44 | 0 | - | - | - | 0 |
| `tests/qml/launcher/tst_TextCase.qml` | harness/test | tests | 73 | 0 | - | - | - | 0 |
| `tests/qml/policy/tst_AudioProtection.qml` | harness/test | tests | 25 | 0 | - | - | - | 0 |
| `tests/qml/policy/tst_BatteryPolicy.qml` | harness/test | tests | 26 | 0 | - | - | - | 0 |
| `tests/qml/policy/tst_NotificationButtons.qml` | harness/test | tests | 21 | 0 | - | - | - | 0 |
| `tests/qml/policy/tst_NotificationGroups.qml` | harness/test | tests | 63 | 0 | - | - | - | 0 |
| `tests/qml/policy/tst_PolicyModel.qml` | harness/test | tests | 48 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/polkit/tst_PolkitDialog.qml` | harness/test | tests | 179 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/pomodoro/tst_AlarmModel.qml` | harness/test | tests | 78 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/pomodoro/tst_PomodoroModel.qml` | harness/test | tests | 100 | 0 | - | - | - | 0 |
| `tests/qml/prompt/tst_SecretPrompt.qml` | harness/test | tests | 253 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/services/fixture_AlarmService.qml` | harness/test | tests | 89 | 0 | - | - | deshabilitado | 1 |
| `tests/qml/services/fixture_CalendarPomodoroServices.qml` | harness/test | tests | 104 | 0 | CortetsuToaster | - | - | 1 |
| `tests/qml/services/fixture_WeatherRefresh.qml` | harness/test | tests | 170 | 0 | Requests, Weather | - | - | 2 |
| `tests/qml/services/mock_Requests.qml` | harness/test | tests | 28 | 0 | - | - | - | 1 |
| `tests/qml/services/tst_LyricsCache.qml` | harness/test | tests | 48 | 0 | - | - | - | 0 |
| `tests/qml/services/tst_ServiceUse.qml` | harness/test | tests | 106 | 0 | - | - | - | 0 |
| `tests/qml/services/tst_SystemUpgradeModel.qml` | harness/test | tests | 137 | 0 | - | - | - | 0 |
| `tests/qml/services/tst_WindowPrivacy.qml` | harness/test | tests | 33 | 0 | - | - | - | 0 |
| `tests/qml/settings/tst_SettingsConfirmation.qml` | harness/test | tests | 67 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/settings/tst_SettingsNavigation.qml` | harness/test | tests | 95 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_BottomHubAutoHide.qml` | harness/test | tests | 84 | 0 | - | - | deshabilitado | 0 |
| `tests/qml/surfaces/tst_CortetsuShellInspect.qml` | harness/test | tests | 234 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_HoverEdges.qml` | harness/test | tests | 26 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_HoverPreview.qml` | harness/test | tests | 41 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_LayoutAudit.qml` | harness/test | tests | 218 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_MiniFloating.qml` | harness/test | tests | 77 | 0 | - | teclado, ratón | - | 0 |
| `tests/qml/surfaces/tst_MiniMinimal.qml` | harness/test | tests | 97 | 0 | - | teclado, ratón | - | 0 |
| `tests/qml/surfaces/tst_MiniPlacement.qml` | harness/test | tests | 119 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_MiniSlider.qml` | harness/test | tests | 123 | 0 | - | - | - | 0 |
| `tests/qml/surfaces/tst_OsdEscape.qml` | harness/test | tests | 36 | 0 | - | teclado | deshabilitado | 0 |
| `tests/qml/surfaces/tst_OverlayTransitions.qml` | harness/test | tests | 213 | 0 | - | - | - | 1 |
| `tests/qml/surfaces/tst_ScrimHit.qml` | harness/test | tests | 86 | 0 | - | ratón | - | 0 |
| `tests/qml/surfaces/tst_SurfaceRegistry.qml` | harness/test | tests | 382 | 0 | - | - | - | 0 |
| `tests/qml/switcher/tst_SwitcherLogic.qml` | harness/test | tests | 282 | 0 | - | - | - | 0 |
| `tests/qml/themes/tst_ThemeProfiles.qml` | harness/test | tests | 103 | 0 | - | - | - | 0 |
| `tests/qml/wallpaper/fixture_WallpaperDim.qml` | harness/test | tests | 89 | 0 | - | - | - | 1 |
| `tests/qml/wallpaper/fixture_WallpaperRotation.qml` | harness/test | tests | 216 | 0 | - | - | deshabilitado | 1 |
| `tests/qml/wallpaper/tst_WallpaperRotation.qml` | harness/test | tests | 160 | 0 | - | - | deshabilitado | 0 |
| `tests/realm/polkit-preview.qml` | harness/test | tests | 52 | 0 | CortetsuThemes | - | - | 0 |
| `theme/CortetsuDesign.qml` | generated | theme | 192 | 348 | - | - | movimiento | 86 |
| `theme/CortetsuGlass.qml` | owned-first-party | theme | 43 | 3 | - | - | - | 7 |
| `theme/CortetsuIconFont.qml` | owned-first-party | theme | 22 | 3 | - | - | - | 0 |
| `theme/CortetsuIcons.qml` | owned-first-party | theme | 9 | 1 | - | - | - | 0 |
| `utils/Icons.qml` | owned-first-party | utils | 98 | 10 | - | - | - | 8 |
| `utils/Paths.qml` | owned-first-party | utils | 32 | 9 | - | - | - | 6 |
| `utils/Searcher.qml` | owned-first-party | utils | 59 | 3 | - | - | - | 1 |
| `utils/Strings.qml` | owned-first-party | utils | 25 | 3 | - | - | - | 2 |
