//
//  ShareableContentQueryTests.swift
//  CH93ShotTests
//
//  Own-application lookup for on-screen-only shareable content (issue #838).
//  `SCShareableContent` cannot be constructed in tests, so the lookup rule is
//  covered through its generic core.
//

@testable import CH93Shot
import XCTest

final class ShareableContentQueryTests: XCTestCase {
  func testListedMatchDoesNotQueryFallback() async {
    var fallbackQueries = 0

    let result = await ShareableContentQuery.matches(
      in: ["finder", "ch93shot"],
      where: { $0 == "ch93shot" },
      otherwiseSearching: {
        fallbackQueries += 1
        return []
      }
    )

    XCTAssertEqual(result, ["ch93shot"])
    XCTAssertEqual(fallbackQueries, 0)
  }

  func testUnlistedAppIsTakenFromFallback() async {
    let result = await ShareableContentQuery.matches(
      in: ["finder"],
      where: { $0 == "ch93shot" },
      otherwiseSearching: { ["dock", "ch93shot"] }
    )

    XCTAssertEqual(result, ["ch93shot"])
  }

  func testAppMissingEverywhereYieldsNothing() async {
    let result = await ShareableContentQuery.matches(
      in: ["finder"],
      where: { $0 == "ch93shot" },
      otherwiseSearching: { ["dock"] }
    )

    XCTAssertEqual(result, [])
  }

  func testFallbackErrorPropagates() async {
    struct QueryFailed: Error {}

    do {
      _ = try await ShareableContentQuery.matches(
        in: [String](),
        where: { _ in true },
        otherwiseSearching: { throw QueryFailed() }
      )
      XCTFail("expected the fallback error")
    } catch {
      XCTAssertTrue(error is QueryFailed)
    }
  }
}
