# App Lifecycle

How CH93Shot launches, runs onboarding, lives in the menu bar, and shuts down. Covers `CH93Shot/App/`, splash/onboarding, app identity, theme, data migrations, and the entitlements/Info.plist contract.

Current as of HEAD (`v2.3.2`, build 255.2, macOS 13.0+ deployment target).

## Platform shape

- Menu-bar-only app: `INFOPLIST_KEY_LSUIElement = YES` (build setting in `CH93Shot.xcodeproj/project.pbxproj`), no Dock icon by default.
- `@main` entry: `CH93ShotApp` in `CH93Shot/App/CH93ShotApp.swift` — declares only a `Settings` scene hosting `PreferencesView`, tinted by `ThemeManager.shared.systemAppearance`. All other windows are AppKit-driven.
- `CH93ShotApp.init()` calls `AppIdentityManager.shared.refresh()` before anything else.
- Bundle IDs: `com.coreyhall.ch93shot` (release), `com.coreyhall.ch93shot.debug` (debug) — see `AppBundleIdentity` in `CH93Shot/Services/AppIdentity/AppIdentityManager.swift`.
- Not sandboxed: `ENABLE_APP_SANDBOX = NO` and `CH93Shot/CH93Shot.entitlements` contains no `com.apple.security.app-sandbox` key. Hardened runtime is enabled. The declared entitlements still matter for specific subsystems (see below).

## Launch sequence

```mermaid
flowchart TD
    A["CH93ShotApp @main<br/>(LSUIElement, Settings scene only)"] --> B["AppDelegate.applicationWillFinishLaunching<br/>register AppleEvent kAEGetURL handler"]
    B --> C["applicationDidFinishLaunching"]
    C --> D{"AppLaunchPolicy<br/>shouldStartInteractiveApplication?"}
    D -- "XCTest && !CH93SHOT_ALLOW_INTERACTIVE_XCTEST_HOST=1" --> X[return, no UI]
    D -- "headless (0 screens)" --> X
    D -- pass --> E["AppIdentityManager.refresh()"]
    E --> F{"SandboxOffDataMigrationService.runIfNeeded()"}
    F -- "error" --> F1["modal: Try Again / Start Fresh… / Quit"]
    F1 --> F
    F -- ok --> G{"DatabaseManager.prepare()"}
    G -- "failure" --> G1["modal: Try Repair / Reset Database… / Quit<br/>reset archives to DatabaseRecovery-&lt;timestamp&gt;"]
    G1 --> G
    G -- ok --> H["TempCaptureManager.cleanupOrphanedFiles()"]
    H --> I["AppCoordinator(environment: .live())<br/>applicationDidFinishLaunching"]
    I --> J["flushPendingDeepLinks() + flushPendingOpenFileURLs()"]
```

- `AppLaunchPolicy` (`CH93Shot/App/CH93ShotApp.swift`): skips interactive startup under XCTest unless `CH93SHOT_ALLOW_INTERACTIVE_XCTEST_HOST=1`, and in headless sessions (`NSScreen.screens.count == 0`).
- Sandbox-off migration failure loops a critical modal: **Try Again** (retry), **Start Fresh…** (confirm, then `skipMigration()`; old sandbox data is left untouched), **Quit CH93Shot**.
- Database failure loops: **Try Repair** (`DatabaseManager.attemptRepair()`), **Reset Database…** (moves files into `DatabaseRecovery-<timestamp>` then `retryInitialization()`), **Quit CH93Shot**.
- AppleEvents arriving before the coordinator exists are queued in `pendingDeepLinkURLs` and flushed after launch; same for cold-launch "Open With" file URLs (`pendingOpenFileURLs`).
- `applicationShouldHandleReopen`: when the menu bar icon is hidden (`showMenuBarIcon == false`) and no windows are visible, opens Preferences (General tab) and suppresses default reopen.
- `application(_:open:)`: file URLs routed to `AnnotateManager.shared.openAnnotation(url:)` (Finder "Open With" / Dock drop); non-file URLs ignored here (deep links flow through the AppleEvent handler).
- `applicationWillTerminate`: removes the AppleEvent handler, forwards to `AppCoordinator.applicationWillTerminate()`.

## AppCoordinator duties

`CH93Shot/App/AppCoordinator.swift` — `init(environment:)` wires `AutomationLauncher.shared.captureStarter = environment.screenCaptureViewModel` (the capture seam every automation trigger launches through). `applicationDidFinishLaunching()` performs, in order:

