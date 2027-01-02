//
//  PreferencesSidebarView.swift
//  CH93Shot
//
//  Settings sidebar: search field and grouped page links.
//

import AppKit
import SwiftUI

struct PreferencesSidebarView: View {
  @ObservedObject var navigationState: PreferencesNavigationState

  @State private var query = ""
  @State private var searchGroups: [PreferencesSearchGroup] = []
  /// Result last opened from the list, so keyboard moves continue from it.
  @State private var activeResultID: String?
  @FocusState private var isSearchFocused: Bool

  /// L10n strings are fixed for the app's lifetime, so the index is built once.
  private static let searchEngine = PreferencesSearchEngine.standard()

  private var isSearching: Bool {
    !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  /// Results in display order: each page row, then its settings.
  private var flatResults: [PreferencesSearchEntry] {
    searchGroups.flatMap { group in
      [group.pageResult?.entry].compactMap { $0 } + group.settings.map(\.entry)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      searchField
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)

      ScrollViewReader { proxy in
        ScrollView {
          Group {
            if isSearching {
              searchResultList
            } else {
              browseContent
            }
          }
          .padding(.horizontal, 12)
          .padding(.bottom, 12)
        }
        .clipped()
        .focusable()
        .modifier(SidebarFocusEffectDisabledModifier())
        .onMoveCommand(perform: moveSelection)
        .onAppear { proxy.scrollTo(navigationState.selectedTab.id) }
        .onChange(of: navigationState.selectedTab) { tab in
          if !isSearching { proxy.scrollTo(tab.id) }
        }
        .onChange(of: activeResultID) { id in
          if let id { proxy.scrollTo(id) }
        }
        .onChange(of: isSearching) { searching in
          if !searching { proxy.scrollTo(navigationState.selectedTab.id) }
        }
      }
    }
    .background {
      // ⌘F jumps to the search field, like Finder and System Settings.
      Button("") { isSearchFocused = true }
        .keyboardShortcut("f", modifiers: .command)
        .hidden()
    }
    .onChange(of: query) { newValue in
      searchGroups = Self.searchEngine.groupedSearch(newValue)
      activeResultID = nil
    }
  }

  // MARK: - Search

  private var searchField: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)

      TextField(L10n.PreferencesGeneral.sidebarSearchPlaceholder, text: $query)
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .focused($isSearchFocused)
        .onSubmit {
          let results = flatResults
          if let entry = results.first(where: { $0.id == activeResultID }) ?? searchGroups.first?.bestMatch {
            open(entry)
          }
        }
        .onMoveCommand(perform: moveSelection)
        .onExitCommand { query = "" }

      if isSearching {
        Button {
          query = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12))
            .foregroundStyle(.tertiary)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 10)
    .frame(height: 30)
    .background(Capsule().fill(Color.primary.opacity(0.06)))
    .overlay(Capsule().strokeBorder(Color.primary.opacity(isSearchFocused ? 0.12 : 0.04), lineWidth: 1))
  }

  @ViewBuilder
  private var searchResultList: some View {
    if searchGroups.isEmpty {
      Text(L10n.PreferencesGeneral.sidebarSearchNoResults)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    } else {
      VStack(spacing: 10) {
        ForEach(searchGroups) { group in
          VStack(spacing: 2) {
            PreferencesSidebarRow(
              tab: group.tab,
              isSelected: isPageRowSelected(group.tab)
            ) {
              if let match = group.pageResult?.entry ?? group.bestMatch { open(match) }
            }
            .id(group.tab.id)

            ForEach(group.settings) { result in
              PreferencesSidebarSearchResultRow(
                result: result,
                isSelected: activeResultID == result.id
              ) {
                open(result.entry)
              }
              .id(result.id)
            }
          }
        }
      }
    }
  }

  private func isPageRowSelected(_ tab: PreferencesTab) -> Bool {
    guard navigationState.selectedTab == tab else { return false }
    return activeResultID == nil || activeResultID == tab.rawValue
  }

  private func open(_ entry: PreferencesSearchEntry) {
    activeResultID = entry.id
    navigationState.reveal(entry)
  }

  // MARK: - Browse

  private var browseContent: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(PreferencesTab.groups.enumerated()), id: \.offset) { _, group in
        VStack(spacing: 2) {
          ForEach(group) { tab in
            row(for: tab).id(tab.id)
          }
        }
      }
    }
  }

  private func row(for tab: PreferencesTab) -> some View {
    PreferencesSidebarRow(tab: tab, isSelected: navigationState.selectedTab == tab, selectsOnPress: true) {
      navigationState.select(tab)
    }
  }

  // MARK: - Keyboard

  private func moveSelection(_ direction: MoveCommandDirection) {
    let step: Int
    switch direction {
    case .up:
      step = -1
    case .down:
      step = 1
    default:
      return
    }

    if isSearching {
      let order = flatResults
      guard !order.isEmpty else { return }
      let current = order.firstIndex { $0.id == activeResultID }
      let next = current.map { min(max($0 + step, 0), order.count - 1) } ?? (step > 0 ? 0 : order.count - 1)
      open(order[next])
      return
    }

    let order = PreferencesTab.sidebarOrder
    let current = order.firstIndex(of: navigationState.selectedTab)
    let next = current.map { min(max($0 + step, 0), order.count - 1) } ?? 0
    navigationState.select(order[next])
  }
}

// MARK: - Search Result Row

/// A setting inside a page, indented under that page's row, with its section as context.
private struct PreferencesSidebarSearchResultRow: View {
  let result: PreferencesSearchResult
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false

