//
//  CH93ShotOnboardingStepRail.swift
//  CH93Shot
//
//  The progress spine across the onboarding header: four beads, joined by tracks that fill as the
//  flow advances.
//

import SwiftUI

struct CH93ShotOnboardingStepRail: View {
  @ObservedObject var state: CH93ShotOnboardingState

  private static let beadDiameter: CGFloat = 22
  private static let trackHeight: CGFloat = 1.5

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(CH93ShotOnboardingStep.allCases.enumerated()), id: \.element) { index, step in
        if index > 0 {
          track(leadingInto: step)
        }
        node(for: step)
      }
    }
    .animation(CH93ShotMotionPreferences.shared.spec(.settle).animation, value: state.currentStep)
    .accessibilityElement(children: .contain)
  }

  // MARK: - Node

  private func node(for step: CH93ShotOnboardingStep) -> some View {
    let isCurrent = state.currentStep == step
    let isVisited = state.completedSteps.contains(step)
    let isReachable = isVisited || step.stepNumber <= state.currentStep.stepNumber

    return Button {
      guard isReachable else { return }
      state.transition(to: step)
    } label: {
      HStack(spacing: CH93ShotSpace.md) {
        bead(number: step.stepNumber, isCurrent: isCurrent, isVisited: isVisited)

        Text(step.shortTitle)
          .font(.system(size: CH93ShotOnboardingType.caption, weight: isCurrent ? .semibold : .regular))
          .foregroundStyle(isCurrent ? CH93ShotGlassInk
            .primary : (isVisited ? CH93ShotGlassInk.body : CH93ShotGlassInk.muted))
          .fixedSize()
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(CH93ShotStepNodeButtonStyle())
    .disabled(!isReachable)
    .help(step.shortTitle)
    .accessibilityLabel("\(step.stepNumber). \(step.shortTitle)")
    .accessibilityAddTraits(isCurrent ? .isSelected : [])
  }

  /// Clickable step nodes press like controls: the label dips on press and settles back on a
  /// spring, so a click-back feels physically taken, not just applied.
  private struct CH93ShotStepNodeButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .opacity(configuration.isPressed ? 0.7 : 1)
        .scaleEffect(configuration.isPressed ? 0.94 : 1)
        .background {
          Capsule(style: .continuous)
            .fill(CH93ShotGlassInk.fillQuiet)
            .opacity(isHovered && !configuration.isPressed ? 1 : 0)
        }
        .animation(CH93ShotMotionPreferences.shared.spec(.hover).animation, value: isHovered)
        .animation(CH93ShotMotionPreferences.shared.spec(.anticipation).animation, value: configuration.isPressed)
        .onHover { isHovered = $0 }
    }
  }

  private func bead(number: Int, isCurrent: Bool, isVisited: Bool) -> some View {
    ZStack {
      Circle()
        .fill(
          isCurrent
            ? Color.white
            : (isVisited ? Color.white.opacity(0.16) : Color.white.opacity(0.04))
        )

      Circle()
        .strokeBorder(
          isCurrent
            ? Color.clear
            : CH93ShotGlassInk.faint.opacity(isVisited ? 0.85 : 0.45),
          lineWidth: 0.75
        )

      if isVisited, !isCurrent {
        Image(systemName: "checkmark")
          .font(.system(size: 9, weight: .bold))
          .foregroundStyle(CH93ShotGlassInk.primary)
          .transition(.scale(scale: 0.7).combined(with: .opacity))
      } else {
        Text("\(number)")
          .font(.system(size: 10.5, weight: isCurrent ? .bold : .medium))
          .foregroundStyle(
            isCurrent
              ? Color(red: 0.04, green: 0.08, blue: 0.22)
              : CH93ShotGlassInk.muted
          )
      }
    }
    .scaleEffect(isCurrent ? 1.04 : 1)
    .frame(width: CH93ShotOnboardingStepRail.beadDiameter, height: CH93ShotOnboardingStepRail.beadDiameter)
  }

  // MARK: - Track

  /// The connector fills from the side it was crossed, so progress reads as travel rather than as
  /// a colour change.
  private func track(leadingInto step: CH93ShotOnboardingStep) -> some View {
    let isTraversed = step.stepNumber <= state.currentStep.stepNumber

    return ZStack(alignment: .leading) {
      Capsule(style: .continuous)
        .fill(CH93ShotGlassInk.faint.opacity(0.32))

      Capsule(style: .continuous)
        .fill(CH93ShotGlassInk.primary.opacity(0.82))
        .scaleEffect(x: isTraversed ? 1 : 0, anchor: .leading)
    }
    .frame(height: CH93ShotOnboardingStepRail.trackHeight)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, CH93ShotSpace.md)
    .accessibilityHidden(true)
  }
}