1. `AppIdentityManager.shared.refresh()`.
2. `CrashSentinel.shared.checkAndReset()` → `didCrash` flag.
3. `DiagnosticLogger.shared.startSession()` + launch log with `previousCrash` context.
4. `LegacyLicenseCleanupService.shared.runIfNeeded()`, then `AutomationServicesProvider.shared.install()` — sets `NSApp.servicesProvider` for Finder's "Run CH93Shot Automation…" service and calls `NSUpdateDynamicServices()` once per `CFBundleVersion` (`automations.servicesRegisteredVersion`); see [AUTOMATIONS.md](AUTOMATIONS.md#triggers).
5. UserDefaults defaults seeding (only when key absent):

   | Key | Seeded value |
   | --- | --- |
   | `diagnostics.retentionDays` | 3 (`LogCleanupScheduler.defaultRetentionDays`) |
   | `urlSchemeEnabled` | `true` |
   | `cliEnabled` | `true` |
   | `history.enabled` | `true` |
   | `history.retentionDays` | 30 |
   | `history.maxCount` | 500 |
   | `history.openOnLaunch` | `false` |
   | `history.floating.enabled` | `true` |
   | `history.floating.position` | `"topCenter"` |
   | `history.floating.maxDisplayedItems` | 10 |

6. TOML configuration: `CH93ShotConfigurationAutoImporter.applyIfNeededOnLaunch()` → `CH93ShotConfigurationSyncCoordinator.start()`; when the auto-import did not apply, `scheduleSync(reason: .appLaunch)`.
7. Schedulers: `LogCleanupScheduler`, `RecordingMetadataCleanupScheduler`, `CaptureHistoryRetentionService` — all `.start()`.
8. `AppStatusBarController.shared.setup(viewModel:updater:didCrash:)` — `didCrash` prompt only when crash detected **and** `DiagnosticLogger.isEnabled`; also pre-allocates the area-selection window pool via `AreaSelectionController.shared.prepareWindowPool()` (targets <150 ms activation).
9. `CLIServer.shared.startIfEnabled()` — starts the `ch93shot` CLI socket when `cliEnabled` is on and keeps following that key via KVO (see [CLI.md](CLI.md)); also sweeps expired headless captures. Right after, a Combine subscription on `AutomationStore.$automations` (debounced 1 s) calls `AutomationIntentSupport.refreshAppShortcuts()` so Shortcuts/Spotlight parameter phrases follow automation names and the external flag.
10. After 0.3 s: `presentStartupExperience(...)` (see Onboarding).
11. `.showOnboarding` notification observer → `SplashWindowController.shared.show(forceOnboarding: true)` ("Restart Onboarding" path).

Termination (`applicationWillTerminate`): `CH93ShotConfigurationSyncCoordinator.flushPendingSync(reason: .appTerminate)`, `CLIServer.shared.shutdown()` (closes and unlinks the socket and stops following `cliEnabled`, so a late defaults write cannot restart it), `CrashSentinel.markTerminated()`, stop `LogCleanupScheduler` / `RecordingMetadataCleanupScheduler` / sync coordinator, remove observers.

Deep links: `handleDeepLink(_:)` constructs `CH93ShotDeepLinkHandler` and dispatches — see [SHORTCUTS.md](SHORTCUTS.md) for the route table.

## Onboarding & splash

Unified flow: `SplashWindowController` (`CH93Shot/Features/Splash/SplashWindow.swift`) hosts `SplashOnboardingRootView` (`CH93Shot/Features/Splash/SplashOnboardingRootView.swift`) in a `SplashWindow` (~85% of visible screen, max 1200×800, min 700×500, transparent titlebar, fades in/out).

State machine (`SplashScreen`): `splash` → `language` → `sponsor` (only when `sponsorPromptSeen` is false) → `permissions` → `configAccess` → `shortcuts` → `diagnostics` → `completion`. Default onboarding steps: `[language, permissions, configAccess, shortcuts, diagnostics, completion]`.

- `hasCompletedOnboarding` = UserDefaults `onboardingCompleted` (`OnboardingFlowView` in `CH93Shot/Features/Onboarding/OnboardingFlowView.swift`).
- Permissions step (`CH93Shot/Features/Onboarding/Components/OnboardingPermissionsView.swift`): screen recording / save folder (both required) then microphone / accessibility / notifications (all optional). Only screen recording and save folder gate the Next button.
  - The notifications row reads `SystemNotificationService.authorizationStatus()`. `notDetermined` shows "Grant Access" and triggers the `UserNotifications` prompt in place — no System Settings trip. `denied` becomes a `.blocked` row ("Turned Off" + "Open Settings") because only the user can reverse a denial. Status re-reads on `NSApplication.didBecomeActiveNotification` along with the other rows.
