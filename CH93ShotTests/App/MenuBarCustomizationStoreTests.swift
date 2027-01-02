//
//  MenuBarCustomizationStoreTests.swift
//  CH93ShotTests
//
//  Unit tests for menu bar item order/visibility and icon style persistence.
//

import XCTest
@testable import CH93Shot

@MainActor
final class MenuBarCustomizationStoreTests: XCTestCase {
  // Keep MainActor ObservableObjects alive for the test process; XCTest scope
  // cleanup can crash while deinitializing app-level observable stores.
  private static var retainedStores: [MenuBarCustomizationStore] = []

  func testDefaultMenuAndIcon() {
    let store = makeStore(defaults: makeIsolatedDefaults())
    XCTAssertEqual(store.itemOrder, MenuBarItemKind.allCases)
    XCTAssertEqual(store.hiddenItems, MenuBarItemKind.defaultHidden)
    XCTAssertEqual(store.iconStyle, .default)
    XCTAssertTrue(store.showItemIcons)
    let groups = store.sections(hasAutomations: true)
    XCTAssertEqual(groups, MenuBarItemGroup.allCases.map { group in
      MenuBarItemKind.defaultOrder(for: group).filter { !MenuBarItemKind.defaultHidden.contains($0) }
    }.filter { !$0.isEmpty })
    XCTAssertFalse(store.sections(hasAutomations: false).joined().contains(.automations))
  }

