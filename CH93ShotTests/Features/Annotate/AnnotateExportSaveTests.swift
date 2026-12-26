//
//  AnnotateExportSaveTests.swift
//  CH93ShotTests
//
//  Characterization tests for AnnotateExporter render + save paths.
//  ALWAYS-RUN: renderFinalImage non-nil + dims (NO pixel equality — retina
//  pixel fidelity is already covered in AnnotateCoreTests), saveToOriginal /
//  saveToFile writing to a temp dir. CI-SKIP: saveAs (NSSavePanel),
//  copyToClipboard (NSPasteboard).
//

import AppKit
import CoreGraphics
import XCTest
@testable import CH93Shot

@MainActor
final class AnnotateExportSaveTests: XCTestCase {
  private static var retainedAnnotateStates: [AnnotateState] = []

  private var tempDir: URL!

  override func setUp() {
    super.setUp()
    tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("CH93ShotTests_ExportSave_\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: tempDir)
    tempDir = nil
    super.tearDown()
  }

  private func makeAnnotateState() -> AnnotateState {
    let state = AnnotateState()
    Self.retainedAnnotateStates.append(state)
    return state
  }

  private func makeImage(width: Int, height: Int) throws -> NSImage {
    let cgImage = try XCTUnwrap(TestImageFactory.solidColor(width: width, height: height))
    return NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
  }

  // MARK: - renderFinalImage (dims only)

  func testRenderFinalImageReturnsNonNilImageMatchingSourceDimensions() throws {
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 200, height: 120))

    let rendered = try XCTUnwrap(AnnotateExporter.renderFinalImage(state: state))

    // Default state: no crop, backgroundStyle == .none (padding 0), 1x image.
    // Point-size equals source point-size; pixel dims equal source pixel dims.
    XCTAssertEqual(rendered.size.width, 200, accuracy: 0.0001)
    XCTAssertEqual(rendered.size.height, 120, accuracy: 0.0001)

