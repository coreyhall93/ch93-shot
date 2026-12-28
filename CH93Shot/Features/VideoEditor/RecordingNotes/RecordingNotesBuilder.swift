import AVFoundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
enum RecordingNotesBuilder {
  static func generate(
    state: VideoEditorState,
    transcribe: Bool,
    includeFrames: Bool,
    progress: (String) -> Void
  ) async throws -> RecordingNotes {
    guard !state.isGIF, !state.clips.isEmpty else { throw CocoaError(.fileReadUnsupportedScheme) }
    let map = state.sequenceMap
    let clicks = state.hasEditableCursor && state.cursorSettings.isVisible
      ? state.recordingMetadata?.cursorCapture?.clicks ?? [] : []
    let steps = RecordingNotes.steps(clicks: clicks, placements: state.playbackPlacements, map: map)
    let markers = state.timelineBookmarks.isEmpty ? nil : state.timelineBookmarks
      .compactMap { state.playbackSequenceTime(atTimeline: $0) }
      .map(map.toOutput)
    let locale = state.captionLocale
    let speech = transcribe && !state.isMuted && state.exportSettings.audioMode != .mute
    progress("Rendering the edited video…")
    return try await VideoShareExport.withRenderedFile(state: state, reportsProgress: false) { file in
      let asset = AVURLAsset(url: file)
      let duration = try await asset.load(.duration).seconds
      guard duration.isFinite, duration > 0 else { throw CocoaError(.fileReadCorruptFile) }

      var notes = RecordingNotes(entries: steps.filter { $0.time >= 0 && $0.time < duration })
      if includeFrames {
        let times = RecordingNotes.frameTimes(duration: duration, bookmarks: markers, steps: notes.entries)
        if times.isEmpty { notes.notices.append("No bookmarks fall inside the edited video.") }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1600, height: 1600)
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = .zero
        var skipped = 0
        for (index, time) in times.enumerated() {
          try Task.checkCancellation()
          progress("Reading frame \(index + 1) of \(times.count)…")
          do {
            let (image, actual) = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
            guard actual.seconds >= 0, actual.seconds < duration else {
              skipped += 1
              continue
            }
            try Task.checkCancellation()
            let picture = await OCRWorkQueue.run { jpeg(image) }
            try Task.checkCancellation()
            let lines = try? await VideoEditorAgentVision.recognizeText(image)
            if lines == nil || picture == nil { skipped += 1 }
            let text = lines?.map(\.text).joined(separator: "\n") ?? ""
            notes.entries.append(.init(
              time: actual.seconds, kind: .screen, text: text, includeText: false, picture: picture
            ))
          } catch {
            skipped += 1
          }
        }
        if skipped > 0 { notes.notices.append("Some frames or screen text could not be read.") }
      }

      try Task.checkCancellation()
      if speech {
        progress("Transcribing on this Mac…")
        do {
          // Keep the transcript cache and cancellation local to this run.
          let result = try await VideoEditorTranscriptService().transcribe(
            asset: asset, roles: [], locale: locale, allowRemote: false
          )
          let segments = VideoEditorCaptionSegmenter.segment(result.words)
          for segment in segments where segment.start >= 0 && segment.start < duration {
            notes.entries.append(.init(time: segment.start, kind: .speech, text: segment.text, includeText: true))
          }
          if segments.isEmpty { notes.notices.append(L10n.VideoEditor.captionsNoSpeech) }
          if !result.unrecognizedSpans.isEmpty {
            notes.notices.append(L10n.VideoEditor.captionsPartial(result.unrecognizedSpans.count))
          }
        } catch {
          notes.notices.append(VideoEditorState.captionErrorMessage(error, locale: locale))
        }
      }
      try Task.checkCancellation()
      notes.entries.sort { $0.time < $1.time }
      return notes
    }
  }

  private nonisolated static func jpeg(_ image: CGImage) -> Data? {
    let data = NSMutableData()
    guard let encoder = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    return CGImageDestinationFinalize(encoder) ? data as Data : nil
  }
}
