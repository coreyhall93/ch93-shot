//
//  CH93ShotOnboardingChrome.swift
//  CH93Shot
//
//  Header brand mark, language selector, close button, and footer escape affordance.
//

import AppKit
import SwiftUI

// MARK: - Section Label

/// A quiet label above a block of content.
///
/// This used to force `text.uppercased()` with 1.3pt tracking. Two problems: the string is
/// localized into ten other scripts where capitalization does not exist, and the tracked-caps
/// treatment is a magazine convention that onboarding applies to everything, which makes it
/// decoration rather than hierarchy. Sentence case at the token tracking keeps the label a label.
struct CH93ShotOnboardingOverline: View {
  var text: String
  var tint: Color = CH93ShotGlassInk.muted
  /// Draw a short hairline before the text, for labels that sit inside a card.
  var rule: Bool = false

  init(_ text: String, tint: Color = CH93ShotGlassInk.muted, rule: Bool = false) {
    self.text = text
    self.tint = tint
    self.rule = rule
  }

  var body: some View {
    HStack(spacing: CH93ShotSpace.md) {
      if rule {
        Rectangle()
          .fill(tint.opacity(0.55))
          .frame(width: 12, height: 0.5)
      }

      Text(text)
        .font(.system(size: CH93ShotOnboardingType.sectionLabel, weight: .semibold))
        .tracking(CH93ShotOnboardingType.sectionTracking)
        .foregroundStyle(tint)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text)
  }
}

// MARK: - Close Button

struct CH93ShotOnboardingCloseButton: View {
  var action: () -> Void

  @State private var isHovered = false

  /// The header is a toolbar, so its icon button takes the squircle ramp like every other
  /// 28pt icon button in the app — the circle family is reserved for chrome over user content.
  private var shape: RoundedRectangle {
    Radius.controlRect(forHeight: 28)
  }

  var body: some View {
    Button {
      CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
      action()
    } label: {
      Image(systemName: "xmark")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(isHovered ? CH93ShotGlassInk.primary : CH93ShotGlassInk.muted)
        .frame(width: 28, height: 28)
        .background(
          shape
            .fill(isHovered ? CH93ShotGlassInk.fillHover : CH93ShotGlassInk.fillRaised)
            .overlay(
              shape.strokeBorder(
                isHovered ? CH93ShotGlassInk.hairlineStrong : CH93ShotGlassInk.hairline,
                lineWidth: CH93ShotSurfaceGlass.specularLineWidth
              )
            )
        )
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withAnimation(CH93ShotMotionPreferences.shared.spec(.hover).animation) {
        isHovered = hovering
      }
    }
    .accessibilityLabel(L10n.Onboarding.chromeCloseAccessibility)
  }
}

// MARK: - Language Picker Pill

struct CH93ShotOnboardingLanguagePicker: View {
  @EnvironmentObject private var onboardingLocalization: OnboardingLocalizationController

  @State private var isHovered = false

  var body: some View {
    Menu {
      Button {
        CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
        onboardingLocalization.selectLanguage("")
      } label: {
        HStack {
          Text(L10n.Onboarding.chromeLanguageAutoSystem)
          if onboardingLocalization.selectedLanguageIdentifier.isEmpty {
            Image(systemName: "checkmark")
          }
        }
      }

      Divider()

      ForEach(onboardingLocalization.availableOptions) { option in
        Button {
          CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
          onboardingLocalization.selectLanguage(option.identifier)
        } label: {
          HStack {
            Text(option.displayName)
            if onboardingLocalization.selectedLanguageIdentifier == option.identifier {
              Image(systemName: "checkmark")
            }
          }
        }
      }
    } label: {
      HStack(spacing: CH93ShotSpace.sm) {
        Image(systemName: "globe")
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(CH93ShotGlassInk.muted)

        Text(currentLanguageLabel)
          .font(.system(size: CH93ShotOnboardingType.caption, weight: .medium))
          .foregroundStyle(CH93ShotGlassInk.body)

        Image(systemName: "chevron.down")
          .font(.system(size: 8, weight: .semibold))
          .foregroundStyle(CH93ShotGlassInk.muted)
      }
      .padding(.horizontal, CH93ShotSpace.lg)
      .frame(height: 28)
      .background(
        Capsule(style: .continuous)
          .fill(isHovered ? CH93ShotGlassInk.fillHover : CH93ShotGlassInk.fillRaised)
          .overlay(
            Capsule(style: .continuous)
              .strokeBorder(
                isHovered ? CH93ShotGlassInk.hairlineStrong : CH93ShotGlassInk.hairline,
                lineWidth: CH93ShotSurfaceGlass.specularLineWidth
              )
          )
      )
      .contentShape(Capsule(style: .continuous))
    }
    .menuStyle(.borderlessButton)
    .fixedSize()
    .onHover { hovering in
      withAnimation(CH93ShotMotionPreferences.shared.spec(.hover).animation) {
        isHovered = hovering
      }
    }
    .accessibilityLabel(L10n.Onboarding.chromeLanguageLabel)
  }

  private var currentLanguageLabel: String {
    if onboardingLocalization.selectedLanguageIdentifier.isEmpty {
      return onboardingLocalization.systemResolvedOption?.displayName ?? L10n.Onboarding.chromeLanguageAuto
    }
    return onboardingLocalization.availableOptions
      .first(where: { $0.identifier == onboardingLocalization.selectedLanguageIdentifier })?.displayName ?? L10n
      .Onboarding.chromeLanguageLabel
  }
}

// MARK: - Escape Hint

struct CH93ShotOnboardingEscapeHint: View {
  var text: String

  var body: some View {
    HStack(spacing: CH93ShotSpace.md) {
      CH93ShotKeycapChip(label: "esc")
      // "Close" ↔ "Go back" swaps inside a step transition. Each string is its own view so the
      // swap is a layer-opacity cross-fade; interpolating one Text in place re-rasterizes it on
      // the CPU every frame and stalls the main thread on each redraw.
      ZStack(alignment: .leading) {
        Text(text)
          .font(.system(size: CH93ShotOnboardingType.caption))
          .foregroundStyle(CH93ShotGlassInk.muted)
          .id(text)
          .transition(.opacity)
      }
    }
  }
}
