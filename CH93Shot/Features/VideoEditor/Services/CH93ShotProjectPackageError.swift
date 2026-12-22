//
//  CH93ShotProjectPackageError.swift
//  CH93Shot
//
//  Errors thrown while saving, loading or editing `.ch93shot` project packages.
//

import Foundation

// MARK: - Package Errors

nonisolated enum CH93ShotProjectPackageError: LocalizedError, Equatable {
  case invalidPackageURL(URL)
  case manifestMissing(URL)
  case manifestTooLarge(Int)
  case manifestCorrupted(String)
  case unsupportedSchemaVersion(Int)
  case invalidPackageLayout(String)
  case primaryMediaMissing(URL)
  case secondaryMediaMissing(URL)
  case audioMediaMissing(URL)
  case restoreFailedSaveBlocked
  case atomicReplaceFailed(String)
  case savedButReloadFailed(String)
  case projectOpenInAnotherWindow(URL)
  case renameWhileSaving

  var errorDescription: String? {
    switch self {
    case .invalidPackageURL(let url):
      "Invalid .ch93shot project path: \(url.lastPathComponent)"
    case .manifestMissing(let url):
      "Missing manifest.json inside project package: \(url.lastPathComponent)"
    case .manifestTooLarge(let maxBytes):
      "Project metadata exceeds maximum allowed size (\(maxBytes / (1024 * 1024)) MB)."
    case .manifestCorrupted(let detail):
      "Corrupted .ch93shot project manifest: \(detail)"
    case .unsupportedSchemaVersion(let version):
      "This .ch93shot project requires a newer version of CH93Shot (schema v\(version))."
    case .invalidPackageLayout(let detail):
      "Invalid .ch93shot package structure: \(detail)"
    case .primaryMediaMissing(let url):
      "Primary video source could not be found: \(url.lastPathComponent)"
    case .secondaryMediaMissing(let url):
      "Inserted video clip could not be found: \(url.lastPathComponent)"
    case .audioMediaMissing(let url):
      "Audio clip source could not be found: \(url.lastPathComponent)"
    case .restoreFailedSaveBlocked:
      "Project timeline could not be restored cleanly; overwriting the original .ch93shot file is blocked to prevent data loss. Use Save Project As instead."
    case .atomicReplaceFailed(let detail):
      "Could not atomically write .ch93shot package: \(detail)"
    case .projectOpenInAnotherWindow(let url):
      "\(url.lastPathComponent) is open in another editor window. Close it first or choose another name."
    case .renameWhileSaving:
      "The project is being saved. Try renaming again when saving finishes."
    case .savedButReloadFailed(let detail):
      "The project was saved, but CH93Shot could not reopen it (\(detail)). Close and reopen the project before editing further."
    }
  }
}