- `configAccess` step: grant folder access for `~/.config/ch93shot` (holds `config.toml`; see `CH93ShotConfigurationPaths` in `CH93Shot/Services/Configuration/`).
- Shortcuts step: Accept calls `KeyboardShortcutManager.shared.enable()`; Decline just advances.
- Diagnostics step: toggle for `diagnostics.enabled` (default on).
- Completion sets `onboardingCompleted` + `sponsorPromptSeen`.
- Skip logic in `SplashWindowController.showWindow`:
  - `splashSkipped` → skip splash entirely when onboarding done and sponsor seen.
  - `splash.skipOnceAfterOnboardingRelaunch` → one-time skip after a language-change relaunch, then the key is removed.
- Language preview: `OnboardingLocalizationController` (`CH93Shot/Features/Onboarding/Managers/`) re-renders onboarding strings in the selected language without relaunch; on completion `commitLanguageSelection()` persists via `AppLanguageManager` and, when `requiresRelaunchOnCompletion`, calls `relaunchApplication()` after setting the skip-once key.
- Startup gating (`AppCoordinator.presentStartupExperience`): for existing users (`hasCompletedOnboarding`), when TOML auto-import returns `.skippedPermissionRequired` and `configuration.accessOnboardingPrompted` is false, show a one-time configAccess-only step (`showConfigurationAccess()`, steps `[.configAccess]`) instead of the splash. Otherwise `SplashWindowController.show()`, then after 1.5 s remove the legacy `hasSeenSmartElementIntro` key and present any pending `FeatureIntroManager` campaign. When the `ch93shot` CLI launched the app (`--launched-by-cli`, from `CLILaunchArguments`) and onboarding is complete, both the splash and the campaign are skipped; incomplete onboarding still shows, and the CLI reports `onboardingIncomplete`.
- "Restart Onboarding" (Preferences → General → Help): `OnboardingFlowView.resetOnboarding()` clears `onboardingCompleted` / `splashSkipped` / skip-once key, posts `.showOnboarding`.

## Menu bar

`AppStatusBarController` (`CH93Shot/App/AppStatusBarController.swift`) — singleton owning the `NSStatusItem` (variable length, template icon rendered at 18 pt by `MenuBarIconRenderer`).

- Click behavior: button `sendAction(on: [.leftMouseUp, .rightMouseUp])` — both left and right click rebuild and open the same menu (`buildMenu()` runs on every open to refresh state).
- Menu structure (verified in `buildMenu()`):
  - When recording/paused: **Stop Recording (mm:ss)** and **Pause/Resume Recording**, then separator.
  - Captures: Capture Area, Capture Area & Annotate, Application Capture (overlay shortcut), Capture Fullscreen, Capture Active Window, Scrolling Capture (disabled while a session is active), Capture Text (OCR), Capture Smart Element, Object Cutout (macOS 14+ only).
  - Recording: Record Screen, Application Recording (both disabled while recorder active).
  - Automations (capture group): submenu of automations with "Show in menu bar", hidden when none; entries run `AutomationLauncher.launch(invocation: .menuBar)`; ends with Manage Automations… ([AUTOMATIONS.md](AUTOMATIONS.md)).
  - Tools: Open Annotate, Edit Video, Cloud Uploads (enabled only when `CloudManager.shared.isConfigured`), History, Keyboard Shortcuts.
  - Conditional: **Grant Permission** (when screen permission missing), **What's New** (pending `FeatureIntroManager` campaign).
  - Check for Updates, Preferences `⌘,`, Quit `⌘Q`.
  - Configured shortcut key equivalents are attached to menu items via `applyConfiguredShortcut(_:for:using:)`; overlay shortcuts (Application Capture/Recording) render as child-key suffixes (see [SHORTCUTS.md](SHORTCUTS.md)).
