//
//  ScrollingCaptureHUDView.swift
//  CH93Shot
//
//  SwiftUI content for the scrolling capture control HUD.
//  One Liquid Glass capsule, like the All-in-One dock: the capsule owns the glass and the
//  buttons highlight with plates, so glass is never nested.
//

import SwiftUI

struct ScrollingCaptureHUDView: View {
  @ObservedObject var model: ScrollingCaptureSessionModel
  let onStart: () -> Void
  let onDone: () -> Void
  let onCancel: () -> Void
  let onToggleAutoScroll: () -> Void
  let onKeepCapturing: () -> Void
  let onDiscard: () -> Void

  var body: some View {
    content
      .padding(ToolbarConstants.verticalPadding)
      .fixedSize()
      .scrollingCaptureChrome(shape: Capsule(style: .continuous))
      .animation(LiquidGlassTokens.settleSpring, value: model.phase)
      .animation(LiquidGlassTokens.settleSpring, value: model.isConfirmingDiscard)
  }

  @ViewBuilder
  private var content: some View {
    if model.isConfirmingDiscard {
      discardConfirmation
    } else {
      actionButtons
    }
  }

  // MARK: - Discard Confirmation

  /// Asked inside the HUD rather than in an alert: an alert would activate CH93Shot, taking focus
  /// from the app being captured. The question sits where Cancel was, so a double-click on Cancel
  /// cannot land on Discard.
  private var discardConfirmation: some View {
    HStack(spacing: ToolbarConstants.itemSpacing) {
      Text(L10n.ScrollingCapture.discardConfirmTitle)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)

      Button(L10n.ScrollingCapture.keepCapturing, action: onKeepCapturing)
        .buttonStyle(ScrollingCaptureHUDButtonStyle())

      Button(L10n.ScrollingCapture.discardConfirmButton, role: .destructive, action: onDiscard)
        .buttonStyle(ScrollingCaptureHUDButtonStyle(fill: .red))
    }
  }

  // MARK: - Actions

  @ViewBuilder
  private var actionButtons: some View {
    switch model.phase {
    case .ready:
      HStack(spacing: ToolbarConstants.itemSpacing) {
        Button(L10n.Common.cancel, action: onCancel)
          .buttonStyle(ScrollingCaptureHUDButtonStyle())

        Picker(
          L10n.string(
            "scrolling-capture.direction", defaultValue: "Scroll direction",
            comment: "Choose which way to scroll before starting a capture"
          ),
          selection: Binding(get: { model.direction }, set: { model.selectDirection($0) })
        ) {
          directionOption(.left, symbol: "arrow.left")
          directionOption(.down, symbol: "arrow.down")
          directionOption(.right, symbol: "arrow.right")
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .help(L10n.string(
          "scrolling-capture.direction-help", defaultValue: "Use the ←, ↓, or → key to choose a scroll direction.",
          comment: "Arrow key shortcuts in the scrolling capture HUD"
        ))

        Button(L10n.ScrollingCapture.startCapture, action: onStart)
          .buttonStyle(ScrollingCaptureHUDButtonStyle(fill: .accentColor))
          .disabled(!model.canStartCapture)
      }

    case .capturing, .finalizing, .saving:
      HStack(spacing: ToolbarConstants.itemSpacing) {
        Button(L10n.Common.cancel, action: onCancel)
          .buttonStyle(ScrollingCaptureHUDButtonStyle())
          .disabled(!model.canCancelSession)

        Button(action: onToggleAutoScroll) {
          ZStack {
            // Reserve stable width across toggle states so Cancel and Done never shift.
            Label(L10n.ScrollingCapture.autoScroll, systemImage: "play.fill")
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
              .hidden()
            Label(L10n.ScrollingCapture.stopAutoScroll, systemImage: "stop.fill")
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
              .hidden()
            Label(
              model.isAutoScrolling ? L10n.ScrollingCapture.stopAutoScroll : L10n.ScrollingCapture.autoScroll,
              systemImage: model.isAutoScrolling ? "stop.fill" : "play.fill"
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
          }
        }
        .buttonStyle(ScrollingCaptureHUDButtonStyle(isActive: model.isAutoScrolling))
        .disabled(!model.canToggleAutoScroll)

        Button(L10n.Common.done, action: onDone)
          .buttonStyle(ScrollingCaptureHUDButtonStyle(fill: .accentColor))
          .disabled(!model.canFinishCapture)
      }
    }
  }

  private func directionOption(_ direction: ScrollingCaptureDirection, symbol: String) -> some View {
    Image(systemName: symbol)
      .accessibilityLabel(direction.instruction)
      .tag(direction)
  }
}
