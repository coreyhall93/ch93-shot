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
}
