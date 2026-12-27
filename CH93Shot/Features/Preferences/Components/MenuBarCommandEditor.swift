import SwiftUI

/// One list in the same order as the status menu. Native list dragging commits
/// on drop, so cancelling a drag never rewrites the user's configuration.
struct MenuBarCommandEditor: View {
  private typealias Copy = L10n.PreferencesMenuBar
  private typealias Item = MenuBarItemKind

  @ObservedObject var store: MenuBarCustomizationStore
  @ObservedObject private var automations = AutomationStore.shared
  @State private var selection: Item?
  @State private var editing: Item?
  @State private var draft = ""
  @State private var confirmingReset = false
  @FocusState private var listFocused: Bool

  private var hasAutomations: Bool { !automations.automations(for: .menuBar).isEmpty }
  private var rows: [Item] { store.sections(hasAutomations: hasAutomations).flatMap { $0 } }
  private var available: [Item] {
    Item.allCases.filter { store.hiddenItems.contains($0) && ($0 != .automations || hasAutomations) }
  }

  private var selectedIndex: Int? { selection.flatMap { rows.firstIndex(of: $0) } }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        addMenu
        Spacer()
        Button {
          store.sortByName()
          selection = rows.first
          listFocused = true
        } label: {
          Label(Copy.sort, systemImage: "textformat.abc")
        }
        .disabled(rows.count < 2)
        Button(Copy.resetButton) { confirmingReset = true }
      }
      ScrollViewReader { proxy in
        List(selection: $selection) {
          ForEach(rows, id: \.self) { item in
            commandRow(item)
              .tag(item)
              .listRowSeparator(.hidden)
          }
          .onMove { source, destination in
            store.move(from: source, to: destination, in: rows)
          }
        }
        .id(store.layoutID)
        .listStyle(.inset)
        .focused($listFocused)
        .onDeleteCommand { if let selection { remove(selection) } }
        .contextMenu(forSelectionType: Item.self) { items in
          if let item = items.first {
            Button(Copy.rename) { beginRename(item) }
            Button(Copy.removeCustomButton) { remove(item) }
            Divider()
            dividerToggle(item)
          }
        } primaryAction: { items in
          if let item = items.first { beginRename(item) }
        }
        .onChange(of: rows) { items in
          // Let the list finish applying the move before scrolling.
          DispatchQueue.main.async {
            if let selection, items.contains(selection) {
              proxy.scrollTo(selection)
            } else {
              selection = items.first
            }
          }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
      }
      controls
      Text(Copy.itemsDescription)
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(20)
    .onAppear {
      selection = rows.first
      listFocused = true
    }
    .alert(Copy.rename, isPresented: Binding(
      get: { editing != nil },
      set: { if !$0 { editing = nil; listFocused = true } }
    ), presenting: editing) { item in
      TextField(item.settingsTitle, text: $draft)
      Button(L10n.Common.save) { store.rename(item, to: draft) }
        .keyboardShortcut(.defaultAction)
      Button(L10n.Common.reset) { store.rename(item, to: "") }
      Button(L10n.Common.cancel, role: .cancel) {}
    } message: { item in
      Text(item.settingsTitle)
    }
    .alert(Copy.resetButton, isPresented: $confirmingReset) {
      Button(Copy.resetButton) { store.resetLayout(); selection = rows.first }
      Button(L10n.Common.cancel, role: .cancel) {}
    } message: {
      Text(Copy.resetDescription)
    }
  }

  private var addMenu: some View {
    Menu {
      ForEach(available, id: \.self) { item in
        Button {
          store.insert(item, after: selection)
          selection = item
          listFocused = true
        } label: {
          Label(store.title(for: item), systemImage: item.systemImage)
        }
      }
    } label: {
      Label(Copy.add, systemImage: "plus")
    }
    .fixedSize()
    .disabled(available.isEmpty)
  }

  private func commandRow(_ item: Item) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "line.3.horizontal")
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
      Image(systemName: item.systemImage)
        .font(.system(size: 15))
        .frame(width: 20)
        .accessibilityHidden(true)
      Text(store.title(for: item))
        .lineLimit(1)
        .layoutPriority(1)
      Spacer(minLength: 4)
      if store.titles[item] != nil {
        Text(item.settingsTitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
      }
      if let shortcut = item.shortcutText {
        Text(shortcut).foregroundStyle(.secondary).fixedSize()
      }
    }
    .frame(height: 28)
    .contentShape(Rectangle())
    .overlay(alignment: .top) {
      if store.dividers.contains(item), item != rows.first { Divider() }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAction(named: Text(Copy.rename)) { beginRename(item) }
    .accessibilityAction(named: Text(Copy.removeCustomButton)) { remove(item) }
  }

  private var controls: some View {
    HStack(spacing: 8) {
      Button { if let selection { remove(selection) } } label: {
        Label(Copy.removeCustomButton, systemImage: "minus")
      }
      .disabled(selectedIndex == nil)
      Button { if let selection { beginRename(selection) } } label: {
        Label(Copy.rename, systemImage: "pencil")
      }
      .keyboardShortcut("e", modifiers: .command)
      .disabled(selectedIndex == nil)
      if let selection {
        dividerToggle(selection)
          .toggleStyle(.button)
      }
      Spacer()
      Button { move(-1) } label: { Label(Copy.up, systemImage: "chevron.up") }
        .labelStyle(.iconOnly)
        .keyboardShortcut(.upArrow, modifiers: .option)
        .help(Copy.up)
        .disabled((selectedIndex ?? 0) == 0)
      Button { move(1) } label: { Label(Copy.down, systemImage: "chevron.down") }
        .labelStyle(.iconOnly)
        .keyboardShortcut(.downArrow, modifiers: .option)
        .help(Copy.down)
        .disabled((selectedIndex ?? rows.count) >= rows.count - 1)
    }
  }

  private func dividerToggle(_ item: Item) -> some View {
    Toggle(Copy.divider, isOn: Binding(
      get: { store.dividers.contains(item) },
      set: { _ in store.toggleDivider(before: item) }
    ))
    .disabled(item == rows.first && !store.dividers.contains(item))
  }

  private func beginRename(_ item: Item) {
    selection = item
    draft = store.titles[item] ?? item.settingsTitle
    editing = item
  }

  private func move(_ delta: Int) {
    guard let index = selectedIndex, rows.indices.contains(index + delta) else { return }
    store.move(from: IndexSet(integer: index), to: index + (delta < 0 ? -1 : 2), in: rows)
    listFocused = true
  }

  private func remove(_ item: Item) {
    guard let index = rows.firstIndex(of: item) else { return }
    store.setHidden(item, hidden: true)
    selection = rows.isEmpty ? nil : rows[min(index, rows.count - 1)]
    listFocused = true
  }
}
