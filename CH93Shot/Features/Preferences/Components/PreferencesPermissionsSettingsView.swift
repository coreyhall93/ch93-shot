//
//  PermissionsSettingsView.swift
//  CH93Shot
//
//  Permissions status tab showing system permission states and settings links
//

import AppKit
import AVFoundation
import SwiftUI

struct PermissionsSettingsView: View {
  @ObservedObject private var screenCaptureManager = ScreenCaptureManager.shared
  @ObservedObject private var identityManager = AppIdentityManager.shared
  @State private var microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
  @State private var cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
  @State private var accessibilityGranted = false
  @State private var saveFolderGranted = false
  @State private var isChecking = false
  @State private var hasAppeared = false

  private let fileAccessManager = SandboxFileAccessManager.shared

  // System Settings URLs
  private let screenRecordingURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
  private let microphoneURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
  private let cameraURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
  private let accessibilityURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
  private let filesAndFoldersURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"

  var body: some View {
    Form {
      Section(L10n.Preferences.permissionsTab) {
        Text(L10n.PreferencesPermissions.intro)
          .font(.caption)
          .foregroundColor(.secondary)

        permissionRow(
          icon: "rectangle.inset.filled.and.person.filled",
          name: L10n.Onboarding.screenRecording,
          description: screenRecordingDescription,
          statusLabel: screenRecordingStatusLabel,
          statusIcon: screenRecordingStatusIcon,
          statusColor: screenRecordingStatusColor,
          isRequired: true,
          settingsURL: screenRecordingURL
        )

        permissionRow(
          icon: "folder.fill",
          name: L10n.Onboarding.saveFolder,
          description: L10n.Onboarding.requiredForCaptures,
          statusLabel: saveFolderGranted ? L10n.PermissionRow.granted : L10n.Common.notGranted,
          statusIcon: saveFolderGranted ? "checkmark.circle.fill" : "xmark.circle.fill",
          statusColor: saveFolderGranted ? .green : .orange,
          isRequired: true,
          settingsURL: filesAndFoldersURL
        )

        mediaPermissionRow(.audio, status: microphoneStatus)
        mediaPermissionRow(.video, status: cameraStatus)

        permissionRow(
          icon: "hand.raised.fill",
          name: L10n.Onboarding.accessibility,
          description: L10n.Onboarding.optionalForGlobalShortcuts,
          statusLabel: accessibilityGranted ? L10n.PermissionRow.granted : L10n.Common.notGranted,
          statusIcon: accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle.fill",
          statusColor: accessibilityGranted ? .green : .orange,
          isRequired: false,
          settingsURL: accessibilityURL
        )

        if !identityManager.health.isHealthy {
          VStack(alignment: .leading, spacing: 6) {
            Text(L10n.Onboarding.buildIdentityNeedsAttention)
              .font(.caption)
              .fontWeight(.semibold)
              .foregroundColor(.orange)

            ForEach(identityManager.health.issues, id: \.self) { issue in
              Text("• \(issue.description)")
                .font(.caption)
                .foregroundColor(.secondary)
            }
          }
          .padding(.vertical, 4)
        }

        HStack {
          Spacer()
          Button {
            checkAllPermissions()
          } label: {
            HStack(spacing: 4) {
              if isChecking {
                ProgressView()
                  .controlSize(.small)
              } else {
                Image(systemName: "arrow.clockwise")
              }
              Text(L10n.Onboarding.refreshStatus)
            }
          }
          .controlSize(.regular)
          .disabled(isChecking)
        }
        .padding(.top, 4)
      }
    }
    .formStyle(.grouped)
    .onAppear {
      hasAppeared = true
      checkAllPermissions()
    }
    .onDisappear {
      hasAppeared = false
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      guard hasAppeared else { return }
      checkAllPermissions()
    }
  }

  // MARK: - Permission Row Component

