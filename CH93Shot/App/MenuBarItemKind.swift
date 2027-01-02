//
//  MenuBarItemKind.swift
//  CH93Shot
//
//  Stable identifiers for customizable status bar menu entries.
//

import Foundation

/// Categories for the command picker and the initial layout.
enum MenuBarItemGroup: String, CaseIterable {
  case capture
  case recording
  case tools
  case app
}

/// Identifiers for menu entries the user can hide and/or reorder.
/// Raw values are persisted in UserDefaults and TOML config — never rename.
/// Pinned entries (recording status block, permission prompt, What's New,
/// Preferences, Quit) are intentionally not represented here.
enum MenuBarItemKind: String, CaseIterable {
  // Capture
  case allInOne
  case captureArea
  case captureAreaAnnotate
  case captureApplication
  case captureFullscreen
  case captureActiveWindow
  case scrollingCapture
  case captureOCR
  case captureTranslate
  case captureSmartElement
  case captureObjectCutout
  case captureDelayed
  case captureDelayedFullscreen
  case screenMemory
  /// Submenu of automations marked "Show in menu bar"; hidden when there are none.
  case automations

  // Recording
  case recordScreen
  case recordApplication

  // Tools
  case openAnnotate
  case combineImages
  case pickColor
  case measureScreen
  case editVideo
  case cloudUploads
  case openHistory
  case shortcutList

  case restartOnboarding
  case manageAutomations
  case reportProblem

  static let optionalCommands: Set<Self> = [.manageAutomations, .reportProblem]

  static let defaultHidden: Set<Self> = optionalCommands.union([
    .captureApplication, .captureSmartElement, .captureObjectCutout, .captureDelayedFullscreen,
    .screenMemory, .recordApplication, .restartOnboarding,
  ])

  var group: MenuBarItemGroup {
    switch self {
    case .allInOne, .captureArea, .captureAreaAnnotate, .captureApplication, .captureFullscreen,
         .captureActiveWindow, .scrollingCapture, .captureOCR, .captureTranslate, .captureSmartElement,
         .captureObjectCutout, .captureDelayed, .captureDelayedFullscreen, .screenMemory, .automations:
      return .capture
    case .recordScreen, .recordApplication:
      return .recording
    case .openAnnotate, .combineImages, .pickColor, .measureScreen, .editVideo, .cloudUploads, .openHistory, .shortcutList:
      return .tools
    case .restartOnboarding, .manageAutomations, .reportProblem:
      return .app
    }
  }

  /// Title shown in the settings list. Reuses the same L10n keys as the menu.
  var settingsTitle: String {
    switch self {
    case .allInOne: return L10n.AllInOne.captureTitle
    case .captureArea: return L10n.Actions.captureArea
    case .captureAreaAnnotate: return L10n.Actions.captureAreaAnnotate
    case .captureApplication: return L10n.PreferencesShortcuts.applicationCaptureTitle
    case .captureFullscreen: return L10n.Actions.captureFullscreen
    case .captureActiveWindow: return L10n.Actions.captureActiveWindow
    case .scrollingCapture: return L10n.Actions.scrollingCapture
    case .captureOCR: return L10n.Actions.captureTextOCR
    case .captureTranslate: return L10n.Translate.actionTitle
    case .captureSmartElement: return L10n.Actions.captureSmartElement
    case .captureObjectCutout: return GlobalShortcutKind.objectCutout.displayName
    case .captureDelayed: return L10n.Actions.captureDelayed
    case .captureDelayedFullscreen: return L10n.Actions.captureDelayedFullscreen
    case .screenMemory: return L10n.ScreenMemory.title
    case .automations: return L10n.Automations.menuTitle
    case .recordScreen: return L10n.Menu.recordScreen
    case .recordApplication: return L10n.PreferencesShortcuts.applicationRecordingTitle
    case .openAnnotate: return L10n.Actions.openAnnotate
    case .combineImages: return L10n.Combine.open
    case .pickColor: return L10n.Actions.pickColor
    case .measureScreen: return L10n.Actions.measureScreen
    case .editVideo: return L10n.Menu.editVideo
    case .cloudUploads: return L10n.Actions.cloudUploads
    case .openHistory: return L10n.Actions.openHistory
    case .shortcutList: return L10n.Menu.keyboardShortcuts
    case .restartOnboarding: return L10n.PreferencesGeneral.restartOnboardingTitle
    case .manageAutomations: return L10n.Automations.manageAutomations
    case .reportProblem: return L10n.PreferencesGeneral.reportIssueTitle
    }
  }

