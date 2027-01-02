# Settings

## Window and search

The Settings window starts at 800 × 620 points and can shrink to 700 × 520. The native title bar contains the current page name and Back and Forward buttons. The sidebar and detail pane scroll independently below it. The sidebar uses SF Symbols that follow the app’s appearance.

- Press ⌘F to search. Use ↑ and ↓ to move through results, Return to open one, and Esc to clear the search. Search for WordPress, PressShot, or VideoPress to jump to the WordPress section of Cloud.
- Press ⌘[ or ⌘] to go back or forward. The last page is saved. Existing settings links still use the same identifiers.
- `PreferencesTab.groups` controls the reading order of the 16 pages. General, Menu Bar, Shortcuts, and Permissions come first. Open About for the app version.
- `PreferencesWindowController` owns the window size and activation policy. The hosting view uses the available content area. Keep scrollable lists inside those bounds when adding new panes.
- `SettingRow` can show a hint or a visible subtitle. Use a visible subtitle for live status, privacy consequences, and required steps.

## Memory rules for settings views

- Never decode full-resolution bundled art in a settings view or a `static let`: bundled wallpapers are 6016 px (~52 MB decoded). Use `CGImageSourceCreateThumbnailAtIndex` sized to the view (see `QuickAccessSettingsPreviewThumbnail`) held in an `NSCache`.
- Don't use `Image("MenubarIcon")` (3714 px) in chrome; use `MenuBarIconRenderer.shared.bundledGlyphImage()`. `statusImage(for:)` is cached per style and custom-file stamp.
- `NSEvent` monitors in settings views go through `PreferencesDragEndMouseUpMonitor` in a `@StateObject`; `onDisappear` does not fire when `PreferencesWindowController` releases the hosting view, so `deinit` is the guarantee.
- Preview backdrops use `CloudSkyBackdrop` (`CH93Shot/Shared/Components/`): `Resources/Backdrops/cloud-sky.webp` decoded once via ImageIO into one shared ~2.2 MB cropped bitmap. Don't move it into the asset catalog (CoreUI keeps an IOSurface copy).
- No forever-looping animation in settings previews: a looping Capture preview cost ~19% app CPU + ~14% WindowServer (Debug, warm) while visible; one pass + still frame idles at ~0.1%. `CaptureSettingsPreview` plays one pass on appear / setting change, then rests on a still frame.
- Verify with `plans/261206-2310-preferences-memory-retention/measure-prefs-memory.sh` (footprint, IOSurface, `leaks`).

## Storage pattern

- Simple prefs: `@AppStorage(PreferencesKeys.*)` directly in views; keys centralized in `CH93Shot/Features/Preferences/Models/PreferencesKeys.swift`.
- Complex structured prefs: `PreferencesManager.shared` (`PreferencesManager.swift`) behind the `PreferencesProviding` protocol (`PreferencesProviding.swift`) for DI.
- TOML export/import covers most prefs — see [CONFIGURATION.md](CONFIGURATION.md).

## Tabs

### General (`PreferencesGeneralSettingsView.swift`)

- **Startup**: Start at Login (`LoginItemManager` / SMAppService), Play Sounds (`playSounds`), Show Menu Bar Icon (`showMenuBarIcon`).
- **Appearance**: Language row (`PreferencesLanguageSettingRow`), theme picker (`AppearanceModePicker` → `appearanceMode`).
- **Storage**: Save Location (`exportLocation`, via `SandboxFileAccessManager`). Unsandboxed builds (the shipped config) store the path only and drop any `exportLocation.bookmark`; the path is the source of truth. A saved path inside the Trash (`.Trash` / `.Trashes`) is invalid: it is reset to `~/Desktop/CH93Shot` on the next read with a warning toast, and picking a Trash folder is rejected. The `.bookmark` key is only written/trusted when sandboxed.
- **Help**: Restart Onboarding (`OnboardingFlowView.resetOnboarding()` + `.showOnboarding`), Report Issue (opens bug-report page; full bundle flow in [UPDATES.md](UPDATES.md)).

