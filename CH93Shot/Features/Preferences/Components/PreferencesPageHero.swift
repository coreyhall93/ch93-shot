//
//  PreferencesPageHero.swift
//  CH93Shot
//

import SwiftUI

struct PreferencesPageHero: View {
  let subtitle: String

  var body: some View {
    Text(subtitle)
      .font(.body)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.bottom, 8)
      .textCase(nil)
      .accessibilityElement(children: .combine)
  }
}

/// Header row of an expandable settings card: tile, title, subtitle, chevron. Clicking
/// anywhere on it opens or closes the card's rows beneath it; Reset shows while open.
struct PreferencesExpandableCardHeader: View {
  let symbol: String
  let title: String
  let subtitle: String
  var help: String? = nil
  var tint: PreferencesIconTint = .blue
  @Binding var isExpanded: Bool
  var onReset: (() -> Void)? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 12) {
      Button {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
          isExpanded.toggle()
        }
      } label: {
        HStack(spacing: 12) {
          PreferencesSymbolTile(symbol: symbol, size: 30, tint: tint, duotone: true)
            .accessibilityHidden(true)

          VStack(alignment: .leading, spacing: 2) {
            titleText
            Text(subtitle)
              .font(.system(size: 11))
              .foregroundStyle(Color.secondary)
              .lineLimit(2)
          }
          Spacer(minLength: 8)
          Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .rotationEffect(.degrees(isExpanded ? 90 : 0))
            .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

      if isExpanded, let onReset {
        Button(L10n.Common.reset, action: onReset)
          .buttonStyle(.borderless)
          .font(.caption)
      }
    }
  }

  @ViewBuilder
  private var titleText: some View {
    let text = Text(title)
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(Color.primary)
    if let help, !help.isEmpty {
      text.hint(help, variant: .icon(.info))
    } else {
      text
    }
  }
}
