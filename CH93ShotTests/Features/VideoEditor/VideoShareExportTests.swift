import AVFoundation
import XCTest
@testable import CH93Shot

@MainActor
final class VideoShareExportTests: XCTestCase {
  func testMutedTrimUploadsRenderedBytesAndPreservesSource() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let source = try await VideoEditorProjectMediaFixtures.makeVideoWithAudio(in: dir, name: "sample.mov", seconds: 3)
    let original = try Data(contentsOf: source)
    let state = VideoEditorState(url: source)
    await state.loadMetadata()
    state.trimEnd = CMTime(seconds: 1.5, preferredTimescale: 600)
    state.toggleMute()
    let rendered = try await VideoShareExport.withRenderedFile(state: state) { file in
      XCTAssertNotEqual(file, source)
      let asset = AVURLAsset(url: file)
      let tracks = try await asset.loadTracks(withMediaType: .audio)
      let duration = try await asset.load(.duration)
      XCTAssertTrue(tracks.isEmpty)
      XCTAssertEqual(duration.seconds, 1.5, accuracy: 0.12)
      return file
    }
    XCTAssertFalse(FileManager.default.fileExists(atPath: rendered.path))
    XCTAssertEqual(try Data(contentsOf: source), original)
    XCTAssertTrue(state.isMuted)
  }

  func testUneditedAndReopenedProjectUseSeparateRenders() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let source = try await VideoEditorProjectMediaFixtures.makeVideoWithAudio(in: dir, name: "master.mov", seconds: 3)
    let state = VideoEditorState(url: source)
    await state.loadMetadata()
    try await VideoShareExport.withRenderedFile(state: state) { output in
      XCTAssertNotEqual(output, source)
      let audio = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
      XCTAssertFalse(audio.isEmpty)
    }
    state.trimEnd = CMTime(seconds: 2, preferredTimescale: 600)
    state.toggleMute()
    let session = VideoEditorSessionData.snapshot(from: state, sourceSnapshotURL: source)
    let package = dir.appendingPathComponent("Test.ch93shot", isDirectory: true)
    _ = try CH93ShotProjectPackage.save(sessionData: session, to: package)
    let loaded = try CH93ShotProjectPackage.load(from: package).sessionData
    let restored = VideoEditorState(url: loaded.sourceSnapshotURL, sessionData: loaded)
    await restored.loadMetadata()
    try await VideoShareExport.withRenderedFile(state: restored) { output in
      XCTAssertFalse(output.path.hasPrefix(package.path))
      let video = AVURLAsset(url: output)
      let tracks = try await video.loadTracks(withMediaType: .audio)
      let duration = try await video.load(.duration)
      XCTAssertTrue(tracks.isEmpty)
      XCTAssertEqual(duration.seconds, 2, accuracy: 0.12)
    }
  }

  func testCancelledOrBrokenExportDoesNotSend() async throws {
    let state = VideoEditorState(url: URL(fileURLWithPath: "/nonexistent/ch93-missing.mov"))
    for cancel in [true, false] {
      let task = Task { @MainActor in
        try await VideoShareExport.withRenderedFile(state: state) { _ in XCTFail("Unexpected upload") }
      }
      if cancel { task.cancel() }
      do { try await task.value; XCTFail("Expected failure") } catch {}
    }
  }
}