### Menu Bar (`PreferencesMenuBarSettingsView.swift`)

- **Menu Bar Icon**: label-less tile picker for the status item icon — bundled default, built-in SF Symbol alternates (`camera.viewfinder`, `camera.fill`, `scissors`, `photo.on.rectangle`), or a custom PNG. The custom slot is a dashed "+" add tile: click opens an `NSOpenPanel`, or drop a PNG onto it; the file is validated, copied to `Application Support/CH93Shot/MenuBarIcon/custom.png`, alpha-bounds normalized, and rendered as a monochrome template. Replace/Remove controls appear while custom is selected. Backed by `MenuBarIconStyle` + `MenuBarIconRenderer` (`menuBar.iconStyle`).
- A new or reset layout leaves specialty commands under **Add Item**. Saved layouts retain their visibility choices.
- **Menu Items** opens directly from **Customize Menu…**. Drag commands across sections, use the arrow buttons or ⌥↑ and ⌥↓, and toggle **Divider Above** on a selected row. **Sort by Name** puts the current names in one alphabetical list and clears dividers.
- Double-click a row or press ⌘E to rename a command. A blank name or Reset restores its localized title. Delete or **Remove** hides a command without changing its shortcut. **Add Item** restores hidden commands after the selection and also offers **Manage Automations** and **Report a Problem**. The Automations submenu appears when at least one automation is assigned to the menu bar.
- **Reset to Defaults** on Menu Items restores names, order, dividers, and visibility. The separate icon reset restores the standard status icon and enables menu SF Symbols. On macOS 27 and later, **Menu Bar Icon → Show icons in menus** can hide the symbols.

### Capture (`PreferencesCaptureSettingsView.swift`)

Segmented into four panes (`CaptureSettingsPane`): General / Screenshot / Recording / OCR.

- **General pane**:
  - App Windows: Include CH93Shot windows in screenshots (`screenshot.includeOwnApp`) / in recordings (`recording.includeOwnApp`). Either one also makes Quick Access and toasts visible to third-party screen recorders and meeting shares. Capture chrome (selection overlay, HUDs, recording toolbar) is always visible to recorders and never in CH93Shot screenshots, independent of these prefs.
  - Desktop: Hide Desktop Icons (`hideDesktopIcons`), Hide Desktop Widgets (`hideDesktopWidgets`).
  - Overlay: Show Selection Area Overlay (`screenshot.showSelectionAreaOverlay`) — in live passthrough sessions the dim appears from capture start when this is on (already-visible hover UI stays alive but looks dimmed until the drag cutout).
  - Magnifier: Show Magnifier by Default (`screenshot.showMagnifierByDefault`), Reverse Magnifier Zoom Direction (`screenshot.reverseMagnifierZoomDirection`), Show Color Picker Panel (`screenshot.showMagnifierColorPanel`, default on; independent of Show Magnifier by Default, so it also applies to a magnifier opened with ⌘+scroll), Magnifier Size (`screenshot.magnifierSize`: `small` / `medium` / `large`, default `medium`).
  - Output Naming: screenshot/recording file-name templates (`screenshot.fileNameTemplate`, `recording.fileNameTemplate`) with token list + live preview + reset.
  - After Capture: action matrix + **Ask Where to Save** row (see below) + Auto-Crop Subject (`backgroundCutout.autoCropEnabled`).
- **Screenshot pane**:
  - Format: Show Cursor (`screenshot.showCursor`), Freeze Area (`screenshot.freezeArea`), Hover Passthrough (`screenshot.livePassthrough`, requires Accessibility), Image Format (`screenshot.format`, `ImageFormatOption`: PNG / JPEG / WebP / HEIC / AVIF; WebP shows a warning, JPEG a cutout note; a format this Mac cannot encode, usually AVIF on older macOS, is listed as "not supported on this Mac" and disabled, and a stored unsupported value shows a note that captures save as PNG), Clipboard Content (`clipboard.imageContent`, `ClipboardImageContentOption`: Image and file (default) / Image only).
  - Preset: default annotate canvas preset (`PreferencesScreenshotDefaultPresetPicker`).
  - Scrolling Capture: Show Session Hints (`scrollingCapture.showHints`) + info note.
