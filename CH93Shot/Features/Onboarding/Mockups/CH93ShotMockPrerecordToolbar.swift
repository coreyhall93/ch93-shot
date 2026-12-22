//
//  CH93ShotMockPrerecordToolbar.swift
//  CH93Shot
//
//  100% faithful replica of CH93Shot's Apple-style RecordingToolbarView for Step 2 onboarding.
//  Layout: [✕] | [📷] | [Area ▾] | [🎙 🔊] | [Options ▾] | [● Record MP4 ▾]
//

import SwiftUI

struct CH93ShotMockPrerecordToolbar: View {
  let onRecord: () -> Void
  var onCapture: (() -> Void)?
  var onCancel: (() -> Void)?

  @State private var hoveredItem: String? = nil
  @State private var isRecordHovered = false

  var body: some View {
    VStack(alignment: .trailing, spacing: CH93ShotSpace.xs) {
      // Curved hint arrow pointing to the Record button
      CH93ShotCurvedHintArrow(
        text: L10n.Onboarding.mockRecordHint,
        orientation: .curveDownToTarget,
        arrowAlignment: .trailing,
        color: .white
      )
      .padding(.trailing, 2)

      // Toolbar floating HUD
      HStack(spacing: CH93ShotSpace.xs) {
        // Close button
        iconButton(id: "cancel", icon: "xmark") {
          onCancel?()
        }

        divider

        // Camera snapshot
        iconButton(id: "camera", icon: "camera") {
          onCapture?()
        }

        divider

        // Capture area toggle
        HStack(spacing: 2) {
          iconButton(id: "area", icon: "rectangle.dashed", isSelected: true) {}
          iconButton(id: "fullscreen", icon: "display", isSelected: false) {}
        }

        divider

        // Audio controls
        HStack(spacing: 2) {
          iconButton(id: "mic", icon: "mic.fill", isSelected: true) {}
          iconButton(id: "audio", icon: "speaker.wave.2.fill", isSelected: true) {}
        }

        divider

        // Options dropdown
        HStack(spacing: CH93ShotSpace.xxs) {
          Text(L10n.RecordingToolbar.options)
            .font(.system(size: 11, weight: .regular))
          Image(systemName: "chevron.down")
            .font(.system(size: 7.5, weight: .bold))
            .foregroundStyle(CH93ShotGlassInk.muted)
        }
        .padding(.horizontal, CH93ShotSpace.sm)
        .padding(.vertical, CH93ShotSpace.xs)
        .background(
          Radius.rect(Radius.controlXS)
            .fill(hoveredItem == "options" ? CH93ShotGlassInk.fillHover : Color.clear)
        )
        .onHover { h in hoveredItem = h ? "options" : nil }

        // Record Button Group: [● Record MP4] [▾]
        HStack(spacing: 1) {
          Button(action: onRecord) {
            HStack(spacing: CH93ShotSpace.xs) {
              Circle()
                .fill(Color.red)
                .frame(width: 7, height: 7)

              Text(L10n.Onboarding.mockRecordMp4)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(CH93ShotGlassInk.primary)
            }
            .padding(.horizontal, CH93ShotSpace.md)
            .padding(.vertical, 4.5)
            .background(
              Radius.rect(Radius.controlM)
                .fill(isRecordHovered ? Color.red.opacity(0.18) : CH93ShotGlassInk.fillRaised)
            )
            .overlay(
              Radius.rect(Radius.controlM)
                .strokeBorder(isRecordHovered ? Color.red.opacity(0.4) : Color.clear,
                              lineWidth: 1)
            )
          }
          .buttonStyle(.plain)
          .onHover { h in isRecordHovered = h }

          Image(systemName: "chevron.down")
            .font(.system(size: 7.5, weight: .bold))
            .foregroundStyle(CH93ShotGlassInk.muted)
            .padding(.horizontal, CH93ShotSpace.xxs)
            .padding(.vertical, CH93ShotSpace.xs)
        }
      }
      .padding(.horizontal, 9)
      .padding(.vertical, 5.5)
      .background {
        CH93ShotGlassSurface(
          shape: Radius.rect(Radius.controlL),
          substrate: CH93ShotSurfaceGlass.baseDarkness,
          tint: 0.12
        )
      }
      .clipShape(Radius.rect(Radius.controlL))
      .shadow(color: CH93ShotGlassShadow.controlColor, radius: CH93ShotGlassShadow.controlRadius,
              y: CH93ShotGlassShadow.controlY)
      .shadow(color: Color.black.opacity(0.10), radius: CH93ShotSpace.xs, y: 2)
    }
  }

  private func iconButton(id: String, icon: String, isSelected: Bool = false,
                          action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(isSelected ? CH93ShotMockPalette.toggleAccent : CH93ShotGlassInk.body)
        .frame(width: 22, height: 22)
        .background(
          Radius.rect(Radius.controlXS)
            .fill(hoveredItem == id ? CH93ShotGlassInk.fillHover : Color.clear)
        )
    }
    .buttonStyle(.plain)
    .onHover { h in hoveredItem = h ? id : nil }
  }

  private var divider: some View {
    Rectangle()
      .fill(CH93ShotGlassInk.hairlineStrong)
      .frame(width: 1, height: 16)
      .padding(.horizontal, 2)
  }
}
