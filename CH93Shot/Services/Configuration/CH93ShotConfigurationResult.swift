//
//  CH93ShotConfigurationResult.swift
//  CH93Shot
//
//  Import/export result models for TOML configuration.
//

import Foundation

enum CH93ShotConfigurationIssueSeverity: Sendable {
  case warning
  case error
}

struct CH93ShotConfigurationIssue: Identifiable, Sendable {
  let id = UUID()
  let severity: CH93ShotConfigurationIssueSeverity
  let message: String
}

struct CH93ShotConfigurationImportResult: Sendable {
  let appliedChangeCount: Int
  let issues: [CH93ShotConfigurationIssue]

  var hasErrors: Bool {
    issues.contains { $0.severity == .error }
  }
}

enum CH93ShotConfigurationSyncDecision: Equatable, Sendable {
  case alreadyCurrent
  case syncAutomatically
  case askBeforeReplacing
}

enum CH93ShotConfigurationSyncStatus: Equatable, Sendable {
  case alreadyCurrent
  case synced
  case needsConfirmation
  case permissionRequired
}

struct CH93ShotConfigurationSyncResult: Sendable {
  let status: CH93ShotConfigurationSyncStatus
  let fileURL: URL
  let observedFileSignature: String?
  let exportedSettingsSignature: String?

  nonisolated init(
    status: CH93ShotConfigurationSyncStatus,
    fileURL: URL,
    observedFileSignature: String? = nil,
    exportedSettingsSignature: String? = nil
  ) {
    self.status = status
    self.fileURL = fileURL
    self.observedFileSignature = observedFileSignature
    self.exportedSettingsSignature = exportedSettingsSignature
  }
}

enum CH93ShotConfigurationSyncError: LocalizedError, Sendable {
  case fileChangedSinceConfirmation

  var errorDescription: String? {
    switch self {
    case .fileChangedSinceConfirmation:
      return "config.toml changed. Review it and try again."
    }
  }
}