- **Recording pane**:
  - Format: MOV / MP4 (`recording.format`).
  - Quality: Frame Rate 30/60 (`recording.fps`), Quality (`recording.quality`, `VideoQuality`), Max Resolution (`recording.maxResolution`, `RecordingMaxResolution`, default `auto`).
  - Behavior: Show Cursor (`recording.showCursor`), Dim Non-Selected Area (`recording.dimNonSelectedArea`, default on — darkens everything outside the recording region during recording; turn off to keep other windows fully visible/usable while recording), Remember Last Area (`recording.rememberLastArea`).
  - Controls: Hover Bar Visible (`recording.hoverBarVisible`), Show Time on Menu Bar (`recording.showTimeOnMenuBar`).
  - Mouse Highlight: size 30–100, animation 0.3–2.0 s, ripple count 1–5, color (archived `NSColor` in `recording.mouseHighlight.color`), opacity 0.2–1.0; reset-to-default.
  - Keystroke Overlay: font size 12–32, position (`KeystrokeOverlayPosition`), display duration 0.5–5.0 s; reset-to-default.
  - Audio: System Audio (`recording.captureAudio`), Microphone (`recording.captureMicrophone`, runs `AVCaptureDevice` authorization flow with System Settings fallback), Mic Input device picker (`recording.microphoneDeviceID`).
- **OCR pane**:
  - OCR Model: active recognition provider (`PreferencesOCRModelListView` + `Models/PreferencesOCRModelListViewModel`; selection persisted in `ocr.selectedModel` as `builtin` | `custom:<uuid>`).
    - Built-in OCR is Apple Vision (default, always available).
    - Add Custom Model opens `PreferencesCustomOCRModelSheet` (name, base URL, model identifier, optional prompt, optional API key stored in the macOS Keychain — service `com.coreyhall.ch93shot.ocr`; Test Connection; edit/rename/test/remove; metadata JSON in `ocr.customModels`).
    - A removed or unavailable custom endpoint falls back to Built-in OCR (`OCRModelResolver`). Legacy downloadable selections are treated as Built-in OCR.
  - Notifications: OCR Notifications (`ocr.successNotificationEnabled`, default on — posts a native macOS notification with a preview of the recognized text; falls back to an in-app toast when notifications are unavailable). When the toggle is on, an inline row surfaces the macOS-level permission only when it would block delivery: `notDetermined` shows an "Allow" button that triggers the system prompt in place, `denied` shows an orange hint plus "Open Settings". A granted (or unavailable) state renders nothing, so a healthy setup stays uncluttered. The row refreshes on `NSApplication.didBecomeActiveNotification`, so returning from System Settings updates it.
  - Text Actions: Link Detection (`ocr.linkDetectionEnabled`).
  - Snip to Translate settings moved to their own **Translate** tab (see below).

### Annotate (`PreferencesAnnotateSettingsView.swift`)

- Behavior section only:
  - Sync Tool Defaults / quick-properties sync (`annotate.quickPropertiesSyncEnabled`, default on).
  - Combine Save-as-Edit (`annotate.combineSaveAsEdit`, default on).
  - Expand Canvas Automatically (`annotate.autoExpandCanvasEnabled`, default on; config `[annotate] auto_expand_canvas`): drawing, moving or resizing an annotation past the image/crop edge grows the canvas (transparent area, exported); open editors follow the toggle live. Not used by Capture Markup.
  - Crop Snap to Edges (`annotate.cropSnapToEdgesEnabled`, default on; also togglable from the crop toolbar; ⌘ held during a drag temporarily bypasses).
  - Snap Highlight to Text (`annotate.highlighterTextSnappingEnabled`, default on; also togglable from the highlighter quick-properties bar; aligns highlighter drags to detected text lines, ⌘ held during a drag temporarily bypasses).
  - Auto-Select Text on Images (`annotate.autoSelectTextEnabled`, default on; config `[annotate] auto_select_text`): runs debounced `.utility`-QoS background Vision OCR so base-image text can be selected and copied directly with the Selection tool in Annotate and Inline Area Annotate (`⇧⌘7`); when off, the toolbar `text.viewfinder` button still runs interactive OCR on demand.
  - Clipboard image open behavior (`annotate.clipboardImageOpenBehavior`): `ask` (default) / `loadAutomatically` / `doNothing` (`AnnotateClipboardImageBehavior`).
  - Close After Drag (`annotate.closeAfterDrag`, default on).
  - Bring Forward After Drag (`annotate.bringForwardAfterDrag`, default off; disabled when Close After Drag is on).