- Menu customization (`MenuBarCustomizationStore`, Preferences → Menu Bar): capture/recording/tools items can be hidden and reordered within their group (`menuBar.itemOrder`, `menuBar.hiddenItems`); `buildMenu()` filters via `orderedVisibleItems(for:)`, renders separators only between non-empty groups, and keeps Check for Updates/Preferences/Quit pinned (Check for Updates is hideable). Hidden actions still work via shortcuts and the URL scheme.
- Icon customization (`MenuBarIconRenderer` + `MenuBarIconStyle`, `menuBar.iconStyle`): bundled default (keep the `MenubarIcon` source high-res: the status item draws it at ~21 pt, and a small pre-downsampled asset made the icon visibly blurrier than SF Symbols; the `0.7528` source-occupancy constant is guarded by `MenuBarItemImageTests` occupancy + golden-mask tests), SF Symbol alternates, or custom PNG from `Application Support/CH93Shot/MenuBarIcon/custom.png` (alpha-bounds normalized, template-rendered monochrome). The cached idle image invalidates on style or custom-file change; `MenuBarIconRenderer.statusImage(for:)` is itself memoized per style + custom-file stamp.
- Recording state rendering: while recording, the title shows a monospaced-digit timer (`recorder.formattedDuration`); when paused it is prefixed with `|| `; tooltip mirrors state. `setProcessing(_:)` swaps the icon for an `NSProgressIndicator` spinner (used e.g. during OCR) on Core Animation so it keeps animating.
- Visibility: `showMenuBarIcon` pref toggles the status item (`syncStatusItemVisibility`).
- File drops: `AutomationStatusItemDropTarget` registers the status item's window for `.fileURL` drags (attached on setup and again after 2 s, when the window surely exists) and becomes its delegate only when it has none. Image / video / GIF files highlight the icon; a drop opens the automation picker (`invocation: .menuBarDrop`).
- Preferences activation-policy dance (`presentPreferencesWindow`): elevates `.accessory` → `.regular` so CH93Shot appears in the app menu/Cmd+Tab, triggers the Settings scene (synthesized `⌘,` key equivalent on macOS 14+, `showSettingsWindow:` before), tracks the window (12 retry passes), and reverts to `.accessory` in `windowDidClose` when no other normal windows remain. While recording, the tracked Preferences window is added to the recorder's runtime exclusion list so CH93Shot's own window isn't captured.

Known leftover: `reportProblemAction` (calls `CrashReportService.presentAlert()`) and the stored `didDetectCrash` flag exist, but **no menu item is wired to them** in `buildMenu()` — problem reporting currently lives in Preferences → General → Help and the About support links (GitHub issues). See [UPDATES.md](UPDATES.md).

## App identity

`AppIdentityManager` (`CH93Shot/Services/AppIdentity/AppIdentityManager.swift`) evaluates `AppIdentityHealth` at launch and on refresh:

