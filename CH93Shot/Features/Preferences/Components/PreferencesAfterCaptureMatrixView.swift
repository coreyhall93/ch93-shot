//
//  AfterCaptureMatrixView.swift
//  CH93Shot
//
//  Grid component for configuring post-capture actions.
//  Milestone 6: the cells edit the default after-capture automations. A
//  capture type with a custom pipeline keeps only its Save cell here; its
//  steps are edited in the automation editor (`AfterCaptureCustomizeRow`).
//  "Ask where to save" (#822) sits under Save and is exclusive with it per
//  capture type: turning one on while the other is on asks first.
//

import SwiftUI

struct AfterCaptureMatrixView: View {
  @ObservedObject private var manager = PreferencesManager.shared
  @ObservedObject private var automations = AutomationStore.shared
  @ObservedObject private var cloud = CloudManager.shared
  /// Turning on Save or Ask while the other is on, waiting for confirmation.
  @State private var pendingConflict: AfterCaptureSaveConflict?

  var body: some View {
    VStack(spacing: 0) {
      // Column headers
      HStack(spacing: 12) {
        Spacer()
          .frame(width: 28)
        Spacer()
        HStack(spacing: 16) {
          Text(CaptureType.screenshot.displayName)
            .font(.caption2)
            .foregroundColor(.secondary)
            .frame(width: 70)
          Text(CaptureType.recording.displayName)
            .font(.caption2)
            .foregroundColor(.secondary)
            .frame(width: 70)
        }
      }
      .padding(.bottom, 4)

      ForEach(AfterCaptureAction.allCases, id: \.self) { action in
        actionRow(for: action)
        if action == .save {
          AfterCaptureAskSaveLocationRow(pendingConflict: $pendingConflict)
        }
        if action == .copyFile {
          autoUploadRow
        }
      }
    }
    .alert(
      pendingConflict?.title ?? "",
      isPresented: Binding(get: { pendingConflict != nil }, set: { if !$0 { pendingConflict = nil } }),
      presenting: pendingConflict
    ) { conflict in
      Button(conflict.confirmTitle) { resolve(conflict) }
      Button(L10n.Common.cancel, role: .cancel) { pendingConflict = nil }
    } message: { conflict in
      Text(conflict.message)
    }
  }

  @ViewBuilder
  private func actionRow(for action: AfterCaptureAction) -> some View {
    HStack(spacing: 12) {
      Image(systemName: iconName(for: action))
        .font(.title2)
        .foregroundColor(.secondary)
        .frame(width: 28)

      VStack(alignment: .leading, spacing: 2) {
        Text(action.displayName)
          .fontWeight(.medium)
        Text(description(for: action))
          .font(.caption)
          .foregroundColor(.secondary)
      }

      Spacer()

      HStack(spacing: 16) {
        toggleColumn(action: action, type: .screenshot)
        toggleColumn(action: action, type: .recording)
      }
    }
    .padding(.vertical, 4)
  }

  private var autoUploadRow: some View {
    HStack(spacing: 12) {
      Image(systemName: "icloud.and.arrow.up").font(.title2).foregroundColor(.secondary).frame(width: 28)
      VStack(alignment: .leading, spacing: 2) {
        Text("Upload & Copy Link").fontWeight(.medium)
        if cloud.isConfigured, let provider = cloud.providerType {
          Text("Sends the original to \(provider.displayName) before you can redact it.")
            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
          Button("Set up Cloud") { PreferencesWindowController.shared.show(tab: .cloud) }
            .buttonStyle(.link).font(.caption)
        }
      }
      Spacer()
      HStack(spacing: 16) {
        AutoUploadToggle(type: .screenshot).frame(width: 70)
        AutoUploadToggle(type: .recording).frame(width: 70)
      }
    }
    .padding(.vertical, 4)
  }