  /// Lines the title up with the page title above (row padding + icon + spacing).
  private static let leadingInset: CGFloat = 7 + 22 + 9

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 1) {
        Text(highlightedTitle)
          .font(.system(size: 12))
          .foregroundStyle(Color.primary)
          .lineLimit(2)
        if let section = result.entry.section, !section.isEmpty {
          Text(section)
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.leading, Self.leadingInset)
      .padding(.trailing, 7)
      .padding(.vertical, 5)
      .background {
        Radius.controlRect(forHeight: 32)
          .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(isHovering ? 0.06 : 0))
      }
      .contentShape(Radius.controlRect(forHeight: 32))
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .help(result.entry.detail ?? "")
    .accessibilityLabel([result.entry.title, result.entry.section].compactMap { $0 }.joined(separator: ", "))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  /// The title with the characters the query matched set in semibold.
  private var highlightedTitle: AttributedString {
    let title = result.entry.title
    var attributed = AttributedString(title)
    for range in result.titleHighlights {
      guard let attributedRange = Range(range, in: attributed) else { continue }
      attributed[attributedRange].font = .system(size: 12, weight: .semibold)
    }
    return attributed
  }
}

// MARK: - Row

private struct PreferencesSidebarRow: View {
  let tab: PreferencesTab
  let isSelected: Bool
  var selectsOnPress = false
  let action: () -> Void

  @State private var isHovering = false

  private static let height: CGFloat = 29

  var body: some View {
    Button(action: action) {
      HStack(spacing: 9) {
        Image(systemName: tab.symbol)
          .font(.system(size: 15, weight: .medium))
          .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
          .frame(width: 22)
          .accessibilityHidden(true)
        Text(tab.title)
          .font(.system(size: 13, weight: isSelected ? .medium : .regular))
          .foregroundStyle(Color.primary)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 7)
      .frame(height: Self.height)
      .background {
        Radius.controlRect(forHeight: Self.height)
          .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(isHovering ? 0.06 : 0))
      }
      .contentShape(Radius.controlRect(forHeight: Self.height))
    }
    .buttonStyle(SidebarSelectionStyle(onPress: selectsOnPress && !isSelected ? action : nil))
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// Start a mouse selection on press. The normal button action handles keyboard
/// and accessibility activation. Re-selecting the current page is a no-op.
private struct SidebarSelectionStyle: ButtonStyle {
  let onPress: (() -> Void)?

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .onChange(of: configuration.isPressed) { pressed in
        if pressed { onPress?() }
      }
  }
}

// MARK: - Icon

struct PreferencesIconTint: Equatable {
  /// Hue in degrees on the color wheel.
  var hue: Double
  var saturation: Double = 0.6

  static let blue = PreferencesIconTint(hue: 214)
  static let periwinkle = PreferencesIconTint(hue: 238)
  static let graphite = PreferencesIconTint(hue: 225, saturation: 0.07)

  var color: Color {
    Color(hue: wrapped(hue), saturation: saturation, brightness: 0.56)
  }

  var gradient: LinearGradient {
    LinearGradient(
      colors: [
        Color(hue: wrapped(hue - 3), saturation: saturation * 0.55, brightness: 1),
        Color(hue: wrapped(hue + 3), saturation: saturation, brightness: 0.86),
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  private func wrapped(_ degrees: Double) -> Double {
    (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
  }
}

extension PreferencesTab {
  /// Each page's glyph color, picked to match what the glyph depicts; neighbours within a
  /// sidebar group never share a hue family.
  var iconTint: PreferencesIconTint {
    switch self {
    case .general: return .graphite
    case .capture: return .blue
    case .quickAccess: return PreferencesIconTint(hue: 262)
    case .screenMemory: return PreferencesIconTint(hue: 154, saturation: 0.62)
    case .shortcuts: return .periwinkle
    case .automations: return PreferencesIconTint(hue: 52, saturation: 0.8)
    case .annotate: return PreferencesIconTint(hue: 350)
    case .ai: return PreferencesIconTint(hue: 282, saturation: 0.55)
    case .translate: return PreferencesIconTint(hue: 150, saturation: 0.6)
    case .history: return PreferencesIconTint(hue: 40, saturation: 0.66)
    case .menuBar: return PreferencesIconTint(hue: 174)
    case .cloud: return PreferencesIconTint(hue: 198)
    case .permissions: return PreferencesIconTint(hue: 18, saturation: 0.64)
    case .commandLine: return PreferencesIconTint(hue: 305, saturation: 0.5)
    case .advanced: return .graphite
    case .about: return .blue
    }
  }
}

struct PreferencesSymbolTile: View {
  let symbol: String
  var size: CGFloat = 22
  var tint: PreferencesIconTint = .blue
  var duotone = false

  var body: some View {
    PreferencesIconTile(size: size, tint: tint, duotone: duotone) {
      Image(systemName: symbol)
        .symbolRenderingMode(duotone ? .palette : .monochrome)
        .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
    }
  }
}

struct PreferencesIconTile<Glyph: View>: View {
  var size: CGFloat
  var tint: PreferencesIconTint = .blue
  var duotone = false
  @ViewBuilder let glyph: () -> Glyph
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let accent = scheme == .dark ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.color)
    glyph()
      .foregroundStyle(duotone ? AnyShapeStyle(Color.primary) : accent, accent)
      .frame(width: size, height: size)
      .background(tint.color.opacity(scheme == .dark ? 0.32 : 0.10), in: Radius.controlRect(forHeight: size))
  }
}

// MARK: - Focus Effect Disabled Modifier (macOS 13 compat)

private struct SidebarFocusEffectDisabledModifier: ViewModifier {
  func body(content: Content) -> some View {
    if #available(macOS 14.0, *) {
      content.focusEffectDisabled()
    } else {
      content
    }
  }
}