  private func mediaPermissionRow(_ type: AVMediaType, status: AVAuthorizationStatus) -> some View {
    let audio = type == .audio
    let granted = status == .authorized
    let pending = status == .notDetermined
    return permissionRow(
      icon: audio ? "mic.fill" : "video.fill",
      name: audio ? L10n.Onboarding.microphone : L10n.RecordingToolbar.tileCamera,
      description: audio ? L10n.Onboarding.optionalForVoiceRecording : L10n.PreferencesPermissions.camera,
      statusLabel: pending ? L10n.PreferencesPermissions.notRequested
        : (granted ? L10n.PermissionRow.granted : L10n.Common.notGranted),
      statusIcon: pending ? "minus.circle" : (granted ? "checkmark.circle.fill" : "xmark.circle.fill"),
      statusColor: pending ? .secondary : (granted ? .green : .orange),
      isRequired: false,
      settingsURL: audio ? microphoneURL : cameraURL,
      requestAccess: pending ? type : nil
    )
  }

  private func permissionRow(
    icon: String,
    name: String,
    description: String,
    statusLabel: String,
    statusIcon: String,
    statusColor: Color,
    isRequired: Bool,
    settingsURL: String,
    requestAccess: AVMediaType? = nil
  ) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.title2)
        .foregroundColor(.secondary)
        .frame(width: 28)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(name)
            .fontWeight(.medium)
          if isRequired {
            Text(L10n.PermissionRow.required)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Text(description)
          .font(.caption)
          .foregroundColor(.secondary)
      }

      Spacer(minLength: 0)

      // Quiet tinted pill: status stays scannable without outweighing the row title.
      HStack(spacing: 4) {
        Image(systemName: statusIcon)
          .font(.system(size: 10, weight: .semibold))
        Text(statusLabel)
          .font(.system(size: 11, weight: .medium))
      }
      .foregroundStyle(statusColor)
      .fixedSize()
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Capsule(style: .continuous).fill(statusColor.opacity(0.14)))

      Button(requestAccess == nil ? L10n.Common.openSettings : L10n.Onboarding.grantAccess) {
        if let requestAccess {
          Task {
            _ = await AVCaptureDevice.requestAccess(for: requestAccess)
            refreshMediaPermissions()
          }
        } else {
          openSystemSettings(settingsURL)
        }
      }
      .controlSize(.small)
      .fixedSize()
    }
  }

  // MARK: - Permission Checking

  private func checkAllPermissions() {
    isChecking = true

    refreshMediaPermissions()
    checkAccessibilityPermission()
    checkSaveFolderPermission()

    Task {
      await checkScreenRecordingPermission()
      await MainActor.run {
        isChecking = false
      }
    }
  }

  private func checkScreenRecordingPermission() async {
    AppIdentityManager.shared.refresh(force: true)
    await screenCaptureManager.checkPermission()
  }

  private func refreshMediaPermissions() {
    microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
  }

  private func checkAccessibilityPermission() {
    accessibilityGranted = AXIsProcessTrusted()
  }

  private func checkSaveFolderPermission() {
    fileAccessManager.ensureExportLocationInitialized()
    saveFolderGranted = fileAccessManager.hasPersistedExportPermission
  }

  private var screenRecordingDescription: String {
    switch screenCaptureManager.permissionStatus {
    case .granted:
      return L10n.Onboarding.requiredForCaptures
    case .notGranted:
      return L10n.Onboarding.requiredForCaptures
    case .grantedButUnavailableDueToAppIdentity:
      return L10n.Onboarding.screenRecordingIdentityBlocked
    }
  }

  private var screenRecordingStatusLabel: String {
    switch screenCaptureManager.permissionStatus {
    case .granted:
      return L10n.PermissionRow.granted
    case .notGranted:
      return L10n.Common.notGranted
    case .grantedButUnavailableDueToAppIdentity:
      return L10n.Onboarding.unavailable
    }
  }

  private var screenRecordingStatusIcon: String {
    switch screenCaptureManager.permissionStatus {
    case .granted:
      return "checkmark.circle.fill"
    case .notGranted:
      return "xmark.circle.fill"
    case .grantedButUnavailableDueToAppIdentity:
      return "exclamationmark.triangle.fill"
    }
  }

  private var screenRecordingStatusColor: Color {
    switch screenCaptureManager.permissionStatus {
    case .granted:
      return .green
    case .notGranted, .grantedButUnavailableDueToAppIdentity:
      return .orange
    }
  }

  // MARK: - System Settings Navigation

  private func openSystemSettings(_ urlString: String) {
    if let url = URL(string: urlString) {
      NSWorkspace.shared.open(url)
    }
  }
}

#Preview {
  PermissionsSettingsView()
    .frame(width: 600, height: 400)
}
