import AVFoundation
import Foundation

/// Only a completed, private render may reach the upload closure. Never overwrite the master.
@MainActor
enum VideoShareExport {
  static func withRenderedFile<T>(
    state: VideoEditorState, reportsProgress: Bool = true, send: (URL) async throws -> T
  ) async throws -> T {
    try Task.checkCancellation()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent(state.sourceURL.lastPathComponent)
    let access = SandboxFileAccessManager.shared.beginAccessingURL(state.editingSourceURL)
    defer { access.stop() }
    let muted = state.isMuted || state.exportSettings.audioMode == .mute
    if reportsProgress {
      state.progressOperation = state.isGIF ? .exportGIF : .exportVideo
      state.exportStatusMessage = state.progressOperation.initialStatusMessage
      state.exportProgress = 0
    }
    let progress: (Float) -> Void = { fraction in
      guard reportsProgress else { return }
      Task { @MainActor in
        if state.progressOperation != .uploadToCloud { state.exportProgress = fraction }
      }
    }
    if state.isGIF {
      try await GIFResizer.resize(
        sourceURL: state.editingSourceURL,
        targetSize: state.exportSettings.exportSize(from: state.naturalSize),
        outputURL: file
      ) { progress(Float($0)) }
    } else {
      try await VideoEditorExporter.exportTrimmed(state: state, to: file, progress: progress)
      let rendered = AVURLAsset(url: file)
      guard try await !rendered.loadTracks(withMediaType: .video).isEmpty else { throw CocoaError(.fileReadCorruptFile) }
      if muted, try await !rendered.loadTracks(withMediaType: .audio).isEmpty {
        throw CocoaError(.fileWriteUnknown)
      }
    }
    try Task.checkCancellation()
    if reportsProgress {
      state.progressOperation = .uploadToCloud
      state.exportStatusMessage = state.progressOperation.initialStatusMessage
      state.exportProgress = 0
    }
    return try await send(file)
  }
}
