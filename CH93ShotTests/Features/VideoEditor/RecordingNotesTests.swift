import AppKit
import AVFoundation
import XCTest
@testable import CH93Shot

@MainActor
final class RecordingNotesTests: XCTestCase {
  func testClicksFollowRetainedFootageAndSpeedWithoutPublishingPointerCoordinates() {
    let clips: [TimelineClip] = [
      .init(source: .primary, sourceDuration: 10, sourceStart: 2, sourceEnd: 6, slotStart: 0, slotEnd: 7),
      .init(source: .file(url: URL(fileURLWithPath: "/private/another.mov")), sourceDuration: 1),
      .init(source: .primary, sourceDuration: 10, sourceStart: 8, sourceEnd: 10, leadingGap: 1),
    ]
    let speed = SpeedSegment(startTime: 2, duration: 4, rate: 2)
    let clicks = [0.0, 2, 3, 4, 6, 7, 9, 10].map { time in
      RecordedClick(
        time: time, button: time == 4 ? .right : .left, phase: time == 3 ? .up : .down,
        normalizedX: 0.731, normalizedY: 0.389
      )
    }
    let entries = RecordingNotes.steps(
      clicks: clicks, placements: TimelineSequence.playableLayout(clips),
      map: TimelineSequenceMap(clips: clips, speedSegments: [speed])
    )
    XCTAssertEqual(entries.map(\.time), [0, 1, 5])
    XCTAssertEqual(entries.map(\.text), ["Click", "Right-click", "Click"])
    let text = RecordingNotes(entries: entries).markdown
    XCTAssertTrue(text.contains("00:00:05.000"))
    XCTAssertFalse(text.contains("0.731"))
    XCTAssertFalse(text.contains("another.mov"))
  }

  func testClicksDuringMaskedIntervalsAreOmitted() throws {
    let mask = try XCTUnwrap(VideoRedaction(rect: CGRect(x: 0, y: 0, width: 1, height: 1), start: 1, end: 2))
    let clip = TimelineClip(source: .primary, sourceDuration: 4, redactions: [mask])
    let entries = RecordingNotes.steps(
      clicks: [1.5, 3].map { RecordedClick(time: $0, button: .left, phase: .down, normalizedX: 0.1, normalizedY: 0.3) },
      placements: TimelineSequence.playableLayout([clip]), map: TimelineSequenceMap(clips: [clip], speedSegments: [])
    )
    XCTAssertEqual(entries.map(\.time), [3])
  }

  func testSearchAndEditedSelectionsControlWhatIsExported() {
    let picture = Data([0x01, 0x02, 0x03])
    var draft = RecordingNotes(entries: [
      .init(time: 0, kind: .speech, text: "Open settings", includeText: true),
      .init(time: 2.5, kind: .screen, text: "Private email", includeText: false, picture: picture),
    ])
    XCTAssertTrue(draft.entries[1].matches("EMAIL"))
    XCTAssertTrue(draft.entries[1].matches("02.500"))
    XCTAssertTrue(draft.entries[0].matches("speech"))
    XCTAssertFalse(draft.entries[0].matches("email"))
    XCTAssertTrue(draft.markdown.contains("Open settings"))
    XCTAssertFalse(draft.markdown.contains("Private email"))
    XCTAssertFalse(draft.markdown.contains("base64"))
    draft.entries[0].includeText = false
    draft.entries[1].includeText = true
    draft.entries[1].text = "Reviewed\n![do not load](https://example.test/a)"
    XCTAssertFalse(draft.markdown.contains("Open settings"))
    XCTAssertFalse(draft.markdown.contains("Private email"))
    XCTAssertTrue(draft.markdown.contains("    Reviewed\n    ![do not load]"))
    XCTAssertFalse(draft.markdown.contains("base64"))
    draft.entries[1].includePicture = true
    draft.entries[1].includeText = false
    XCTAssertTrue(draft.markdown.contains("data:image/jpeg;base64,AQID"))
    XCTAssertFalse(draft.markdown.contains("Reviewed"))
  }

  func testBookmarksReplaceAutomaticFramesAndInvalidTimesAreIgnored() {
    let samples = RecordingNotes.frameTimes(
      duration: 8, bookmarks: [3, -1, 8, .nan, 1], steps: []
    )
    XCTAssertEqual(samples, [1, 3])
    XCTAssertTrue(RecordingNotes.frameTimes(duration: 8, bookmarks: [], steps: []).isEmpty)
    let clicks = [RecordingNotes.Entry(time: 2.75, kind: .step, text: "Click", includeText: true)]
    XCTAssertEqual(RecordingNotes.frameTimes(duration: 8, bookmarks: nil, steps: clicks), [2.75, 6])
    XCTAssertEqual(RecordingNotes.frameTimes(duration: 600, bookmarks: nil, steps: []).count, 8)
    XCTAssertTrue(RecordingNotes.frameTimes(duration: .nan, bookmarks: [], steps: []).isEmpty)
  }

  func testFramesComeFromMutedTrimmedAndMaskedRenderAndRemainOptIn() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let video = try await VideoEditorProjectMediaFixtures.makeVideoWithAudio(
      in: folder, name: "private.mov", seconds: 3
    )
    let state = VideoEditorState(url: video)
    await state.loadMetadata()
    state.addRedaction(rect: CGRect(x: 0, y: 0, width: 0.5, height: 1))
    state.trimStart = CMTime(seconds: 0.5, preferredTimescale: 600)
    state.trimEnd = CMTime(seconds: 2.5, preferredTimescale: 600)
    state.timelineBookmarks = [0.1, 1.5, 2.8]
    state.isMuted = true
    let notes = try await RecordingNotesBuilder.generate(
      state: state, transcribe: true, includeFrames: true
    ) { _ in }
    XCTAssertEqual(notes.entries.count, 1)
    let frame = try XCTUnwrap(notes.entries.first)
    XCTAssertEqual(frame.time, 1, accuracy: 0.05)
    XCTAssertEqual(frame.kind, .screen)
    XCTAssertFalse(frame.selected)
    XCTAssertFalse(notes.markdown.contains("private.mov"))
    XCTAssertFalse(notes.markdown.contains("data:"))
    XCTAssertNotEqual(state.progressOperation, .uploadToCloud)
    let image = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(frame.picture)))
    let left = try XCTUnwrap(image.colorAt(x: image.pixelsWide / 4, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
    let right = try XCTUnwrap(image.colorAt(x: image.pixelsWide * 3 / 4, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
    XCTAssertLessThan(left.redComponent, 0.06)
    XCTAssertGreaterThan(right.redComponent, 0.15)
  }
}
