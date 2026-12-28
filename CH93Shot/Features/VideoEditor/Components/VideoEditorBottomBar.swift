//
//  VideoEditorBottomBar.swift
//  CH93Shot
//
//  Bottom bar for video editor with Cancel, Cloud Upload, .ch93shot project and Convert actions
//

import SwiftUI

/// Bottom bar for video editor with Cancel, Cloud Upload, and Convert buttons
struct VideoEditorBottomBar: View {
  @ObservedObject var state: VideoEditorState
  /// Project windows render with "Export…"; captures keep "Save" / "Convert".
  @ObservedObject var projectContext: VideoEditorProjectContext
  var primaryActionTitle: String = L10n.VideoEditor.convert
  var onCancel: () -> Void
  var onConvert: () -> Void
  /// `.ch93shot` actions; the split button is shown only when all are wired and not for GIFs.
  var onSaveProject: (() -> Void)?
  var onSaveProjectAs: (() -> Void)?
  var onOpenProjectOrVideo: (() -> Void)?

  @ObservedObject private var cloudManager = CloudManager.shared

  @State private var uploadedEdit: VideoEditorSessionData?
  @State private var uploadTask: Task<Void, Never>?
  @State private var cloudUploadError: String?
  @State private var showCloudNotConfiguredAlert = false
  @State private var showOverwriteConfirmation = false
  @State private var expandedSettingsTab: VideoEditorExportSettingsTab?

  private var resolvedPrimaryActionTitle: String {
    projectContext.hasProjectPackage && !state.isGIF ? L10n.VideoEditor.exportEllipsis : primaryActionTitle
  }

  private var shouldShowCloudButton: Bool {
    // In `.ch93shot` project mode, `state.sourceURL` points to the unrendered primary media inside
    // the package; cloud upload happens on the rendered export via Export… (⌘E) instead.
    !projectContext.hasProjectPackage
      && cloudManager.isConfigured
      && QuickAccessActionConfigurationStore.shared.isEnabled(.uploadToCloud)
  }

  private var alreadyUploadedToCloud: Bool {
    guard state.cloudURL != nil else { return false }
    guard let uploadedEdit else { return !state.hasUnsavedChanges }
    return uploadedEdit == .snapshot(from: state, sourceSnapshotURL: state.editingSourceURL)
  }