  func testSpecialtyCommandsCanBeAddedAndSurviveRelaunch() {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)
    let initial = store.sections(hasAutomations: false)
    XCTAssertTrue(store.visibleItems.contains(.captureArea))
    XCTAssertTrue(store.visibleItems.contains(.recordScreen))
    XCTAssertFalse(store.visibleItems.contains(.restartOnboarding))
    XCTAssertFalse(store.visibleItems.contains(.captureApplication))
    store.insert(.captureApplication, after: .captureArea)
    let restored = makeStore(defaults: defaults)
    XCTAssertTrue(restored.visibleItems.contains(.captureApplication))
    restored.resetLayout()
    XCTAssertEqual(restored.sections(hasAutomations: false), initial)
  }

  func testLegacyOrderKeepsPreviouslyDisplayedGroupsAndIgnoresUnknownAndRepeatedIDs() {
    let defaults = makeIsolatedDefaults()
    defaults.set(["editVideo", "unknown", "captureArea", "captureArea"], forKey: PreferencesKeys.menuBarItemOrder)
    defaults.set(["quit", "preferences", "openHistory"], forKey: PreferencesKeys.menuBarHiddenItems)
    defaults.set(false, forKey: PreferencesKeys.menuBarShowItemIcons)
    let store = makeStore(defaults: defaults)
    XCTAssertEqual(store.itemOrder.first, .captureArea)
    XCTAssertEqual(store.itemOrder.count, MenuBarItemKind.allCases.count)
    XCTAssertEqual(store.sections(hasAutomations: false)[2].first, .editVideo)
    XCTAssertEqual(store.hiddenItems, [.openHistory, .manageAutomations, .reportProblem])
    XCTAssertFalse(store.showItemIcons)
  }

  func testMoveAcrossSectionsWhileHiddenAndConditionalItemsStayOutOfIndexMath() throws {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)
    store.setHidden(.captureArea, hidden: true)
    let displayed = store.sections(hasAutomations: false).flatMap { $0 }
    let index = try XCTUnwrap(displayed.firstIndex(of: .openHistory))
    store.move(from: IndexSet(integer: index), to: 0, in: displayed)
    let reloaded = makeStore(defaults: defaults)
    XCTAssertEqual(reloaded.sections(hasAutomations: false).flatMap { $0 }, [.openHistory] + displayed.filter { $0 != .openHistory })
    XCTAssertTrue(reloaded.visibleItems.contains(.automations))
    XCTAssertFalse(reloaded.visibleItems.contains(.captureArea))
    let original = reloaded.itemOrder
    reloaded.move(from: [0], to: 2, in: displayed)
    reloaded.move(from: [999], to: 0, in: reloaded.visibleItems)
    XCTAssertEqual(reloaded.itemOrder, original)
  }

  func testMoveMultipleRowsDownAndAddAfterSelectionOnlyOnce() {
    let store = makeStore(defaults: makeIsolatedDefaults())
    let rows = store.visibleItems
    store.move(from: [0, 1], to: rows.count, in: rows)
    XCTAssertEqual(store.visibleItems, Array(rows.dropFirst(2)) + rows.prefix(2))
    store.insert(.reportProblem, after: .recordScreen)
    store.insert(.reportProblem, after: nil)
    XCTAssertEqual(store.visibleItems.firstIndex(of: .reportProblem), store.visibleItems.firstIndex(of: .recordScreen).map { $0 + 1 })
    XCTAssertEqual(store.visibleItems.filter { $0 == .reportProblem }.count, 1)
  }

  func testRenameRemoveAndRestorePersistsWithoutChangingTheCommand() {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)
    store.rename(.captureArea, to: "  Quick\nshot\t ")
    store.setHidden(.captureArea, hidden: true)
    let restored = makeStore(defaults: defaults)
    XCTAssertFalse(restored.visibleItems.contains(.captureArea))
    restored.insert(.captureArea, after: .openHistory)
    XCTAssertEqual(restored.title(for: .captureArea), "Quick shot")
    restored.rename(.captureArea, to: String(repeating: "🙂", count: 90))
    XCTAssertEqual(restored.title(for: .captureArea).count, 64)
    restored.rename(.captureArea, to: "  ")
    XCTAssertEqual(restored.title(for: .captureArea), MenuBarItemKind.captureArea.settingsTitle)
    XCTAssertNil(restored.titles[.captureArea])
  }

  func testEmptyMenuAndEmptySectionsCanBeRebuilt() {
    let store = makeStore(defaults: makeIsolatedDefaults())
    for item in store.visibleItems { store.setHidden(item, hidden: true) }
    XCTAssertTrue(store.sections(hasAutomations: false).isEmpty)
    store.insert(.openHistory, after: nil)
    store.insert(.captureArea, after: .openHistory)
    store.toggleDivider(before: .captureArea)
    XCTAssertEqual(store.sections(hasAutomations: false), [[.openHistory], [.captureArea]])
    store.toggleDivider(before: .captureArea)
    XCTAssertEqual(store.sections(hasAutomations: false), [[.openHistory, .captureArea]])
  }

  func testSortUsesVisibleNamesAndLayoutResetPreservesIconChoice() {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)
    store.setIconStyle(.scissors)
    store.setShowItemIcons(false)
    store.rename(.openHistory, to: "AAAA")
    store.setHidden(.captureArea, hidden: true)
    store.sortByName()
    let sorted = makeStore(defaults: defaults)
    XCTAssertTrue(sorted.dividers.isEmpty)
    XCTAssertFalse(sorted.visibleItems.contains(.captureArea))
    let names = sorted.visibleItems.map { sorted.title(for: $0) }
    XCTAssertEqual(names, names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    sorted.resetLayout()
    XCTAssertEqual(sorted.itemOrder, MenuBarItemKind.allCases)
    XCTAssertEqual(sorted.hiddenItems, MenuBarItemKind.defaultHidden)
    XCTAssertTrue(sorted.titles.isEmpty)
    XCTAssertEqual(sorted.iconStyle, .scissors)
    XCTAssertFalse(sorted.showItemIcons)
    sorted.resetToDefaults()
    XCTAssertTrue(sorted.showItemIcons)
    XCTAssertEqual(sorted.iconStyle, .default)
  }

  func testNativeMenuUsesCustomLabelsWithoutChangingShortcutsOrTargets() throws {
    let store = makeStore(defaults: makeIsolatedDefaults())
    let controller = AppStatusBarController.shared
    let original = controller.makeStatusMenu(hasPermission: true, layout: store)
    let area = try XCTUnwrap(original.item(withTitle: store.title(for: .captureArea)))
    XCTAssertTrue(area.isEnabled)
    XCTAssertNotNil(area.image)
    store.rename(.captureArea, to: "Screenshot")
    store.setHidden(.allInOne, hidden: true)
    store.insert(.reportProblem, after: .captureArea)
    let menu = controller.makeStatusMenu(hasPermission: false, layout: store)
    let updated = try XCTUnwrap(menu.items.first)
    XCTAssertEqual(updated.title, "Screenshot")
    XCTAssertFalse(updated.isEnabled)
    XCTAssertEqual(updated.action, area.action)
    XCTAssertTrue(updated.target === controller)
    XCTAssertEqual(updated.keyEquivalent, area.keyEquivalent)
    XCTAssertEqual(updated.keyEquivalentModifierMask, area.keyEquivalentModifierMask)
    XCTAssertEqual(menu.items[1].title, L10n.PreferencesGeneral.reportIssueTitle)
    XCTAssertNotNil(menu.item(withTitle: L10n.Menu.grantPermission))
    XCTAssertTrue(menu.items.filter { !$0.isSeparatorItem }.allSatisfy { $0.image != nil })
  }

  func testRemovingEverythingKeepsAnEscapeRoute() throws {
    let store = makeStore(defaults: makeIsolatedDefaults())
    for item in store.visibleItems { store.setHidden(item, hidden: true) }
    let menu = AppStatusBarController.shared.makeStatusMenu(hasPermission: true, layout: store)
    let settings = try XCTUnwrap(menu.item(withTitle: L10n.Menu.preferences))
    XCTAssertEqual(settings.keyEquivalent, ",")
    XCTAssertEqual(settings.keyEquivalentModifierMask, .command)
    XCTAssertNotNil(menu.item(withTitle: L10n.PreferencesMenuBar.customize)?.action)
    XCTAssertEqual(menu.items.last?.keyEquivalent, "q")
    XCTAssertEqual(menu.items.first?.isSeparatorItem, false)
  }

  func testEveryCommandHasASystemSymbol() {
    for item in MenuBarItemKind.allCases {
      XCTAssertNotNil(MenuBarItemImage.symbol(item.systemImage), item.rawValue)
    }
  }

  func testStore_iconStyleFallsBackToDefaultForUnknownRawValue() {
    let defaults = makeIsolatedDefaults()
    defaults.set("future-style", forKey: PreferencesKeys.menuBarIconStyle)

    let store = makeStore(defaults: defaults)

    XCTAssertEqual(store.iconStyle, .default)
  }

  func testStore_persistsIconStyleAcrossInstances() {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)

    store.setIconStyle(.cameraViewfinder)

    let reloaded = makeStore(defaults: defaults)
    XCTAssertEqual(reloaded.iconStyle, .cameraViewfinder)
  }

  func testStore_persistsShowItemIconsAcrossInstances() {
    let defaults = makeIsolatedDefaults()
    let store = makeStore(defaults: defaults)

    store.setShowItemIcons(true)

    let reloaded = makeStore(defaults: defaults)
    XCTAssertTrue(reloaded.showItemIcons)
  }

  // MARK: - Helpers

  private func makeIsolatedDefaults() -> UserDefaults {
    let suiteName = "CH93ShotTests.MenuBar.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
  }

  private func makeStore(defaults: UserDefaults) -> MenuBarCustomizationStore {
    let store = MenuBarCustomizationStore(defaults: defaults)
    Self.retainedStores.append(store)
    return store
  }
}
