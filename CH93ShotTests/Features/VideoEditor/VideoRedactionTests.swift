import AVFoundation
import XCTest
@testable import CH93Shot

@MainActor
final class VideoRedactionTests: XCTestCase {
  private let area = CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)

  func testProjectRoundTripAndMalformedMaskRejection() throws {
    let mask = try XCTUnwrap(VideoRedaction(rect: area, start: 0.5, end: 1.8))
    let clip = TimelineClip(source: .primary, sourceDuration: 3, redactions: [mask])
    let url = URL(fileURLWithPath: "/sample.mov")
    let session = VideoEditorSessionData(sourceSnapshotURL: url, clips: [clip])
    let data = try JSONEncoder().encode(PersistedVideoEditorEditState(sessionData: session))
    let restored = try JSONDecoder().decode(PersistedVideoEditorEditState.self, from: data)
      .sessionData(sourceSnapshotURL: url, recordingMetadata: nil)
    XCTAssertEqual(restored.clips.first?.redactions, [mask])
    let encoded = try JSONEncoder().encode(clip)
    var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    let masks = try XCTUnwrap(object["redactions"] as? [[String: Any]])
    object["redactions"] = masks + masks
    XCTAssertThrowsError(try JSONDecoder().decode(TimelineClip.self, from: JSONSerialization.data(withJSONObject: object)))
    var invalid = try XCTUnwrap(masks.first)
    invalid["end"] = 0
    object["redactions"] = [invalid]
    XCTAssertThrowsError(try JSONDecoder().decode(TimelineClip.self, from: JSONSerialization.data(withJSONObject: object)))
    object.removeValue(forKey: "redactions")
    let legacy = try JSONDecoder().decode(TimelineClip.self, from: JSONSerialization.data(withJSONObject: object))
    XCTAssertTrue(legacy.redactions.isEmpty)
  }

  func testMaskedProjectRequiresNewReaderAndRejectsLostMasks() async throws {
    let dir = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = try await VideoEditorProjectMediaFixtures.makeVideo(in: dir, name: "s.mov", seconds: 2)
    let mask = try XCTUnwrap(VideoRedaction(rect: area, start: 0, end: 1.5))
    let clip = TimelineClip(source: .primary, sourceDuration: 2, redactions: [mask])
    let session = VideoEditorSessionData(sourceSnapshotURL: url, clips: [clip])
    let package = dir.appendingPathComponent("Protected.ch93shot", isDirectory: true)
    let saved = try CH93ShotProjectPackage.save(sessionData: session, to: package)
    XCTAssertEqual(saved.manifest.schemaVersion, 2)
    let loaded = try CH93ShotProjectPackage.load(from: package)
    XCTAssertEqual(loaded.sessionData.clips.first?.redactions, [mask])

    let manifest = package.appendingPathComponent("manifest.json")
    var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any])
    var edits = try XCTUnwrap(json["editState"] as? [String: Any])
    var clips = try XCTUnwrap(edits["clips"] as? [[String: Any]])
    clips[0].removeValue(forKey: "redactions")
    edits["clips"] = clips
    json["editState"] = edits
    try JSONSerialization.data(withJSONObject: json).write(to: manifest)
    XCTAssertThrowsError(try CH93ShotProjectPackage.load(from: package))
  }

  func testZoomedDragUsesSameTopLeftCropAsExport() throws {
    let transform = VideoRedactionTransform(zoom: 2, center: CGPoint(x: 0.8, y: 0.25))
    let selection = CGRect(x: 100, y: 50, width: 200, height: 100)
    let frame = CGSize(width: 800, height: 400)
    let source = transform.sourceRect(for: selection, in: frame)
    XCTAssertEqual(source, CGRect(x: 0.5625, y: 0.0625, width: 0.125, height: 0.125))
    XCTAssertEqual(transform.displayRect(for: source, in: frame), selection)
    XCTAssertTrue(transform.displayRect(for: CGRect(x: 0, y: 0, width: 0.1, height: 0.1), in: frame).isNull)
  }

  func testTrimSpeedAndSingleFrameRemnantSurviveProjection() throws {
    let mask = try XCTUnwrap(VideoRedaction(rect: area, start: 1.5, end: 3.02))
    let clip = TimelineClip(
      source: .primary, sourceDuration: 4, sourceStart: 1, sourceEnd: 4,
      slotStart: 0, slotEnd: 4, redactions: [mask]
    )
    let cut = try XCTUnwrap(VideoEditorTimelineCut.cut([clip], range: 2 ... 3))
    let map = TimelineSequenceMap(clips: cut.clips, speedSegments: [SpeedSegment(startTime: 0, duration: 3, rate: 2)])
    let projected = VideoRedaction.projected(
      onto: TimelineSequence.playableLayout(cut.clips), mapTime: map.toOutput, crossfades: []
    )
    XCTAssertEqual(projected.count, 2)
    XCTAssertEqual(try XCTUnwrap(projected.first).start, 0.25, accuracy: 0.0001)
    XCTAssertEqual(try XCTUnwrap(projected.last).end, 0.51, accuracy: 0.0001)
    XCTAssertTrue(try XCTUnwrap(projected.last).covers(0.5, frameDuration: 1 / 30))
  }

  func testMaskOnlyForcesCompositionAndFollowsClipThroughUndoAndDuplicate() async throws {
    let dir = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = try await VideoEditorProjectMediaFixtures.makeVideo(in: dir, name: "s.mov", seconds: 2)
    let state = VideoEditorState(url: url)
    await state.loadMetadata()
    state.addRedaction(rect: area)
    XCTAssertTrue(state.hasUnsavedChanges)
    XCTAssertTrue(VideoEditorExporter.needsComposition(VideoEditorExportSnapshot(state: state)))
    let original = try XCTUnwrap(state.clips.first)
    XCTAssertEqual(original.redactions.count, 1)
    state.undo()
    XCTAssertTrue(state.previewRedactions.isEmpty)
    state.redo()
    state.duplicateClip(id: original.id)
    XCTAssertEqual(state.clips.last?.redactions, original.redactions)
    XCTAssertEqual(state.previewRedactions.count, 2)
    state.undo()
    let halves = try XCTUnwrap(state.splitClip(atTimeline: 1))
    XCTAssertEqual(state.previewRedactions.count, 2)
    state.removeClip(id: halves.first)
    XCTAssertEqual(state.previewRedactions.first?.start, 0)
  }

  func testEveryExportedFrameAcrossCutZoomAndCrossfade() async throws {
    let dir = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = try await VideoEditorProjectMediaFixtures.makeVideo(in: dir, name: "source.mov", seconds: 3)
    let mask = try XCTUnwrap(VideoRedaction(rect: area, start: 0.5, end: 2.5))
    let clip = TimelineClip(source: .primary, sourceDuration: 3, redactions: [mask])
    let session = VideoEditorSessionData(
      sourceSnapshotURL: url, clips: [clip],
      zoomSegments: [ZoomSegment(startTime: 0.6, duration: 1.2, zoomLevel: 1.8)], isMuted: true
    )
    let state = VideoEditorState(url: url, sessionData: session)
    await state.loadMetadata()
    XCTAssertNotNil(state.cutTimeline(range: 1 ... 1.5))
    let second = try XCTUnwrap(state.clips.last)
    state.setClipTransition(clipId: second.id, style: .crossfade, duration: 0.4)
    XCTAssertEqual(state.clips.last?.leadingTransition?.style, .crossfade)
    let output = dir.appendingPathComponent("redacted.mov")
    try await VideoEditorExporter.exportTrimmed(state: state, to: output) { _ in }
    let asset = AVURLAsset(url: output)
    let tracks = try await asset.loadTracks(withMediaType: .video)
    let reader = try AVAssetReader(asset: asset)
    let frames = AVAssetReaderTrackOutput(
      track: try XCTUnwrap(tracks.first),
      outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    )
    reader.add(frames)
    XCTAssertTrue(reader.startReading())
    var masked = 0
    var clear = 0
    while let sample = frames.copyNextSampleBuffer() {
      let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
      let buffer = try XCTUnwrap(CMSampleBufferGetImageBuffer(sample))
      CVPixelBufferLockBaseAddress(buffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
      let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
      let row = CVPixelBufferGetBytesPerRow(buffer) * (CVPixelBufferGetHeight(buffer) / 2)
      let center = row + (CVPixelBufferGetWidth(buffer) / 2) * 4
      if time >= 0.5 && time < 2 {
        XCTAssertLessThan(bytes[center], 12, "Uncovered at \(time)")
        XCTAssertGreaterThan(bytes[row + 64], 20, "Whole frame lost at \(time)")
        masked += 1
      } else if time < 0.4 || time > 2.1 {
        XCTAssertGreaterThan(bytes[center], 20, "Mask outside its interval at \(time)")
        clear += 1
      }
    }
    XCTAssertEqual(reader.status, .completed)
    XCTAssertGreaterThanOrEqual(masked, 44)
    XCTAssertGreaterThanOrEqual(clear, 20)
  }

  private func temporaryDirectory() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }
}