    let renderedCG = try XCTUnwrap(AnnotateExporter.bestCGImage(from: rendered))
    XCTAssertEqual(renderedCG.width, 200)
    XCTAssertEqual(renderedCG.height, 120)
  }

  func testRenderFinalImageReturnsNilWhenNoSourceImage() {
    let state = makeAnnotateState()
    XCTAssertNil(AnnotateExporter.renderFinalImage(state: state))
  }

  func testRenderFinalImageWithAnnotationsKeepsSourceDimensions() throws {
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 160, height: 160))
    state.annotations = [
      AnnotationItem(
        type: .rectangle,
        bounds: CGRect(x: 10, y: 10, width: 40, height: 40),
        properties: AnnotationProperties()
      )
    ]

    let rendered = try XCTUnwrap(AnnotateExporter.renderFinalImage(state: state))
    XCTAssertEqual(rendered.size.width, 160, accuracy: 0.0001)
    XCTAssertEqual(rendered.size.height, 160, accuracy: 0.0001)
  }

  func testRenderFinalImageUsesCombinedBoundsGapAndPadding() throws {
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 200, height: 100))
    // The gap spaces images as they are placed; placed images then stay put.
    state.setCombineGap(10)
    state.importImage(try makeImage(width: 100, height: 100))
    state.padding = 24

    let rendered = try XCTUnwrap(AnnotateExporter.renderFinalImage(state: state))

    XCTAssertEqual(rendered.size.width, 358, accuracy: 0.001)
    XCTAssertEqual(rendered.size.height, 148, accuracy: 0.001)
  }

  // MARK: - saveToOriginal (writes to state.sourceURL)

  func testSavingEditsPreservesOnlyExistingScreenshotMarkers() async throws {
    let state = makeAnnotateState()
    let url = tempDir.appendingPathComponent("source.png")
    let image = try makeImage(width: 80, height: 60)
    state.loadImage(image, url: url)
    try XCTUnwrap(AnnotateExporter.imageData(from: image, for: "png")).write(to: url)

    XCTAssertTrue(AnnotateExporter.saveToOriginal(state: state))
    XCTAssertNil(ScreenshotMarker.read(at: url))

    ScreenshotMarker.mark(at: url)
    let marker = try XCTUnwrap(ScreenshotMarker.read(at: url))
    XCTAssertTrue(AnnotateExporter.saveToOriginal(state: state))
    XCTAssertEqual(ScreenshotMarker.read(at: url), marker)
    XCTAssertTrue(AnnotateExporter.saveToFile(image: image, state: state))
    XCTAssertEqual(ScreenshotMarker.read(at: url), marker)
    let saved = await AnnotateExporter.saveToFileOffMain(image: image, sourceURL: url)
    XCTAssertTrue(saved)
    XCTAssertEqual(ScreenshotMarker.read(at: url), marker)
  }

  func testSaveToOriginalWritesReadableFileAndReturnsTrue() throws {
    let state = makeAnnotateState()
    let url = tempDir.appendingPathComponent("capture.png")
    state.loadImage(try makeImage(width: 80, height: 60), url: url)

    let didSave = AnnotateExporter.saveToOriginal(state: state)

    XCTAssertTrue(didSave)
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    let reloaded = try XCTUnwrap(NSImage(contentsOf: url))
    XCTAssertGreaterThan(reloaded.size.width, 0)
    XCTAssertGreaterThan(reloaded.size.height, 0)
  }

  func testSaveToOriginalReturnsFalseWhenNoSourceURL() throws {
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 40, height: 40))  // no URL

    XCTAssertFalse(AnnotateExporter.saveToOriginal(state: state))
  }

  // MARK: - saveToFile (writes pre-rendered image to state.sourceURL)

  func testSaveToFileWritesRenderedImageToTempURLAndReturnsTrue() throws {
    let state = makeAnnotateState()
    let url = tempDir.appendingPathComponent("background-save.png")
    state.loadImage(try makeImage(width: 100, height: 100), url: url)
    let rendered = AnnotateExporter.renderFinalImage(state: state)

    let didSave = AnnotateExporter.saveToFile(image: rendered, state: state)

    XCTAssertTrue(didSave)
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    let reloaded = try XCTUnwrap(NSImage(contentsOf: url))
    XCTAssertGreaterThan(reloaded.size.width, 0)
  }

  func testSaveToFileReturnsFalseWhenImageIsNil() throws {
    let state = makeAnnotateState()
    let url = tempDir.appendingPathComponent("noimage.png")
    state.loadImage(try makeImage(width: 40, height: 40), url: url)

    XCTAssertFalse(AnnotateExporter.saveToFile(image: nil, state: state))
  }

  func testSaveToFileReturnsFalseWhenNoSourceURL() throws {
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 40, height: 40))  // no URL
    let rendered = AnnotateExporter.renderFinalImage(state: state)

    XCTAssertFalse(AnnotateExporter.saveToFile(image: rendered, state: state))
  }

  // MARK: - Cloud uploads

  func testCloudUploadDoesNotSendOriginalWhenRenderFails() async throws {
    let state = makeAnnotateState()
    let source = tempDir.appendingPathComponent("capture.png")
    let original = try XCTUnwrap(AnnotateExporter.imageData(from: makeImage(width: 40, height: 40), for: "png"))
    try original.write(to: source)
    state.sourceURL = source
    state.hasUnsavedChanges = true

    try await assertUploadPreparationFails(state)
    XCTAssertEqual(try Data(contentsOf: source), original)
  }

  func testCloudReuploadDoesNotSendOrCommitWhenSourceWriteFails() async throws {
    let state = makeAnnotateState()
    let source = tempDir.appendingPathComponent("directory.png", isDirectory: true)
    try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
    try Data([1]).write(to: source.appendingPathComponent("child"))
    state.loadImage(try makeImage(width: 40, height: 40), url: source)
    state.cloudKey = "previous"
    state.hasUnsavedChanges = true

    try await assertUploadPreparationFails(state)
    XCTAssertEqual(state.cloudKey, "previous")
  }

  private func assertUploadPreparationFails(_ state: AnnotateState) async throws {
    do {
      _ = try await AnnotateExporter.uploadRenderedImage(state: state, onSaved: { _, _ in
        XCTFail("A failed export must not commit the session")
      }) { _, _ in
        XCTFail("A failed export must never reach the provider")
        throw CloudError.notConfigured
      }
      XCTFail("No share link should be returned")
    } catch AnnotateExporter.CloudExportError.preparationFailed {
      XCTAssertTrue(state.hasUnsavedChanges)
    }
  }

  func testCloudReuploadUsesSavedRenderEvenIfSourceIsReplaced() async throws {
    let state = makeAnnotateState()
    let source = tempDir.appendingPathComponent("capture.png")
    let original = try XCTUnwrap(AnnotateExporter.imageData(from: makeImage(width: 40, height: 40), for: "png"))
    try original.write(to: source)
    state.loadImage(try makeImage(width: 40, height: 40), url: source)
    state.cropRect = CGRect(x: 0, y: 0, width: 20, height: 20)
    state.cloudKey = "previous"
    var staged: URL?
    var didSave = false
    let link = try XCTUnwrap(URL(string: "https://example.invalid/new"))
    let result = try await AnnotateExporter.uploadRenderedImage(state: state, onSaved: { _, url in
      XCTAssertEqual(url, source)
      didSave = true
    }) { url, oldKey in
      XCTAssertTrue(didSave)
      XCTAssertEqual(oldKey, "previous")
      XCTAssertEqual(url.lastPathComponent, source.lastPathComponent)
      staged = url
      let saved = try Data(contentsOf: source)
      XCTAssertNotEqual(saved, original)
      try original.write(to: source, options: .atomic)
      await Task.yield()
      XCTAssertEqual(try Data(contentsOf: url), saved)
      return CloudUploadResult(publicURL: link, key: "new", fileSize: Int64(saved.count), uploadedAt: Date())
    }
    XCTAssertEqual(result.publicURL, link)
    XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(staged).path))
  }

  func testManualCombinePreservesSourceAndCleansUpOnUploadFailure() async throws {
    let state = makeAnnotateState()
    let source = tempDir.appendingPathComponent("picked.png")
    let original = Data([1, 2, 3])
    try original.write(to: source)
    state.loadImage(try makeImage(width: 40, height: 40), url: source)
    state.isManualImportSession = true
    state.importImage(try makeImage(width: 40, height: 40))
    var staged: URL?
    do {
      _ = try await AnnotateExporter.uploadRenderedImage(state: state, onSaved: { _, _ in
        XCTFail("Manual combine must not commit to the picked file")
      }) { url, _ in
        staged = url
        XCTAssertNotNil(NSImage(contentsOf: url))
        throw CloudError.notConfigured
      }
      XCTFail("Expected provider error")
    } catch CloudError.notConfigured {
      XCTAssertEqual(try Data(contentsOf: source), original)
      XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(staged).path))
    }
  }

  // MARK: - CI-SKIP (NSPasteboard / NSSavePanel)

  // copyToClipboard mutates the shared NSPasteboard (process-global, nondeterministic
  // under parallel CI). Local-only smoke test: must not crash.
  func testCopyToClipboardRunsWithoutCrashing() throws {
    try skipIfRunningInCI("copyToClipboard touches shared NSPasteboard")
    let state = makeAnnotateState()
    state.loadImage(try makeImage(width: 50, height: 50))

    AnnotateExporter.copyToClipboard(state: state)
    // No return value; success = no crash + a non-nil render underneath.
    XCTAssertNotNil(AnnotateExporter.renderFinalImage(state: state))
  }

  // saveAs presents a modal NSSavePanel; there is no headless path, so this is
  // documented as CI-SKIP and intentionally not driven (would block on the panel).
  func testSaveAsIsCoveredByManualInteractionOnly() throws {
    try skipIfRunningInCI("saveAs presents a modal NSSavePanel (no headless path)")
    // Intentionally not invoked: AnnotateExporter.saveAs(state:) opens a modal
    // panel that cannot be dismissed in an automated run. Placeholder to record
    // the CI-SKIP classification without hanging the suite.
    XCTAssertTrue(true)
  }
}
