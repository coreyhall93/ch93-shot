import Combine
import SwiftUI

@MainActor
final class MenuBarCustomizationStore: ObservableObject {
  static let shared = MenuBarCustomizationStore()
  typealias Item = MenuBarItemKind

  @Published private(set) var itemOrder: [Item]
  @Published private(set) var hiddenItems: Set<Item>
  @Published private(set) var titles: [Item: String]
  @Published private(set) var dividers: Set<Item>
  @Published private(set) var iconStyle: MenuBarIconStyle
  @Published private(set) var showItemIcons: Bool

  /// Rebuild the native list only for bulk changes. Applying a large sort as
  /// individual moves can reenter the NSTableView delegate on macOS 27.
  private(set) var layoutID = UUID()
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let savedOrder = defaults.stringArray(forKey: PreferencesKeys.menuBarItemOrder)
    let savedHidden = defaults.stringArray(forKey: PreferencesKeys.menuBarHiddenItems)
    let order = Self.items(savedOrder)
    let breaks = defaults.stringArray(forKey: PreferencesKeys.menuBarDividers)
    // Older builds rendered categories separately, even when an update appended
    // a new capture command to the end of the saved array.
    let normalized = Self.normalizedOrder(order, legacy: breaks == nil)
    itemOrder = normalized
    let hidden = savedOrder == nil && savedHidden == nil && breaks == nil
      ? Item.defaultHidden
      : Set(Self.items(savedHidden)).union(Item.optionalCommands.subtracting(order))
    hiddenItems = hidden
    dividers = breaks.map { Set(Self.items($0)) } ?? Self.defaultDividers(normalized, excluding: hidden)
    titles = Self.validTitles(defaults.dictionary(forKey: PreferencesKeys.menuBarTitles) as? [String: String] ?? [:])
    iconStyle = defaults.string(forKey: PreferencesKeys.menuBarIconStyle)
      .flatMap(MenuBarIconStyle.init(rawValue:)) ?? .default
    showItemIcons = defaults.object(forKey: PreferencesKeys.menuBarShowItemIcons) as? Bool ?? true
  }

  var visibleItems: [Item] { itemOrder.filter { !hiddenItems.contains($0) } }

  /// Skip empty sections, including the conditional Automations submenu.
  func sections(hasAutomations: Bool) -> [[Item]] {
    var groups: [[Item]] = []
    for item in itemOrder {
      if groups.isEmpty || (dividers.contains(item) && groups.last?.isEmpty == false) {
        groups.append([])
      }
      guard !hiddenItems.contains(item), item != .automations || hasAutomations else { continue }
      groups[groups.count - 1].append(item)
    }
    return groups.filter { !$0.isEmpty }
  }

  func title(for item: Item) -> String {
    if let custom = titles[item] { return custom }
    switch item {
    case .captureDelayed: return L10n.Menu.delayedCapture(CaptureDelayOption.current().seconds)
    case .captureDelayedFullscreen: return L10n.Menu.delayedFullscreenCapture(CaptureDelayOption.current().seconds)
    default: return item.settingsTitle
    }
  }

  func rename(_ item: Item, to title: String) {
    titles[item] = Self.cleanTitle(title, for: item)
    save()
  }

  func setHidden(_ item: Item, hidden: Bool) {
    if hidden {
      let items = visibleItems
      if dividers.remove(item) != nil, let index = items.firstIndex(of: item),
         index > 0, index + 1 < items.count {
        dividers.insert(items[index + 1])
      }
      hiddenItems.insert(item)
    } else {
      hiddenItems.remove(item)
    }
    save()
  }

  func insert(_ item: Item, after selection: Item?) {
    guard hiddenItems.contains(item) else { return }
    var order = itemOrder.filter { $0 != item }
    let position = selection.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? order.count
    order.insert(item, at: position)
    itemOrder = order
    hiddenItems.remove(item)
    save()
  }

  func toggleDivider(before item: Item) {
    if !dividers.insert(item).inserted { dividers.remove(item) }
    save()
  }

  /// List offsets refer only to displayed commands. Keep hidden slots intact.
  func move(from source: IndexSet, to destination: Int, in displayed: [Item]) {
    let included = Set(displayed)
    guard displayed == visibleItems.filter({ included.contains($0) }) else { return }
    var rows = displayed
    guard !source.isEmpty, source.allSatisfy(rows.indices.contains),
          (0...rows.count).contains(destination) else { return }
    rows.move(fromOffsets: source, toOffset: destination)
    var iterator = rows.makeIterator()
    itemOrder = itemOrder.map { included.contains($0) ? (iterator.next() ?? $0) : $0 }
    save()
  }

  func sortByName() {
    layoutID = UUID()
    itemOrder = itemOrder.sorted { title(for: $0).localizedStandardCompare(title(for: $1)) == .orderedAscending }
    dividers = []
    save()
  }

  func resetLayout() {
    layoutID = UUID()
    itemOrder = Item.allCases
    hiddenItems = Item.defaultHidden
    dividers = Self.defaultDividers(itemOrder, excluding: hiddenItems)
    titles = [:]
    save()
  }

  func setIconStyle(_ style: MenuBarIconStyle) {
    iconStyle = style
    save()
  }

  func setShowItemIcons(_ show: Bool) {
    showItemIcons = show
    save()
  }

  func resetToDefaults() {
    iconStyle = .default
    showItemIcons = true
    resetLayout()
  }

  func applyConfiguration(
    order: [Item]?,
    hiddenItems: Set<Item>?,
    iconStyle: MenuBarIconStyle?,
    showItemIcons: Bool?,
    titles: [String: String]? = nil,
    dividers: Set<Item>? = nil
  ) {
    if let order {
      layoutID = UUID()
      itemOrder = Self.normalizedOrder(order, legacy: dividers == nil)
    }
    if let hiddenItems {
      self.hiddenItems = hiddenItems.union(Item.optionalCommands.subtracting(order ?? Item.allCases))
    }
    if let dividers {
      self.dividers = dividers
    } else if order != nil {
      self.dividers = Self.defaultDividers(itemOrder, excluding: self.hiddenItems)
    }
    if let titles { self.titles = Self.validTitles(titles) }
    if let iconStyle { self.iconStyle = iconStyle }
    if let showItemIcons { self.showItemIcons = showItemIcons }
    save()
  }

  private func save() {
    defaults.set(itemOrder.map(\.rawValue), forKey: PreferencesKeys.menuBarItemOrder)
    defaults.set(hiddenItems.map(\.rawValue).sorted(), forKey: PreferencesKeys.menuBarHiddenItems)
    defaults.set(dividers.map(\.rawValue).sorted(), forKey: PreferencesKeys.menuBarDividers)
    defaults.set(Dictionary(uniqueKeysWithValues: titles.map { ($0.key.rawValue, $0.value) }),
                 forKey: PreferencesKeys.menuBarTitles)
    defaults.set(iconStyle.rawValue, forKey: PreferencesKeys.menuBarIconStyle)
    defaults.set(showItemIcons, forKey: PreferencesKeys.menuBarShowItemIcons)
  }

  private static func items(_ ids: [String]?) -> [Item] {
    (ids ?? []).compactMap(Item.init(rawValue:))
  }

  private static func normalizedOrder(_ items: [Item], legacy: Bool) -> [Item] {
    var seen = Set<Item>()
    let order = (items + Item.allCases).filter { seen.insert($0).inserted }
    guard legacy else { return order }
    return MenuBarItemGroup.allCases.flatMap { group in order.filter { $0.group == group } }
  }

  private static func defaultDividers(_ order: [Item], excluding hidden: Set<Item> = []) -> Set<Item> {
    Set(MenuBarItemGroup.allCases.dropFirst().compactMap { group in
      order.first { $0.group == group && !hidden.contains($0) }
    })
  }

  private static func cleanTitle(_ raw: String, for item: Item) -> String? {
    let trimmed = raw.components(separatedBy: .controlCharacters).joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let title = String(trimmed.prefix(64))
    return title.isEmpty || title == item.settingsTitle ? nil : title
  }

  private static func validTitles(_ raw: [String: String]) -> [Item: String] {
    var result: [Item: String] = [:]
    for (id, value) in raw {
      if let item = Item(rawValue: id) { result[item] = cleanTitle(value, for: item) }
    }
    return result
  }
}
