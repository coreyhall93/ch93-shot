//
//  PreferencesView.swift
//  CH93Shot
//
//  Root preferences window: fixed sidebar and independent detail pane.
//

import SwiftUI

struct PreferencesView: View {
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var navigationState = PreferencesNavigationState.shared

  private static let fixedSidebarWidth: CGFloat = 220

  var body: some View {
    HStack(spacing: 0) {
      PreferencesSidebarView(navigationState: navigationState)
        .frame(width: Self.fixedSidebarWidth)
        .background(.regularMaterial)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.PreferencesGeneral.sidebarAccessibilityLabel)
      Divider()
      detail
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
      navigationState.saveSelection()
    }
    .preferredColorScheme(themeManager.systemAppearance)
    .frame(minWidth: PreferencesWindowController.minimumContentSize.width,
           minHeight: PreferencesWindowController.minimumContentSize.height)
  }

  // MARK: - Detail

  private var detail: some View {
    PreferencesPageContainer(tab: navigationState.selectedTab)
      .navigationTitle(navigationState.title)
      .toolbar {
        ToolbarItemGroup(placement: .navigation) {
          Button {
            navigationState.goBack()
          } label: {
            Image(systemName: "chevron.left")
          }
          .disabled(!navigationState.canGoBack)
          .help(L10n.PreferencesGeneral.navigationBack)
          .keyboardShortcut("[", modifiers: .command)

          Button {
            navigationState.goForward()
          } label: {
            Image(systemName: "chevron.right")
          }
          .disabled(!navigationState.canGoForward)
          .help(L10n.PreferencesGeneral.navigationForward)
          .keyboardShortcut("]", modifiers: .command)
        }
      }
  }
}

// Each visited pane keeps its own SwiftUI graph until Settings closes. Detach
// inactive hosts so previews, event monitors and other appearance work stop.
private struct PreferencesPageContainer: NSViewRepresentable {
  let tab: PreferencesTab

  func makeNSView(context: Context) -> PreferencesPageHost { PreferencesPageHost() }

  func updateNSView(_ host: PreferencesPageHost, context: Context) {
    host.show(tab)
  }
}

final class PreferencesPageHost: NSView {
  private var pages: [PreferencesTab: NSHostingView<PreferencesPage>] = [:]
  private var current: PreferencesTab?

  func show(_ tab: PreferencesTab) {
    guard current != tab else { return }
    subviews.first?.removeFromSuperview()
    current = tab

    let page: NSHostingView<PreferencesPage>
    if let existing = pages[tab] {
      page = existing
    } else {
      page = NSHostingView(rootView: PreferencesPage(tab: tab))
      page.sizingOptions = []
      page.autoresizingMask = [.width, .height]
      // Do not retain credentials or an unlocked Cloud form across visits.
      if tab != .cloud { pages[tab] = page }
    }

    page.frame = bounds
    addSubview(page)
  }
}

private struct PreferencesPage: View {
  let tab: PreferencesTab
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var highlight: String?

  var body: some View {
    let navigation = PreferencesNavigationState.shared
    ScrollViewReader { proxy in
      page
        .environment(\.preferencesHighlightedSetting, highlight)
        .onReceive(navigation.$highlightedSetting) { title in
          highlight = navigation.selectedTab == tab ? title : nil
        }
        .onReceive(navigation.$revealRequest) { request in
          guard let request, navigation.selectedTab == tab else { return }
          // Search can select a subpane. Wait for that layout before scrolling.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard navigation.selectedTab == tab, navigation.revealRequest == request else { return }
            if request.scrolls {
              withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                proxy.scrollTo(request.title, anchor: .center)
              }
            }
            navigation.didReveal(request)
          }
        }
    }
  }

  private var page: some View {
    Group {
      switch tab {
      case .general:
        LazyView(GeneralSettingsView())
      case .menuBar:
        LazyView(MenuBarSettingsView())
      case .capture:
        LazyView(CaptureSettingsView())
      case .annotate:
        LazyView(AnnotateSettingsView())
      case .ai:
        LazyView(AISettingsView())
      case .translate:
        LazyView(TranslateSettingsView())
      case .quickAccess:
        LazyView(QuickAccessSettingsView())
      case .screenMemory:
        LazyView(ScreenMemorySettingsView())
      case .history:
        LazyView(HistorySettingsView())
      case .shortcuts:
        LazyView(ShortcutsSettingsView())
      case .automations:
        LazyView(AutomationsSettingsView())
      case .permissions:
        LazyView(PermissionsSettingsView())
      case .commandLine:
        LazyView(CommandLineSettingsView())
      case .cloud:
        LazyView(CloudSettingsView())
      case .advanced:
        LazyView(AdvancedSettingsView())
      case .about:
        LazyView(AboutSettingsView())
      }
    }
  }
}

#Preview {
  PreferencesView()
}
