import XCTest
import SwiftUI
@testable import CH93Shot

final class TextAreaMaskTests: XCTestCase {
  @MainActor func testClipsToSelectionInImagePointsAndUsesSolidFill() throws {
    let area = CGRect(x: 20, y: 10, width: 50, height: 70)
    let lines = TextAreaMasks.boxes([
      CGRect(x: 0.1, y: 0.3, width: 0.2, height: 0.1),
      CGRect(x: 0.8, y: 0.1, width: 0.1, height: 0.1)
    ], size: CGSize(width: 200, height: 100), area: area)
    XCTAssertEqual(lines, [CGRect(x: 20, y: 28, width: 42, height: 14)])
    let mask = TextAreaMasks.mask(try XCTUnwrap(lines.first))
    XCTAssertEqual(mask.properties.opacity, 1)
    XCTAssertEqual(mask.properties.fillColor, .black)
  }

  @MainActor func testVisionPicksOnlySelectedLineAtRetinaScale() throws {
    let size = CGSize(width: 640, height: 320)
    let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 640,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0))
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(origin: .zero, size: size).fill()
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black]
    ("PRIVATE TEXT" as NSString).draw(at: CGPoint(x: 320, y: 220), withAttributes: attributes)
    ("PUBLIC TEXT" as NSString).draw(at: CGPoint(x: 40, y: 20), withAttributes: attributes)
    NSGraphicsContext.restoreGraphicsState()
    let area = CGRect(x: 280, y: 180, width: 340, height: 115)
    let masks = TextAreaMasks.detect(try XCTUnwrap(rep.cgImage), size: size, area: area)
    XCTAssertTrue(masks.contains { $0.contains(CGPoint(x: 372, y: 240)) })
    XCTAssertTrue(masks.allSatisfy { area.contains($0) })
  }
}
