//
//  L10n+CH93ShotProject.swift
//  CH93Shot
//
//  Localized strings for `.ch93shot` Video Editor project packages.
//

import Foundation

extension L10n.VideoEditor {
  // MARK: - .ch93shot Project Package UI

  nonisolated static let projectToolbarSave = L10n.string(
    "video-editor.project-toolbar-save",
    defaultValue: "Save .ch93shot",
    comment: "Toolbar button label for saving the current Video Editor session as a .ch93shot project package"
  )

  nonisolated static let exportEllipsis = L10n.string(
    "video-editor.export-ellipsis",
    defaultValue: "Export…",
    comment: "Bottom bar primary button in a .ch93shot project window: renders a new standalone video (⌘E)"
  )

  nonisolated static let projectToolbarSaved = L10n.string(
    "video-editor.project-toolbar-saved",
    defaultValue: "Saved",
    comment: "Transient toolbar badge shown right after saving a .ch93shot project package"
  )

  nonisolated static let projectToolbarOpen = L10n.string(
    "video-editor.project-toolbar-open",
    defaultValue: "Open .ch93shot",
    comment: "Toolbar pull-down menu button label for opening or saving .ch93shot project packages"
  )

  nonisolated static let projectMenuSave = L10n.string(
    "video-editor.project-menu-save",
    defaultValue: "Save Project (.ch93shot)",
    comment: "Menu item for saving the current Video Editor project in place"
  )

  nonisolated static let projectMenuSaveEllipsis = L10n.string(
    "video-editor.project-menu-save-ellipsis",
    defaultValue: "Save Project (.ch93shot)…",
    comment: "Menu item for saving a new Video Editor project with a file save dialog"
  )

  nonisolated static let projectMenuSaveAs = L10n.string(
    "video-editor.project-menu-save-as",
    defaultValue: "Save Project As (.ch93shot)…",
    comment: "Menu item for saving a copy of the current Video Editor project to a new .ch93shot path"
  )

  nonisolated static let projectMenuOpenOrVideo = L10n.string(
    "video-editor.project-menu-open-or-video",
    defaultValue: "Open Project or Video…",
    comment: "Menu item for opening a .ch93shot project package or video file"
  )

  nonisolated static let projectUnsavedCloseTitle = L10n.string(
    "video-editor.project-unsaved-close-title",
    defaultValue: "Save project before closing?",
    comment: "Alert title shown when closing a Video Editor window with unsaved changes"
  )

  nonisolated static let projectUnsavedCloseMessage = L10n.string(
    "video-editor.project-unsaved-close-message",
    defaultValue: "You have unsaved changes. Save as a self-contained .ch93shot project package to preserve all source media, captions, and timeline edits.",
    comment: "Alert message explaining that saving as .ch93shot preserves non-destructive project state"
  )

  nonisolated static let projectSavePanelTitle = L10n.string(
    "video-editor.project-save-panel-title",
    defaultValue: "Save CH93Shot Project (.ch93shot)",
    comment: "NSSavePanel title when saving a .ch93shot project package"
  )

  nonisolated static let projectSavePanelMessage = L10n.string(
    "video-editor.project-save-panel-message",
    defaultValue: "Bundles source media, inserted clips, metadata, and timeline layers into a single portable .ch93shot file.",
    comment: "NSSavePanel message when saving a .ch93shot project package"
  )

  nonisolated static let projectOpenPanelTitle = L10n.string(
    "video-editor.project-open-panel-title",
    defaultValue: "Open Project (.ch93shot) or Video",
    comment: "NSOpenPanel title when opening a .ch93shot project package or video file"
  )

  nonisolated static let projectOpenFailedTitle = L10n.string(
    "video-editor.project-open-failed-title",
    defaultValue: "Could Not Open .ch93shot Project",
    comment: "Error alert title when a .ch93shot project package fails to open"
  )

