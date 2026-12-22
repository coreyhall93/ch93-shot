//
//  CH93ShotConfigurationPathsTests.swift
//  CH93ShotTests
//
//  Tests for user-managed TOML configuration paths.
//

import Darwin
import XCTest
@testable import CH93Shot

@MainActor
final class CH93ShotConfigurationPathsTests: XCTestCase {
  func testSuggestedConfigURLUsesProvidedHomeDirectory() {
    let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    let url = CH93ShotConfigurationPaths.suggestedConfigURL(homeDirectory: home)

    XCTAssertEqual(url.path, "/Users/example/.config/ch93shot/config.toml")
  }

  func testSuggestedConfigDirectoryURLUsesProvidedHomeDirectory() {
    let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    let url = CH93ShotConfigurationPaths.suggestedConfigDirectoryURL(homeDirectory: home)

    XCTAssertEqual(url.path, "/Users/example/.config/ch93shot")
  }

  func testCollapsingHomePathConvertsAbsolutePathToTilde() {
    let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    XCTAssertEqual(
      CH93ShotConfigurationPaths.collapsingHomePath("/Users/example/Desktop", homeDirectory: home),
      "~/Desktop"
    )
    XCTAssertEqual(
      CH93ShotConfigurationPaths.collapsingHomePath("/Users/example", homeDirectory: home),
      "~"
    )
    XCTAssertEqual(
      CH93ShotConfigurationPaths.collapsingHomePath("/tmp/ch93shot", homeDirectory: home),
      "/tmp/ch93shot"
    )
  }

  func testExpandedUserPathUsesProvidedHomeDirectory() {
    let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    XCTAssertEqual(
      CH93ShotConfigurationPaths.expandedUserPath("~/Desktop", homeDirectory: home),
      "/Users/example/Desktop"
    )
    XCTAssertEqual(
      CH93ShotConfigurationPaths.expandedUserPath("/tmp/ch93shot", homeDirectory: home),
      "/tmp/ch93shot"
    )
  }

  func testSuggestedConfigURLUsesAccountHomeDirectory() throws {
    guard
      let passwd = getpwuid(getuid()),
      let home = passwd.pointee.pw_dir
    else {
      throw XCTSkip("No POSIX home directory is available for the current user.")
    }

    let expectedHome = URL(fileURLWithPath: String(cString: home), isDirectory: true)
    let expectedURL = CH93ShotConfigurationPaths.suggestedConfigURL(homeDirectory: expectedHome)

    XCTAssertEqual(CH93ShotConfigurationService.shared.suggestedConfigURL.path, expectedURL.path)
  }
}
