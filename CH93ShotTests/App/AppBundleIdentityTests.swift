import XCTest
@testable import CH93Shot

@MainActor
final class AppBundleIdentityTests: XCTestCase {
  func testDevelopmentBuildAcceptsNormalIdentityUsedByInstalledApp() async {
    XCTAssertTrue(AppBundleIdentity.matches("com.coreyhall.ch93shot", debugBuild: true))
  }

  func testDevelopmentBuildAcceptsSeparateDebugIdentity() async {
    XCTAssertTrue(AppBundleIdentity.matches("com.coreyhall.ch93shot.debug", debugBuild: true))
  }

  func testReleaseBuildRequiresReleaseIdentity() async {
    XCTAssertTrue(AppBundleIdentity.matches("com.coreyhall.ch93shot", debugBuild: false))
    XCTAssertFalse(AppBundleIdentity.matches("com.coreyhall.ch93shot.debug", debugBuild: false))
  }

  func testNeitherBuildAcceptsMissingOrUnrelatedIdentity() async {
    for debugBuild in [true, false] {
      for identifier in [nil, "", "com.example.ch93shot", "com.coreyhall.ch93shot.debug.other"] as [String?] {
        XCTAssertFalse(AppBundleIdentity.matches(identifier, debugBuild: debugBuild))
      }
    }
  }

  func testCurrentBuildUsesItsConfiguredDefault() async {
    XCTAssertTrue(AppBundleIdentity.matches(AppBundleIdentity.expected))
  }
}
