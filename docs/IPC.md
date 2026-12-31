# IPC del shell

Generado por `scripts/verification/ipc-inventory.py` a partir de los
`IpcHandler` del QML. No editar a mano: regenerar tras cambiar un destino.

Uso: `cortetsu shell ipc <destino> <función> [argumentos]`. Una función
llamada `show` exige `call --` (ver la memoria del proyecto). `qs ipc call`
sale con 0 aunque el destino no exista: comprobar la salida.

Destinos: 39. Un destino definido en varios archivos aparece una
vez por archivo; si dos están activos a la vez, la llamada llega a uno solo.

## `bottomHub`

- `cortetsu/modules/HubIpc.qml`
  - `toggle(): void`
  - `show(): void`
  - `hide(): void`
  - `isShown(): bool`
  - `trayIcons(): string`
  - `setAnchor(monitor: string, id: string): void`
  - `setOffset(monitor: string, px: int): void`
  - `notificationsButton(): string`
  - `batteryButton(): string`
  - `trayButton(): string`
  - `apps(): string`
  - `appButton(key: string): string`
  - `inspect(): string`
  - `launcher(): void`
  - `anchor(monitor: string, id: string): bool`
  - `clearAnchor(monitor: string): void`
  - `editMode(monitor: string): bool`
  - `editTarget(id: string): bool`
  - `editSave(): bool`
  - `editCancel(): void`
  - `editState(): string`
  - `anchors(): string`
  - `notifications(): void`
  - `quickSettings(): void`
  - `control(mode: string): bool`
  - `closeControl(): void`
  - `detachedControl(mode: string): bool`

## `brightness`

- `cortetsu/services/Brightness.qml`
  - `get(): real`
  - `getFor(query: string): real`
  - `status(): string`
  - `set(value: string): string`
  - `setFor(query: string, value: string): string`

## `calendar`

- `cortetsu/modules/CalendarController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `center`

- `cortetsu/modules/CenterController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `centerPage`

- `cortetsu/modules/CenterController.qml`
  - `show(place: string): void`
  - `current(): string`

## `cheatsheet`

- `cortetsu/modules/CheatsheetController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `claude`

- `cortetsu/modules/ClaudeController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `clipboard`

- `cortetsu/modules/ClipboardController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `config`

- `cortetsu/modules/CortetsuConfig.qml`
  - `reload(): bool`

## `contexts`

- `cortetsu/services/CortetsuContexts.qml`
  - `list(): string`
  - `active(): string`
  - `activate(id: string): bool`
  - `deactivate(): void`
  - `toggle(id: string): void`

## `cortetsu-notifications`

- `cortetsu/modules/CortetsuNotifications.qml`
  - `clear(): void`
  - `dismiss(id: string): void`
  - `setDnd(enabled: bool): void`
  - `toggleDnd(): void`
  - `isDndEnabled(): bool`
  - `count(): int`

## `cortetsu-shell`

- `cortetsu/modules/ShellLifecycle.qml`
  - `reload(): void`
  - `inspect(): string`
  - `layoutAudit(): string`

## `cortetsu-v2-bridge`

- `cortetsu/modules/CortetsuPolicyBridge.qml`
  - `inspect(): string`
  - `refresh(): void`

## `cortetsu-wallpaper`

- `cortetsu/modules/CortetsuWallpapers.qml`
  - `get(): string`
  - `set(path: string): void`
  - `list(): string`
  - `random(): void`
  - `dim(percent: int): void`
  - `dimStep(): int`

## `customDock`

- `cortetsu/modules/HubIpc.qml`
  - `toggle(): void`
  - `show(): void`
  - `hide(): void`
  - `isShown(): bool`
  - `launcher(): void`
  - `emoji(): void`

## `desktopWidgets`

- `cortetsu/modules/DesktopWidgetsController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `display`