  @ViewBuilder
  private func toggleColumn(action: AfterCaptureAction, type: CaptureType) -> some View {
    if AutomationSystemDefault.actions(for: type).contains(action) {
      let isCustom = action != .save && !automations.canEditDefaultMatrix(for: type)
      Toggle("", isOn: binding(for: action, type: type))
        .labelsHidden()
        .accessibilityLabel(L10n.AfterCapture.accessibilityLabel(action.displayName, captureKind: type.displayName))
        .frame(width: 70)
        .disabled(isCustom)
        .help(isCustom ? L10n.Automations.systemDefaultCustomSummary(type.displayName) : "")
    } else {
      Text("–").foregroundColor(.secondary).frame(width: 70).accessibilityHidden(true)
    }
  }

  private func iconName(for action: AfterCaptureAction) -> String {
    switch action {
    case .showQuickAccess:
      return "rectangle.on.rectangle.angled"
    case .copyFile:
      return "doc.on.clipboard"
    case .save:
      return "square.and.arrow.down"
    case .openAnnotate:
      return "pencil.and.outline"
    case .pin: return "pin"
    case .openVideoEditor: return "film"
    }
  }

  private func description(for action: AfterCaptureAction) -> String {
    switch action {
    case .showQuickAccess:
      return L10n.AfterCapture.showQuickAccessDescription
    case .copyFile:
      return L10n.AfterCapture.copyFileDescription
    case .save:
      return L10n.AfterCapture.saveDescription
    case .openAnnotate:
      return L10n.AfterCapture.openAnnotateDescription
    case .pin: return L10n.Automations.describePin
    case .openVideoEditor: return L10n.PreferencesShortcuts.openVideoEditorDescription
    }
  }

  private func binding(for action: AfterCaptureAction, type: CaptureType) -> Binding<Bool> {
    Binding(
      get: { manager.isActionEnabled(action, for: type) },
      set: { enabled in
        if action == .save, enabled, automations.isAskSaveLocationEnabled(for: type) {
          pendingConflict = .turnOnSave(type)
          return
        }
        manager.setAction(action, for: type, enabled: enabled)
      }
    )
  }

  /// Confirmed: the spec turns the other one off.
  private func resolve(_ conflict: AfterCaptureSaveConflict) {
    switch conflict {
    case .turnOnAsk(let type): automations.setAskSaveLocation(true, for: type)
    case .turnOnSave(let type): manager.setAction(.save, for: type, enabled: true)
    }
    pendingConflict = nil
  }
}

struct AutoUploadToggle: View {
  let type: CaptureType
  @ObservedObject private var store = AutomationStore.shared
  @ObservedObject private var cloud = CloudManager.shared
  @State private var confirming = false

  var body: some View {
    let state = store.autoUploadState(for: type)
    if state == .custom {
      Button(store.isAutoUploadEnabled(for: type) ? "On · Edit" : "Custom") {
        PreferencesWindowController.shared.show(tab: .automations)
      }
      .buttonStyle(.link)
      .font(.caption)
      .help(L10n.Automations.systemDefaultCustomSummary(type.displayName))
    } else {
      Toggle("", isOn: Binding(
        get: { state == .on },
        set: { value in
          if value { confirming = true } else { store.setAutoUpload(false, for: type) }
        }
      ))
      .labelsHidden()
      .disabled(state == .off && (!cloud.isConfigured || cloud.providerType == nil))
      .accessibilityLabel(L10n.AfterCapture.accessibilityLabel("Upload & Copy Link", captureKind: type.displayName))
      .alert("Automatically upload every capture?", isPresented: $confirming) {
        Button("Enable for \(type.displayName)") {
          if cloud.isConfigured, cloud.providerType != nil { store.setAutoUpload(true, for: type) }
        }
        Button(L10n.Common.cancel, role: .cancel) {}
      } message: {
        Text("Each original goes to \(cloud.providerType?.displayName ?? "Cloud") before you can edit or redact it. Its link replaces the capture on your clipboard. Saving new Cloud settings turns this off.")
      }
    }
  }
}

#Preview {
  AfterCaptureMatrixView()
    .padding()
}