### Translate

Translate (`PreferencesTab.translate`, `TranslateSettingsView` in `PreferencesTranslateSettingsView.swift`; deep link `ch93shot://settings/translate`, aliases `translation`, `translations`). Hero, then Language and Translation engine sections, then the Auto Translate note. Translation errors' Open Settings (Snip to Translate card, Annotate Auto Translate) land here. Translate to (`translate.targetLanguage`, empty = "Ask on first use") and Translation engine (`translate.selectedEngine`: `builtin` = Apple Translation, `cli:<kind>` = an agent CLI from Settings › AI, or `custom:<uuid>` = a custom endpoint from the OCR Model list), shown as a gallery of Liquid Glass tiles grouped On this Mac / Agent CLIs / Custom endpoints (CLI tiles show version · model, dimmed when not installed). On macOS 13/14 the Apple tile reads "Needs macOS 15" and a hint explains how to translate with a custom endpoint; choosing an endpoint shows that text is sent to it. A CLI tile's gear opens a glass detail card under the CLI row: path/version, **AI Settings…**, Translation model (`translate.cli.<kind>.model`; "Same as AI settings (…)" = empty, catalog models, Custom…) with a "Translation only" badge when overridden, privacy note, and **Try It** (translates a sample sentence into the target language and shows the reply time). Exported/imported under `[capture.translate]` (`target_language`, `selected_engine`). Tiles: resting = faint glass + hairline; selected = denser glass (`liquidGlassChrome` active), top-left specular rim with a faint accent hairline and a small accent check seal (no accent fill, no shadow). CLI settings open from the tile's gear, under the CLI row. Custom endpoints group links to Capture › OCR (**Manage Endpoints…**, dashed Add tile when empty).

### Ask AI (`PreferencesAISettingsView.swift`)

Ask AI is optional. The provider setting applies to Annotate and Video Editor. Automatic uses Apple Intelligence when available and has no external fallback. For another provider, review what the app will send before you allow it. Disabling images still allows text and layout information. Search for a command-line tool to open its settings. See [AI and consent](AI.md) for provider details. The deep link remains `ch93shot://settings/ai`.

### Quick Access (`PreferencesQuickAccessSettingsView.swift`)