  var body: some View {
    VStack(spacing: 0) {
      Divider()

      VStack(spacing: 0) {
        // Settings drawer — expands above the pill row. It renders OUTSIDE the row's
        // glass group: a conditional insert inside a `GlassEffectContainer` re-composites
        // the merged glass pass and erases the sibling buttons' labels during the animation.
        // Top gap matches the row's bottom padding so the block is vertically balanced.
        if let settingsTab = expandedSettingsTab {
          VideoEditorExportSettingsDrawer(
            state: state,
            tab: settingsTab,
            onClose: {
              withAnimation(LiquidGlassTokens.settleSpring) {
                expandedSettingsTab = nil
              }
            }
          )
          .padding(.horizontal, WindowSpacingConfiguration.default.toolbarHPadding)
          .padding(.top, 12)
          .transition(
            .opacity
              .combined(with: .move(edge: .bottom))
          )
          .background {
            Button("") {
              withAnimation(LiquidGlassTokens.settleSpring) {
                expandedSettingsTab = nil
              }
            }
            .keyboardShortcut(.escape, modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
          }
        }

        HStack(spacing: 12) {
          // Cancel button (left)
          Button(L10n.Common.cancel, action: onCancel)
            .buttonStyle(.liquidGlass(emphasis: .secondary, capsule: true))

          // Export settings pills (Quality / Dimensions / Audio for video,
          // Dimensions / GIF Info for GIF) — each toggles its drawer section.
          VideoEditorExportSettingsBar(state: state, expandedTab: $expandedSettingsTab)

          Spacer()

          if !state.isGIF {
            RecordingNotesButton(state: state)
          }
          WordPressMenu(movie: !state.isGIF) { target in
            WordPressSharing.shared.shareMovie(state, to: target)
          }

          if shouldShowCloudButton {
            let tooltip = alreadyUploadedToCloud
              ? L10n.AnnotateUI.uploadedToCloud
              : (state.cloudKey != nil ? L10n.AnnotateUI.reuploadToCloud : L10n.AnnotateUI.uploadToCloud)

            BottomBarButton(
              icon: alreadyUploadedToCloud ? "checkmark.icloud" : "icloud.and.arrow.up",
              tooltip: tooltip
            ) {
              if state.cloudKey != nil, !alreadyUploadedToCloud {
                showOverwriteConfirmation = true
              } else {
                handleCloudUpload()
              }
            }
            .keyboardShortcut("u", modifiers: .command)
            .disabled(uploadTask != nil || alreadyUploadedToCloud || state.isExporting)
          }

          if !state.isGIF,
             let onSaveProject,
             let onSaveProjectAs,
             let onOpenProjectOrVideo {
            VideoEditorProjectSplitButton(
              state: state,
              projectContext: projectContext,
              onSaveProject: onSaveProject,
              onSaveProjectAs: onSaveProjectAs,
              onOpenProjectOrVideo: onOpenProjectOrVideo
            )
          }

          // Primary action (right). Shortcuts live in `VideoEditorMainView`: ⌘S runs this
          // action in capture windows and saves the project in project windows; ⌘E exports.
          Button(resolvedPrimaryActionTitle, action: onConvert)
            .buttonStyle(.liquidGlass(emphasis: .primary, capsule: true))
            .help(projectContext.hasProjectPackage ? "\(resolvedPrimaryActionTitle) (⌘E)" : "\(resolvedPrimaryActionTitle) (⌘S)")
        }
        .padding(.horizontal, WindowSpacingConfiguration.default.toolbarHPadding)
        .padding(.vertical, 12)
        // One effect container for the row, so the glass is evaluated in a single pass.
        // Stable content only — the drawer stays outside it (see comment above).
        .liquidGlassGroup(spacing: Spacing.sm)
      }

    }
    .onDisappear { uploadTask?.cancel() }
    .alert(L10n.AnnotateUI.uploadToCloud, isPresented: Binding(
      get: { cloudUploadError != nil },
      set: { if !$0 { cloudUploadError = nil } }
    )) {
      Button(L10n.Common.ok, role: .cancel) { cloudUploadError = nil }
    } message: {
      Text(cloudUploadError ?? "")
    }
    .alert(L10n.AnnotateUI.cloudNotConfiguredTitle, isPresented: $showCloudNotConfiguredAlert) {
      Button(L10n.Common.ok, role: .cancel) {}
    } message: {
      Text(L10n.AnnotateUI.cloudNotConfiguredMessage)
    }
    .alert(L10n.AnnotateUI.overwriteCloudFileTitle, isPresented: $showOverwriteConfirmation) {
      Button(L10n.Common.overwrite) {
        handleCloudUpload(overwrite: true)
      }
      .keyboardShortcut(.defaultAction)
      Button(L10n.Common.cancel, role: .cancel) {}
    } message: {
      Text(L10n.AnnotateUI.overwriteCloudFileMessage)
    }
  }

  private func handleCloudUpload(overwrite: Bool = false) {
    guard uploadTask == nil, !state.isExporting else { return }
    guard cloudManager.isConfigured else {
      showCloudNotConfiguredAlert = true
      return
    }
    let uploadKey = overwrite ? state.cloudKey : nil
    state.isExporting = true
    uploadTask = Task { @MainActor in
      defer {
        state.isExporting = false
        uploadTask = nil
      }
      do {
        let edit = VideoEditorSessionData.snapshot(from: state, sourceSnapshotURL: state.editingSourceURL)
        let result = try await VideoShareExport.withRenderedFile(state: state) { file in
          try await cloudManager.upload(fileURL: file, existingKey: uploadKey)
        }
        try Task.checkCancellation()
        uploadedEdit = edit
        state.cloudURL = result.publicURL
        state.cloudKey = result.key
        ClipboardHelper.copyText(result.publicURL.absoluteString)
        SoundManager.play("Pop")
        if let itemId = state.quickAccessItemId {
          QuickAccessManager.shared.setCloudURL(id: itemId, url: result.publicURL, key: result.key)
        }
      } catch {
        if !Task.isCancelled { cloudUploadError = error.localizedDescription }
      }
    }
  }
}

// MARK: - Preview

#Preview {
  VideoEditorBottomBar(
    state: VideoEditorState(url: URL(fileURLWithPath: "/tmp/test-video.mp4")),
    projectContext: VideoEditorProjectContext(),
    onCancel: {},
    onConvert: {}
  )
  .frame(width: 600)
  .background(Color(NSColor.windowBackgroundColor))
}
