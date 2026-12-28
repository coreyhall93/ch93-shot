import AppKit
import Carbon.HIToolbox
import XCTest
@testable import CH93Shot

@MainActor
final class ScrollingCaptureHorizontalTests: XCTestCase {
  func testLeftAndRightPreserveEveryPixelInPreviewAndExport() async throws {
    let reference = try board(width: 1120, height: 360)
    for direction in [ScrollingCaptureDirection.left, .right] {
      let store = ScrollingCaptureStitcherStore(queue: DispatchQueue(label: "test.horizontal.capture"))
      let cache = ScrollingCapturePreviewTileCache()
      for index in 0...3 {
        let origin = (direction == .left ? 3 - index : index) * 160
        let view = try XCTUnwrap(reference.cropping(to: CGRect(x: origin, y: 0, width: 640, height: 360)))
        let result = await store.processFrame(
          generation: 1, image: view, direction: direction, maxOutputHeight: 3000,
          expectedSignedDeltaPixels: index == 0 ? nil : -160,
          allowsSettledPartialStep: false, requiresExpectedTravel: false, traceContext: .none
        )
        XCTAssertEqual(result.update?.acceptedFrameCount, index + 1)
        let snapshot = try XCTUnwrap(result.previewSnapshot)
        let preview = try XCTUnwrap(cache.render(snapshot: snapshot, maxPixelWidth: 1120, maxPixelHeight: 360))
        let visible = CGRect(x: direction == .left ? origin : 0, y: 0, width: 640 + index * 160, height: 360)
        assertPixels(preview, match: try XCTUnwrap(reference.cropping(to: visible)))
        if index == 3 {
          let thumbnail = try XCTUnwrap(cache.render(snapshot: snapshot, maxPixelWidth: 224, maxPixelHeight: 420))
          XCTAssertEqual(thumbnail.width, 224)
          XCTAssertEqual(thumbnail.height, 72)
        }
      }
      let result = await store.renderFinalMergedImage(generation: 1, expectedRevision: 4, traceContext: .none)
      assertPixels(try XCTUnwrap(result?.image), match: reference)
    }
  }

  func testFrozenColumnsAppearOnceAtTheirOriginalEdges() throws {
    let reference = try board(width: 720, height: 240, frozen: true)
    for direction in [ScrollingCaptureDirection.left, .right] {
      let stitcher = ScrollingCaptureStitcher(direction: direction)
      for index in 0...8 {
        let offset = (direction == .left ? 8 - index : index) * 40
        let frame = try board(width: 400, height: 240, offset: offset, frozen: true)
        if index == 0 {
          _ = try XCTUnwrap(stitcher.start(with: frame))
        } else {
          let update = try XCTUnwrap(stitcher.append(
            frame, maxOutputHeight: 2000, expectedSignedDeltaPixels: -40, renderMergedImage: false
          ))
          XCTAssertEqual(update.acceptedFrameCount, index + 1)
        }
      }
      assertPixels(try XCTUnwrap(stitcher.mergedImage()), match: reference)
    }
  }

  func testRetinaFrameUsesWidthForLimitAndKeepsTheStartingEdge() throws {
    let reference = try board(width: 2880, height: 1440)
    let stitcher = ScrollingCaptureStitcher(direction: .left)
    let first = try XCTUnwrap(reference.cropping(to: CGRect(x: 320, y: 0, width: 2560, height: 1440)))
    let next = try XCTUnwrap(reference.cropping(to: CGRect(x: 0, y: 0, width: 2560, height: 1440)))
    _ = try XCTUnwrap(stitcher.start(with: first))
    let update = try XCTUnwrap(stitcher.append(next, maxOutputHeight: 2720, expectedSignedDeltaPixels: -320))
    guard case .reachedHeightLimit = update.outcome else { return XCTFail("Expected a clipped final step") }
    let expected = try XCTUnwrap(reference.cropping(to: CGRect(x: 160, y: 0, width: 2720, height: 1440)))
    assertPixels(try XCTUnwrap(update.mergedImage), match: expected)
  }

  func testDefaultStillStitchesVertically() throws {
    let stitcher = ScrollingCaptureStitcher()
    let reference = try XCTUnwrap(TestImageFactory.texturedScrollingFrame(width: 280, height: 424, logicalYOffset: 0))
    let first = try XCTUnwrap(reference.cropping(to: CGRect(x: 0, y: 0, width: 280, height: 360)))
    let next = try XCTUnwrap(reference.cropping(to: CGRect(x: 0, y: 64, width: 280, height: 360)))
    _ = try XCTUnwrap(stitcher.start(with: first))
    let update = try XCTUnwrap(stitcher.append(next, maxOutputHeight: 1000, expectedSignedDeltaPixels: -64))
    assertPixels(try XCTUnwrap(update.mergedImage), match: reference)
  }