- `unexpectedBundleIdentifier` — bundle ID ≠ expected (`com.coreyhall.ch93shot` / `.debug`).
- `invalidBundleSignature` — strict `SecStaticCode` validation (release builds only; debug skips since Xcode ad-hoc signing fails `kSecCSStrictValidate`).
- `outsideApplications` + `quarantined` — only flagged together when the app has the quarantine xattr **and** runs outside `/Applications` and `~/Applications`. Quarantine inside Applications folders is intentionally ignored (Homebrew Cask upgrades preserve the xattr; Gatekeeper clears it on first launch — issue #337).

`refresh()` memoizes the result and reuses it while the bundle executable fingerprint (path, modification date, size) is unchanged, because strict validation costs hundreds of milliseconds on the main actor — un-memoized it stalled every capture and ran three times during launch (issue #509). Callers that ask the system a fresh question (Onboarding and Permissions "Check", `ScreenCaptureManager.requestPermission`) pass `refresh(force: true)`; an unreadable fingerprint falls back to revalidating every call.

The Permissions tab reflects unhealthy identity as `grantedButUnavailableDueToAppIdentity`.

## Theme

- `ThemeManager` (`CH93Shot/Services/Appearance/ThemeManager.swift`): `@AppStorage(PreferencesKeys.appearanceMode)` → `AppearanceMode` `.system` / `.light` / `.dark`.
- `nsAppearance`: `nil` (system) / `.aqua` / `.darkAqua` for AppKit windows; `systemAppearance: ColorScheme` published for SwiftUI `.preferredColorScheme`, tracking `AppleInterfaceThemeChangedNotification`.
- `WindowSurfacePalette`: shared window background color provider resolving `NSColor.windowBackgroundColor` dynamically across appearance modes (`.system`, `.light`, `.dark`) and appearances (`.aqua`, `.darkAqua`) so windows maintain native wallpaper tinting and theme consistency.

## Migrations & recovery

- Sandbox-off data migration: `SandboxOffDataMigrationService` (`CH93Shot/Services/Migration/`) — one-time move of App Support items, preferences, and logs out of the old sandbox container for upgrades to unsandboxed builds. Skips when running sandboxed (`APP_SANDBOX_CONTAINER_ID` present) or already done. Completion tracked by marker file `.sandbox-off-migration-completed` and UserDefaults `migration.sandboxOff.completed`. Launch-blocking modal on failure (see flowchart).
- Legacy license cleanup: `LegacyLicenseCleanupService` (`CH93Shot/Services/LegacyLicenseCleanupService.swift`), completion key `legacyLicenseCleanupCompleted`.
- Database recovery: `DatabaseManager` (`CH93Shot/Services/Cloud/DatabaseManager.swift`) prepares `ch93shot.db`; reset archives old files to `DatabaseRecovery-<timestamp>` (capture files on disk and cloud objects are never deleted).
- Legacy key cleanup: `hasSeenSmartElementIntro` removed at launch (replaced by `FeatureIntroManager` campaigns).

## Entitlements & Info.plist

`CH93Shot/CH93Shot.entitlements` (no app-sandbox key — builds are **not** sandboxed):

- `com.apple.security.network.client` — outbound network (cloud uploads, updates, OAuth).
- `com.apple.security.network.server` — local loopback listener for the Google Drive OAuth callback redirect. (The `ch93shot` CLI socket is a Unix domain socket under Application Support and needs no entitlement in this unsandboxed app.)
- `com.apple.security.files.user-selected.read-write` — user-picked files/folders.
- `com.apple.security.device.audio-input` — microphone for recordings.
- `com.apple.security.temporary-exception.shared-preference.read-only` → `com.apple.symbolichotkeys` — system screenshot shortcut conflict detection (see [SHORTCUTS.md](SHORTCUTS.md)).
- `com.apple.security.temporary-exception.mach-lookup.global-name` → `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` / `-spki` — Sparkle installer launcher service (paired with `SUEnableInstallerLauncherService`).

`CH93Shot/Resources/Info.plist`:

- `CFBundleURLTypes`: `ch93shot://` scheme (deep links — see [SHORTCUTS.md](SHORTCUTS.md)).
- `NSServices`: "Run CH93Shot Automation…" (`NSMessage = runAutomationService`, `NSPortName = CH93Shot`, `NSSendFileTypes` `public.image`, `public.movie`, `com.compuserve.gif`) — Finder ▸ Quick Actions / Services. macOS caches Services: test from /Applications; if hidden, enable it in System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services.
- `CFBundleDocumentTypes`: Editor role (rank `Alternate`) for `public.png`, `public.jpeg`, `public.heic`, `public.heif`, `public.tiff`, `com.compuserve.gif`, `org.webmproject.webp`, `public.bmp` — routes "Open With" into the Annotate editor.
- `NSMicrophoneUsageDescription`, `NSScreenCaptureUsageDescription`.
- Sparkle keys: `SUFeedURL`, `SUPublicEDKey`, `SUEnableInstallerLauncherService` — see [UPDATES.md](UPDATES.md).

Security-scoped bookmarks persisted in UserDefaults: `exportLocation.bookmark` (save folder; sandbox only — unsandboxed builds ignore and delete it, since a bookmark follows the folder inode into the Trash), `configuration.fileBookmark` / `configuration.directoryBookmark` (TOML config), `wallpaper.directoryBookmark` / `wallpaper.customBookmarks`.

## Deep link dispatch

AppleEvent `kAEGetURL` → `AppDelegate.handleGetURLEvent` → queued until coordinator ready → `AppCoordinator.handleDeepLink` → `CH93ShotDeepLinkHandler.handle(url)`. Gated by `urlSchemeEnabled` (default `true`); unknown routes are logged and ignored. Full route table: [SHORTCUTS.md](SHORTCUTS.md#url-scheme-automation). `ch93shot://automation/run` additionally needs the automation's external switch ([AUTOMATIONS.md](AUTOMATIONS.md#external-gate)).

Deep links are fire-and-forget and mostly interactive. Agents and scripts that need a file path, JSON, and exit codes use the `ch93shot` command line tool instead ([CLI.md](CLI.md)).

## Unresolved questions

- `reportProblemAction` / `didDetectCrash` in `AppStatusBarController` are stored but never wired into the menu — dead code or pending feature? Currently problem reporting is only reachable via Preferences (see [UPDATES.md](UPDATES.md)).

## Related docs

- [SHORTCUTS.md](SHORTCUTS.md) — hotkeys + `ch93shot://` route table
- [PREFERENCES.md](PREFERENCES.md) — Settings window reference
- [UPDATES.md](UPDATES.md) — Sparkle, diagnostics, crash/problem reporting
- [CONFIGURATION.md](CONFIGURATION.md) — TOML config file, `~/.config/ch93shot` grant
- [STRUCTURE.md](STRUCTURE.md) — project layout
- [CLI.md](CLI.md) — `ch93shot` command line tool, socket server, approval
- [DEVELOPMENT.md](DEVELOPMENT.md) — local development setup
