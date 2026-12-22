//
//  QuickAccessPinOpacityTests.swift
//  CH93ShotTests
//
//  Tests for pinned screenshot opacity control and auto-upload automation helpers.
//

import AppKit
import XCTest
@testable import CH93Shot

@MainActor
final class QuickAccessPinOpacityTests: XCTestCase {

  func testPinOpacity_clampsAndResets() {
    let image = NSImage(size: NSSize(width: 200, height: 120))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pin.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 200, height: 120)
    )

    XCTAssertEqual(state.opacity, 1.0)
    XCTAssertEqual(state.opacityPercent, 100)

    state.setOpacityPercent(50)
    XCTAssertEqual(state.opacity, 0.5, accuracy: 0.0001)
    XCTAssertEqual(state.opacityPercent, 50)

    state.updateOpacity(0.05)
    XCTAssertEqual(state.opacity, QuickAccessPinWindowState.minimumOpacity, accuracy: 0.0001)
    XCTAssertEqual(state.opacityPercent, 20)

    state.updateOpacity(2.5)
    XCTAssertEqual(state.opacity, QuickAccessPinWindowState.maximumOpacity, accuracy: 0.0001)
    XCTAssertEqual(state.opacityPercent, 100)

    state.updateOpacity(.nan)
    XCTAssertEqual(state.opacityPercent, 100)

    state.setOpacityPercent(75)
    state.resetOpacity()
    XCTAssertEqual(state.opacityPercent, 100)
  }

  func testAutomationStore_autoUploadToggleUpdatesSystemDefault() {
    let suiteName = "QuickAccessPinOpacityTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = AutomationStore(defaults: defaults)
    XCTAssertFalse(store.isAutoUploadEnabled(for: .screenshot))
    XCTAssertFalse(store.isAutoUploadEnabled(for: .recording))

    store.setAutoUpload(true, for: .screenshot)
    XCTAssertTrue(store.isAutoUploadEnabled(for: .screenshot))
    XCTAssertFalse(store.isAutoUploadEnabled(for: .recording))

    let actions = store.defaultAutomation(for: .screenshot).activeActions.map(\.kind)
    XCTAssertTrue(actions.contains(.upload))
    XCTAssertTrue(actions.contains(.copyLink))

    store.setAutoUpload(false, for: .screenshot)
    XCTAssertFalse(store.isAutoUploadEnabled(for: .screenshot))
    let clearedActions = store.defaultAutomation(for: .screenshot).activeActions.map(\.kind)
    XCTAssertFalse(clearedActions.contains(.upload))
    XCTAssertFalse(clearedActions.contains(.copyLink))
  }
}
