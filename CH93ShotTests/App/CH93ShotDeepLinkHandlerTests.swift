//
//  CH93ShotDeepLinkHandlerTests.swift
//  CH93ShotTests
//
//  Unit tests for ch93shot:// automation URL parsing.
//

import XCTest
@testable import CH93Shot

final class CH93ShotDeepLinkHandlerTests: XCTestCase {

  func testCanonicalRoutesParseExpectedActions() throws {
    let cases: [(String, CH93ShotDeepLinkAction)] = [
      ("ch93shot://capture/fullscreen", .captureFullscreen),
      ("ch93shot://capture/area", .captureArea),
      ("ch93shot://capture/repeat-area", .captureRepeatArea),
      ("ch93shot://capture/delayed", .captureDelayed),
      ("ch93shot://capture/delayed-fullscreen", .captureDelayedFullscreen),
      ("ch93shot://capture/application", .captureApplication),
      ("ch93shot://capture/area-annotate", .captureAreaAnnotate),
      ("ch93shot://capture/scrolling", .captureScrolling),
      ("ch93shot://capture/ocr", .captureOCR),
      ("ch93shot://capture/translate", .captureTranslate),
      ("ch93shot://capture/smart-element", .captureSmartElement),
      ("ch93shot://capture/object-cutout", .captureObjectCutout),
      ("ch93shot://record/screen", .recordScreen),
      ("ch93shot://record/application", .recordApplication),
      ("ch93shot://open/annotate", .openAnnotate),
      ("ch93shot://open/combine", .openCombine([])),
      ("ch93shot://open/video-editor", .openVideoEditor),
      ("ch93shot://open/cloud-uploads", .openCloudUploads),
      ("ch93shot://open/history", .openHistory),
      ("ch93shot://restore-recently-closed", .restoreLastClosed),
      ("ch93shot://tools/pick-color", .pickColor),
      ("ch93shot://pick-color", .pickColor),
      ("ch93shot://color-picker", .pickColor),
      ("ch93shot://tools/measure", .measureScreen),
      ("ch93shot://tools/ruler", .measureScreen),
      ("ch93shot://screen-ruler", .measureScreen),
      ("ch93shot://show/shortcuts", .showShortcuts),
      ("ch93shot://settings", .openSettings(nil)),
    ]

    for (urlString, expectedAction) in cases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), expectedAction, urlString)
    }
  }

  func testDelayedFullscreenAliasesParseExpectedAction() throws {
    let aliases = [
      "ch93shot://delayed-fullscreen",
      "ch93shot://capture-delayed-fullscreen",
      "ch93shot://screenshot/delayed-fullscreen",
    ]

    for urlString in aliases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), .captureDelayedFullscreen, urlString)
    }
  }

  func testDelayedCaptureModeQuerySelectsFullscreen() throws {
    let fullscreen = try XCTUnwrap(URL(string: "ch93shot://capture/delayed?mode=fullscreen"))
    XCTAssertEqual(CH93ShotDeepLinkAction(url: fullscreen), .captureDelayedFullscreen)

    let area = try XCTUnwrap(URL(string: "ch93shot://capture/delayed?mode=area"))
    XCTAssertEqual(CH93ShotDeepLinkAction(url: area), .captureDelayed)

    let uppercase = try XCTUnwrap(URL(string: "ch93shot://screenshot/delayed?mode=FULLSCREEN"))
    XCTAssertEqual(CH93ShotDeepLinkAction(url: uppercase), .captureDelayedFullscreen)
  }

  func testRepeatAreaAliasesParseExpectedAction() throws {
    let aliases = [
      "ch93shot://repeat-area",
      "ch93shot://capture-repeat-area",
      "ch93shot://screenshot/repeat-area",
    ]

    for urlString in aliases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), .captureRepeatArea, urlString)
    }
  }

  func testCombineAliasesParseExpectedAction() throws {
    let aliases = [
      "ch93shot://combine",
      "ch93shot://combine-images",
      "ch93shot://open-combine",
    ]

    for urlString in aliases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), .openCombine([]), urlString)
    }
  }

  func testCombineRouteParsesRepeatedFileParameters() throws {
    var components = try XCTUnwrap(URLComponents(string: "ch93shot://open/combine"))
    components.queryItems = [
      URLQueryItem(name: "file", value: "/tmp/first image.png"),
      URLQueryItem(name: "file", value: "file:///tmp/second.jpg"),
      URLQueryItem(name: "ignored", value: "/tmp/not-used.png"),
    ]

    let url = try XCTUnwrap(components.url)
    XCTAssertEqual(
      CH93ShotDeepLinkAction(url: url),
      .openCombine([
        URL(fileURLWithPath: "/tmp/first image.png"),
        URL(fileURLWithPath: "/tmp/second.jpg"),
      ])
    )
  }

  func testApplicationCaptureAliasesParseExpectedAction() throws {
    let aliases = [
      "ch93shot://capture/window",
      "ch93shot://application-capture",
      "ch93shot://window-capture",
      "ch93shot://screenshot/window",
    ]

    for urlString in aliases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), .captureApplication, urlString)
    }
  }

  func testApplicationRecordingAliasesParseExpectedAction() throws {
    let aliases = [
      "ch93shot://record/window",
      "ch93shot://application-recording",
      "ch93shot://window-recording",
      "ch93shot://recording/window",
    ]

    for urlString in aliases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), .recordApplication, urlString)
    }
  }

  func testSettingsTabRoutesParseExpectedTabs() throws {
    let cases: [(String, PreferencesTab)] = [
      ("general", .general),
      ("menubar", .menuBar),
      ("menu-bar", .menuBar),
      ("capture", .capture),
      ("annotate", .annotate),
      ("quick-access", .quickAccess),
      ("history", .history),
      ("shortcuts", .shortcuts),
      ("permissions", .permissions),
      ("cloud", .cloud),
      ("command-line", .commandLine),
      ("cli", .commandLine),
      ("advanced", .advanced),
      ("about", .about),
    ]

    for (tabName, expectedTab) in cases {
      let queryURL = try XCTUnwrap(URL(string: "ch93shot://settings?tab=\(tabName)"))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: queryURL), .openSettings(expectedTab), tabName)

      let pathURL = try XCTUnwrap(URL(string: "ch93shot://settings/\(tabName)"))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: pathURL), .openSettings(expectedTab), tabName)
    }
  }

  func testAutomationRunRoutesParseReference() throws {
    let id = UUID()
    let cases: [(String, CH93ShotDeepLinkAction)] = [
      ("ch93shot://automation/run?id=\(id.uuidString)", .runAutomation(.id(id))),
      ("ch93shot://automations/run?id=\(id.uuidString.lowercased())", .runAutomation(.id(id))),
      ("ch93shot://workflow/run?name=Cloud%20Share", .runAutomation(.name("Cloud Share"))),
      ("ch93shot://automation/run?id=\(id.uuidString)&name=Other", .runAutomation(.id(id))),
      ("ch93shot://automation/run?name=Quick%20Copy&file=/etc/hosts", .runAutomation(.name("Quick Copy"))),
      ("ch93shot://automations", .openSettings(.automations)),
    ]
    for (urlString, expected) in cases {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertEqual(CH93ShotDeepLinkAction(url: url), expected, urlString)
    }

    let withFile = try XCTUnwrap(URL(string: "ch93shot://automation/run?name=Quick&file=/etc/hosts"))
    XCTAssertTrue(CH93ShotDeepLinkAction.hasFileParameter(withFile), "file= is detected so it can be logged and ignored")
    XCTAssertNil(CH93ShotDeepLinkAction(url: try XCTUnwrap(URL(string: "ch93shot://automation/run"))), "A reference is required")
  }

  func testUnsupportedRoutesReturnNil() throws {
    let urls = [
      "https://capture/area",
      "ch93shot://",
      "ch93shot://capture/unknown",
      "ch93shot://record/stop",
      "ch93shot://open/unknown",
    ]

    for urlString in urls {
      let url = try XCTUnwrap(URL(string: urlString))
      XCTAssertNil(CH93ShotDeepLinkAction(url: url), urlString)
    }
  }

  func testDeepLinkHandlerChecksUrlSchemeEnabled() throws {
    let defaults = UserDefaults.standard
    let originalValue = defaults.object(forKey: PreferencesKeys.urlSchemeEnabled)
    defer {
      if let originalValue {
        defaults.set(originalValue, forKey: PreferencesKeys.urlSchemeEnabled)
      } else {
        defaults.removeObject(forKey: PreferencesKeys.urlSchemeEnabled)
      }
    }

    defaults.set(false, forKey: PreferencesKeys.urlSchemeEnabled)
    let viewModel = ScreenCaptureViewModel()
    let handler = CH93ShotDeepLinkHandler(screenCaptureViewModel: viewModel)
    let url = try XCTUnwrap(URL(string: "ch93shot://capture/fullscreen"))
    handler.handle(url)
  }
}
