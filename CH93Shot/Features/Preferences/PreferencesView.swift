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

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
    .preferredColorScheme(themeManager.systemAppearance)
    .frame(minWidth: PreferencesWindowController.minimumContentSize.width,
           minHeight: PreferencesWindowController.minimumContentSize.height)
  }

  // MARK: - Detail

  private var detail: some View {
    ScrollViewReader { proxy in
      page
        .environment(\.preferencesHighlightedSetting, navigationState.highlightedSetting)
        .onChange(of: navigationState.revealRequest) { request in
          guard let request else { return }
          // Let the newly selected page lay out before scrolling into it.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard navigationState.revealRequest == request else { return }
            if request.scrolls {
              withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                proxy.scrollTo(request.title, anchor: .center)
              }
            }
            navigationState.didReveal(request)
          }
        }
    }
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

  private var page: some View {
    Group {
      switch navigationState.selectedTab {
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
    .id(navigationState.selectedTab)
  }
}

#Preview {
  PreferencesView()
}