- **Actions**: `QuickAccessActionCustomizationView` — action enable/order/slot assignment with live preview card (`PreferencesQuickAccessPreviewCard`); keys `quickAccess.actions.*`, `quickAccess.swipe.action.*`.
- **Pinned Image**: clickable tiles — selecting `Resize window with image` (default `fixedViewport` alternative `windowFollowsImage`) directly on the animated side-by-side preview applies the mode to pinned windows; key `quickAccess.pin.zoom.mode`.
- **Position**: screen edge left/right (`floatingScreenshot.position`).
- **Appearance**: overlay size slider 0.75–1.5 (`floatingScreenshot.overlayScale`).
- **Behaviors**: floating overlay enable (`floatingScreenshot.enabled`), Auto-Close toggle + 3–30 s slider (default 10, `floatingScreenshot.autoDismiss*`) + Pause on Hover, Hide Card When Window Open (`quickAccess.hideCardWhenWindowOpen`), Animation Style (`quickAccess.animationStyle`), Sound Effects (`quickAccess.playSounds`), Drag & Drop (`floatingScreenshot.dragDropEnabled`), Open in Finder After Saving (`quickAccess.openInFinderAfterSave`), Two-Finger Swipe to Dismiss + sensitivity 0.5–3.0 (`floatingScreenshot.twoFingerSwipe*`), Swipe Toward Edge to Collapse (`quickAccess.swipeTowardEdgeCollapses`, default off; see [QUICK_ACCESS.md](QUICK_ACCESS.md#collapse-to-edge-591)).
- **Trackpad Swipe Mode**: mode picker (`quickAccess.trackpad.swipe.mode`) + swipe-action hints; visible when swipe-to-dismiss is on.

### History (`PreferencesHistorySettingsView.swift`)

- **Floating Panel**: enable (`history.floating.enabled`), Panel Position (`history.floating.position`).
- **Display**: Default Filter (all/screenshots/videos/gifs), Background Style (`history.backgroundStyle`, thumbnail picker), Panel Size scale slider (`history.floating.scale`), Max Items 3–20 (`history.floating.maxDisplayedItems`).
- **Retention**: Retention Days 0–90, 0 = keep forever (`history.retentionDays`), Max Count 0–1000, 0 = unlimited (`history.maxCount`).
- **Storage**: capture storage size + Open Capture Storage (`CaptureStorageManager`), Clear History with confirmation (`HistoryWindowController.deleteRecords`).
- Master history enable (`history.enabled`) seeded on; see [APP_LIFECYCLE.md](APP_LIFECYCLE.md) for seeded defaults.

### Shortcuts (`PreferencesShortcutsSettingsView.swift`)

- Master toggle (`shortcutsEnabled`).
- Grouped recorders with per-shortcut enable toggles and per-section Reset: Capture, Recording, Tools, History, Quick Access, Quick Access Card Actions, Annotate Actions, Annotate Tool Keys, Annotate Reference (read-only), Video Editor Actions (Ask AI, ⌘K); Reset to Defaults (all).
- Quick Access Card Actions (`PreferencesQuickAccessActionShortcutsSection.swift`): master toggle plus one recorder per card action, active only while a card is hovered.
- System-conflict guidance via `SystemScreenshotShortcutManager`.
- Full mechanics and default bindings: [SHORTCUTS.md](SHORTCUTS.md).

### Automations (`Features/Automations/Settings/PreferencesAutomationsSettingsView.swift`)

- List of automations (`AutomationStore`): shortcut recorder with enable toggle, summary, cloud warning, ⋯ menu (edit, duplicate, delete), drag reorder.
- **New Automation** sheet (`AutomationEditorSheet`): name, capture mode, save to export folder, shortcut, step checklist, link format. **Restore Built-in Automations** re-adds deleted presets. Cap 20.
- Details: [AUTOMATIONS.md](AUTOMATIONS.md).

### Permissions (`PreferencesPermissionsSettingsView.swift`)

- Rows with status labels + System Settings deep links:
  - Screen Recording → `Privacy_ScreenCapture`
  - Save Folder → `Privacy_FilesAndFolders`
  - Microphone → `Privacy_Microphone`
  - Camera → `Privacy_Camera`
  - Accessibility → `Privacy_Accessibility`
- Choose **Grant Access** to request microphone or camera access for the first time. Once macOS has a decision, **Open Settings** takes you to the corresponding privacy pane.
- Shows `grantedButUnavailableDueToAppIdentity` when `AppIdentityManager` reports issues (see [APP_LIFECYCLE.md](APP_LIFECYCLE.md)).

### Cloud (`PreferencesCloudSettingsView.swift`)

Provider configuration, credentials, expiration, usage stats, and the Cloud Uploads window. Summary only here — full reference in [CLOUD.md](CLOUD.md).

### Command Line (`PreferencesCommandLineSettingsView.swift`)

Command Line (deep link `ch93shot://settings/command-line`, alias `cli`). Command line access toggle (`cliEnabled`, default on — `CLIServer` starts/stops as it changes); `ch93shot` command install/uninstall at `/usr/local/bin/ch93shot` (Debug builds: `/usr/local/bin/ch93shot-debug`) via `CLIToolInstaller` (shows Homebrew-managed and other-copy links, refuses DMG/AppTranslocation launches); Allowed apps list from `CLIAuthorizationStore` (`cliApprovedCallers`, JSON in UserDefaults, never exported) with per-app Remove and Remove All — see [CLI.md](CLI.md).

### Advanced (`PreferencesAdvancedSettingsView.swift`)

- **Backup**: TOML Import / Export / Restore Defaults (`CH93ShotConfiguration*` services).
- **Configuration File**: grant access to `~/.config/ch93shot`, Sync Now, Open Config, status/issues — see [CONFIGURATION.md](CONFIGURATION.md).
- **Integration**: URL Scheme toggle (`urlSchemeEnabled`).
- **Diagnostics**: enable toggle (`diagnostics.enabled`), retention days (`diagnostics.retentionDays`, default 3, range 1–30 via `LogCleanupScheduler`), Open Folder (`~/Library/Logs/CH93Shot`) — see [UPDATES.md](UPDATES.md).

### About (`PreferencesAboutSettingsView.swift`)

The About pane shows the app icon, name, version, build, credits, project repository, and issue tracker.

## After-capture matrix

```mermaid
flowchart LR
    A["Capture completes"] --> B{"Default after-capture automation<br/>(per CaptureType)"}
    B --> E["save → export location"]
    B --> G["askSaveLocation → temp + Save panel"]
    B --> C["showQuickAccess → Quick Access card"]
    B --> D["copyFile → clipboard"]
    B --> F["openAnnotate → editor (screenshot only)"]
    B --> H["pin → float on screen (screenshot only)"]
    B --> I["openVideoEditor → edit recording"]
    B --> J["optional upload → copy link"]
```

- `AfterCaptureAction` (6 cases) × `CaptureType` (2: screenshot, recording) — defined in `PreferencesManager.swift`.
- Defaults: `showQuickAccess`, `copyFile`, `save` = on for both types; `openAnnotate`, `pin`, and `openVideoEditor` are opt-in.
- Stored as the two default after-capture automations (`AutomationStore`, `automations.systemDefaults`) and mirrored as JSON `[String: [String: Bool]]` under UserDefaults key `afterCaptureActions`; load failures fall back to seeded defaults.
- **Ask Where to Save** (`PreferencesAfterCaptureAskSaveLocationRow.swift`, icon `folder.badge.questionmark`, default off for both types): rendered directly below **Save** in `PreferencesAfterCaptureMatrixView.swift` and indexed in `PreferencesSearchIndex` (`save as`, `folder`, `name`, `rename`, `location`). Backed by `AutomationStore.shared.isAskSaveLocationEnabled(for:)` / `setAskSaveLocation(_:for:)` (`AutomationCaptureSpec.askSaveLocation`), not a new `AfterCaptureAction` case. Stays editable when a capture type has a custom default pipeline (same as Save).
- **Save vs Ask confirmation** (`PreferencesAfterCaptureSaveConflict.swift`): Save and Ask Where to Save are mutually exclusive per capture type. Turning one on while the other is on shows a confirmation alert ("Turn Off Save for Screenshot/Recording?" or "Turn Off Ask Where to Save for Screenshot/Recording?"); confirming switches the other off, cancelling leaves both unchanged. Turning either off shows no alert and never turns the other on.
- Edited via `PreferencesAfterCaptureMatrixView.swift` (Capture → General pane).
- **Upload & Copy Link** needs a configured provider and explicit confirmation. Edit custom workflows in Automations. See [CLOUD.md](CLOUD.md).

## Related docs

- [SHORTCUTS.md](SHORTCUTS.md) — shortcut mechanics, defaults, conflicts
- [CLOUD.md](CLOUD.md) — Cloud tab + uploads window
- [UPDATES.md](UPDATES.md) — manual updates, diagnostics, problem reporting
- [APP_LIFECYCLE.md](APP_LIFECYCLE.md) — seeded defaults, activation policy, onboarding
- [CONFIGURATION.md](CONFIGURATION.md) — TOML backup/sync of these prefs
- [QUICK_ACCESS.md](QUICK_ACCESS.md) — overlay behavior details
- [HISTORY.md](HISTORY.md) — retention and storage internals