  /// SF Symbol matching the icon used by the menu entry.
  var systemImage: String {
    switch self {
    case .allInOne: return "1.circle"
    case .captureArea: return "viewfinder"
    case .captureAreaAnnotate: return "pencil.and.scribble"
    case .captureApplication: return "macwindow.on.rectangle"
    case .captureFullscreen: return "display"
    case .captureActiveWindow: return "macwindow"
    case .scrollingCapture: return "arrow.down"
    case .captureOCR: return "text.viewfinder"
    case .captureTranslate: return "character.bubble"
    case .captureSmartElement: return "dot.viewfinder"
    case .captureObjectCutout: return "person.crop.rectangle"
    case .captureDelayed: return "timer"
    case .captureDelayedFullscreen: return "clock.arrow.2.circlepath"
    case .screenMemory: return "rectangle.stack"
    case .automations: return "bolt"
    case .recordScreen: return "video"
    case .recordApplication: return "square.on.square"
    case .openAnnotate: return "pencil"
    case .combineImages: return "rectangle.3.group"
    case .pickColor: return "eyedropper"
    case .measureScreen: return "ruler"
    case .editVideo: return "film"
    case .cloudUploads: return "icloud.and.arrow.up"
    case .openHistory: return "clock.arrow.circlepath"
    case .shortcutList: return "list.bullet.rectangle"
    case .restartOnboarding: return "arrow.counterclockwise.circle"
    case .manageAutomations: return "gearshape.2"
    case .reportProblem: return "bubble.left.and.bubble.right"
    }
  }

  @MainActor
  var shortcutText: String? {
    let shortcutManager = KeyboardShortcutManager.shared
    guard let kind = shortcutKind,
          shortcutManager.isShortcutEnabled(for: kind),
          let config = shortcutManager.shortcut(for: kind) else { return nil }

    // NSMenu orders modifiers ⌃⌥⇧⌘ with no spacing.
    let parts = config.displayParts
    let modifierOrder = ["⌃", "⌥", "⇧", "⌘", "fn"]
    let modifiers = modifierOrder.filter { parts.contains($0) }
    let keys = parts.filter { !modifierOrder.contains($0) }
    return (modifiers + keys).joined()
  }

  var shortcutKind: GlobalShortcutKind? {
    switch self {
    case .allInOne: return .allInOne
    case .captureArea: return .area
    case .captureAreaAnnotate: return .areaAnnotate
    case .captureFullscreen: return .fullscreen
    case .captureActiveWindow: return .activeWindow
    case .scrollingCapture: return .scrollingCapture
    case .captureOCR: return .ocr
    case .captureTranslate: return .translate
    case .captureSmartElement: return .smartElement
    case .captureObjectCutout: return .objectCutout
    case .captureDelayed: return .delayedCapture
    case .captureDelayedFullscreen: return .delayedFullscreen
    case .recordScreen: return .recording
    case .openAnnotate: return .annotate
    case .pickColor: return .pickColor
    case .measureScreen: return .measureScreen
    case .editVideo: return .videoEditor
    case .cloudUploads: return .cloudUploads
    case .openHistory: return .history
    case .shortcutList: return .shortcutList
    case .screenMemory, .captureApplication, .recordApplication, .combineImages, .automations,
         .restartOnboarding, .manageAutomations, .reportProblem:
      return nil
    }
  }

  /// Default in-group order for customizable items of a group.
  static func defaultOrder(for group: MenuBarItemGroup) -> [MenuBarItemKind] {
    allCases.filter { $0.group == group }
  }
}