- `cortetsu/modules/DisplayController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `drawers`

- `cortetsu/modules/Shortcuts.qml`
  - `toggle(drawer: string): void`
  - `open(drawer: string): void`
  - `list(): string`
  - `launcherScreens(): string`
  - `settingsPage(page: string): void`
  - `isOpen(drawer: string): string`

## `filechooser`

- `cortetsu/modules/FileChooserHost.qml`
  - `ping(): string`
  - `request(socketPath: string, token: string): void`

## `gameMode`

- `cortetsu/services/GameMode.qml`
  - `isEnabled(): bool`
  - `status(): string`
  - `changed(): string`
  - `toggle(): void`
  - `enable(): void`
  - `disable(): void`
  - `recover(): void`

## `hardware`

- `cortetsu/modules/HardwareController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `hardwarePage`

- `cortetsu/modules/HardwareController.qml`
  - `show(target: string): void`
  - `current(): int`

## `keepAwake`

- `cortetsu/modules/CortetsuIdleInhibitor.qml`
  - `toggle(): bool`
  - `enable(): void`
  - `disable(): void`
  - `isEnabled(): bool`

## `keyboards`

- `cortetsu/modules/KeyboardsController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`

## `lock`

- `cortetsu/modules/lock/Lock.qml`
  - `lock(): void`
  - `isLocked(): bool`

## `lyrics`

- `cortetsu/services/Lyrics.qml`
  - `status(): string`

## `miniOsd`

- `cortetsu/modules/MiniOsdController.qml`
  - `preview(kind: string): string`
  - `isShown(): bool`
  - `placement(): string`
  - `setPosition(position: string): string`

## `mpris`

- `cortetsu/services/Players.qml`
  - `getActive(prop: string): string`
  - `list(): string`
  - `play(): void`
  - `pause(): void`
  - `playPause(): void`
  - `previous(): void`
  - `next(): void`
  - `stop(): void`

## `notifs`

- `cortetsu/services/Notifs.qml`
  - `clear(): void`
  - `inspect(): string`
  - `isDndEnabled(): bool`
  - `toggleDnd(): void`
  - `enableDnd(): void`
  - `disableDnd(): void`

## `orbital`

- `cortetsu/services/Orbital.qml`
  - `state(monitor: string): string`
  - `copy(source: string, monitor: string): bool`
  - `stop(monitor: string): bool`
  - `replay(monitor: string, pauseOnBattery: bool): bool`

## `overview`

- `cortetsu/modules/OverviewController.qml`
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `inspect(): string`
  - `isOpen(): bool`

## `picker`

- `cortetsu/modules/areapicker/AreaPicker.qml`
  - `open(): void`
  - `openFreeze(): void`
  - `openClip(): void`
  - `openFreezeClip(): void`
  - `record(): void`

## `scenes`

- `cortetsu/services/DesktopScenes.qml`
  - `list(): string`
  - `preview(id: string): bool`
  - `confirm(): bool`
  - `cancel(): void`
  - `undo(): bool`
  - `result(): string`

## `screenshare`

- `cortetsu/modules/screenshare/ScreenShare.qml`
  - `request(socketPath: string, token: string): void`

## `secretprompt`

- `cortetsu/modules/SecretPromptHost.qml`
  - `ping(): string`
  - `request(socketPath: string, token: string): void`

## `switcher`

- `cortetsu/modules/SwitcherController.qml`
  - `next(): void`
  - `prev(): void`
  - `commit(): void`
  - `cancel(): void`
  - `isOpen(): bool`
  - `inspect(): string`

## `toaster`

- `cortetsu/modules/Shortcuts.qml`
  - `info(title: string, message: string, icon: string): void`
  - `error(title: string, message: string): void`
  - `list(): string`

## `variants`

- `cortetsu/modules/VariantsController.qml`
  - `list(): string`
  - `get(component: string): string`
  - `set(component: string, variant: string): string`

## `wallpapermanager`

- `cortetsu/modules/WallpaperController.qml` (vía `cortetsu/modules/RetainedSurfaceController.qml`)
  - `toggle(): void`
  - `open(): void`
  - `close(): void`
  - `isOpen(): bool`
  - `pin(): bool`