  func testDiagonalGesturesUseOnlyTheSelectedAxisAndRejectReversals() {
    XCTAssertEqual(ScrollingCaptureDirection.right.projectedDelta(x: -13, y: 2), -13)
    XCTAssertEqual(ScrollingCaptureDirection.left.projectedDelta(x: 13, y: -2), -13)
    XCTAssertNil(ScrollingCaptureDirection.left.projectedDelta(x: 2, y: -13))
    XCTAssertNil(ScrollingCaptureDirection.right.projectedDelta(x: 8, y: -8))
    XCTAssertNil(ScrollingCaptureDirection.down.projectedDelta(x: -13, y: 2))
    XCTAssertEqual(ScrollingCaptureDirection.down.projectedDelta(x: 2, y: -13), -13)

    let engine = ScrollingCaptureManualScrollEngine()
    engine.reset(lockedDirection: -1)
    for x: CGFloat in [16, -16] {
      let delta = ScrollingCaptureDirection.left.projectedDelta(x: x, y: 0)!
      let event = ScrollingCaptureScrollInputEvent(
        timestamp: x > 0 ? 1 : 2, deltaPoints: delta, hasPreciseDeltas: true, phase: .active, isSynthetic: false
      )
      XCTAssertEqual(engine.recordScrollEvent(event), x > 0)
    }
    XCTAssertFalse(engine.hasUnconsumedMotion)
  }

  func testAutoScrollPostsOnlyTheSelectedAxis() throws {
    let rect = CGRect(x: 0, y: 0, width: 800, height: 350)
    let tick = Int64(ScrollingCaptureAutoScrollPolicy.wheelDeltaY)
    for direction in [ScrollingCaptureDirection.down, .left, .right] {
      let event = try XCTUnwrap(direction.autoScrollEvent(source: nil))
      let x = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
      let y = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
      XCTAssertEqual(y, direction == .down ? tick : 0)
      XCTAssertEqual(x, direction == .left ? -tick : (direction == .right ? tick : 0))
      XCTAssertEqual(direction.viewportLength(rect), direction == .down ? 350 : 800)
      XCTAssertEqual(direction.projectedDelta(x: CGFloat(x), y: CGFloat(y)), CGFloat(tick))
    }
  }

  func testAutoScrollWaitsForLateralMovementEvenWhenRowAveragesStayConstant() async throws {
    func column(at x: Int) throws -> CGImage {
      let context = try XCTUnwrap(CGContext(
        data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
      ))
      context.setFillColor(gray: 0, alpha: 1)
      context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
      context.setFillColor(gray: 1, alpha: 1)
      context.fill(CGRect(x: x, y: 0, width: 6, height: 64))
      return try XCTUnwrap(context.makeImage())
    }
    let runner = ScrollingCaptureAutoScrollSettleRunner()
    let first = try column(at: 12)
    let second = try column(at: 4)
    for direction in [ScrollingCaptureDirection.right, .left, .down] {
      runner.reset(generation: 1, direction: direction)
      let before = await runner.signature(for: first, sequenceNumber: 1, generation: 1)
      let after = await runner.signature(for: second, sequenceNumber: 2, generation: 1)
      let moved = try XCTUnwrap(after).hasVerticalContentMotion(comparedTo: XCTUnwrap(before))
      XCTAssertEqual(moved, direction != .down)
    }
  }

  func testArrowKeysChooseDirectionOnlyBeforeCapture() throws {
    let model = ScrollingCaptureSessionModel(selectedRect: CGRect(x: 0, y: 0, width: 640, height: 360))
    XCTAssertEqual(model.direction, .down)
    let keys: [(Int, ScrollingCaptureDirection)] = [(kVK_LeftArrow, .left), (kVK_DownArrow, .down), (kVK_RightArrow, .right)]
    for (code, direction) in keys {
      let event = try XCTUnwrap(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(code)
      ))
      XCTAssertEqual(ScrollingCaptureSessionKey(event), .selectDirection(direction))
      model.selectDirection(direction)
      XCTAssertEqual(model.direction, direction)
    }
    model.setPhase(.capturing)
    model.selectDirection(.left)
    XCTAssertEqual(model.direction, .right)
    model.setStatus("", guidance: .scrollDownSteadily)
    XCTAssertEqual(model.selectionGuidance.title, ScrollingCaptureDirection.right.instruction)
  }

  // Generate the sheet directly in screen coordinates. The two fixed bands
  // are functions of viewport position; only the middle columns scroll.
  private func board(width: Int, height: Int, offset: Int = 0, frozen: Bool = false) throws -> CGImage {
    let context = try XCTUnwrap(CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    ))
    let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt32.self)
    for y in 0..<height {
      for x in 0..<width {
        let cell: Int
        if frozen, x < 50 {
          cell = (x &* 2_654_435_761) ^ ((y / 5) &* 40_503)
        } else if frozen, x >= width - 30 {
          cell = ((x - width + 30) &* 97_531) ^ ((y / 7) &* 2_246_822_519)
        } else {
          cell = ((x + offset) &* 73_856_093) ^ ((y / 6) &* 19_349_663)
        }
        let value = UInt32(cell % 200 + 28)
        pixels[y * width + x] = 0xff000000 | (value * 0x010101)
      }
    }
    return try XCTUnwrap(context.makeImage())
  }

  private func assertPixels(_ image: CGImage, match reference: CGImage, line: UInt = #line) {
    XCTAssertEqual(image.width, reference.width, line: line)
    XCTAssertEqual(image.height, reference.height, line: line)
    let actual = TestImageFactory.rgbaRows(of: image, rowCount: image.height)
    let expected = TestImageFactory.rgbaRows(of: reference, rowCount: reference.height)
    XCTAssertTrue(actual.elementsEqual(expected), "Pixels differ from the original sheet", line: line)
  }
}