  nonisolated static let projectSaveFailedTitle = L10n.string(
    "video-editor.project-save-failed-title",
    defaultValue: "Could Not Save .ch93shot Project",
    comment: "Error alert title when saving a .ch93shot project package fails"
  )

  nonisolated static let projectRestoreFailedTitle = L10n.string(
    "video-editor.project-restore-failed-title",
    defaultValue: "Project Timeline Could Not Be Restored",
    comment: "Warning alert title when a .ch93shot project's saved timeline fails validation against its media"
  )

  nonisolated static let projectRestoreFailedMessage = L10n.string(
    "video-editor.project-restore-failed-message",
    defaultValue: "Saved timeline clips did not match the media inside this .ch93shot package. In-place Save is locked so the original project file is not overwritten — use Save Project As to save a new copy.",
    comment: "Warning alert message explaining that in-place Save is blocked after a session restore failure"
  )

  // MARK: - History ↔ .ch93shot Linked Project UI

  nonisolated static let projectLinkedBadgeLabel = L10n.string(
    "video-editor.project-linked-badge-label",
    defaultValue: "Project",
    comment: "Short label on the Capture History card badge marking a video that is saved as a .ch93shot project"
  )

  nonisolated static func projectLinkedBadgeTooltip(_ projectName: String) -> String {
    L10n.format(
      "video-editor.project-linked-badge-tooltip",
      defaultValue: "Linked to %@ — double-click to continue editing project",
      comment: "Tooltip on the .ch93shot badge in Capture History cards showing the linked project filename",
      projectName
    )
  }

  nonisolated static let projectContextOpenProject = L10n.string(
    "video-editor.project-context-open-project",
    defaultValue: "Open Project (.ch93shot)",
    comment: "History context menu action to open the linked .ch93shot project package"
  )

  nonisolated static let projectContextEditOriginalVideo = L10n.string(
    "video-editor.project-context-edit-original-video",
    defaultValue: "Edit Original Video",
    comment: "History context menu action to open the original captured video instead of the linked .ch93shot project"
  )

  nonisolated static let projectContextRevealProject = L10n.string(
    "video-editor.project-context-reveal-project",
    defaultValue: "Reveal Project in Finder",
    comment: "History context menu action to reveal the linked .ch93shot project package in Finder"
  )

  nonisolated static let projectContextUnlinkProject = L10n.string(
    "video-editor.project-context-unlink-project",
    defaultValue: "Unlink Project",
    comment: "History context menu action to remove the soft link to a .ch93shot project without deleting the project file"
  )

  nonisolated static let projectMissingAlertTitle = L10n.string(
    "video-editor.project-missing-alert-title",
    defaultValue: "Linked .ch93shot Project Not Found",
    comment: "Alert title shown when opening a history record whose linked .ch93shot project file cannot be found"
  )

  nonisolated static func projectMissingAlertMessage(_ projectName: String) -> String {
    L10n.format(
      "video-editor.project-missing-alert-message",
      defaultValue: "“%@” could not be found. It may have been moved, deleted, or stored on a disconnected drive.",
      comment: "Alert message explaining that the linked .ch93shot project package could not be resolved",
      projectName
    )
  }

  nonisolated static let projectMissingOpenOriginalAction = L10n.string(
    "video-editor.project-missing-open-original-action",
    defaultValue: "Open Original Video",
    comment: "Alert button to clear a missing .ch93shot link and open the original video file instead"
  )

  nonisolated static let projectMissingLocateAction = L10n.string(
    "video-editor.project-missing-locate-action",
    defaultValue: "Locate Project…",
    comment: "Alert button to pick a moved .ch93shot project package in Finder"
  )

  nonisolated static let projectLocatePanelTitle = L10n.string(
    "video-editor.project-locate-panel-title",
    defaultValue: "Locate Linked .ch93shot Project",
    comment: "NSOpenPanel title when re-linking a missing .ch93shot project for a history capture"
  )
}
