//
//  CH93ShotOnboardingInstructionPanel.swift
//  CH93Shot
//
//  Left-column instruction panel: narrative, challenge checklist, simulation prompt, tip.
//

import SwiftUI

struct CH93ShotOnboardingInstructionPanel: View {
  @ObservedObject var state: CH93ShotOnboardingState
  /// Allows pre-warming the panel behind the Welcome screen and firing its staggered entrance
  /// at the exact moment the Welcome aurora glides aside to reveal the left column.
  var isRevealed: Bool = true

  /// Drives the entrance. The root view re-identifies the panel per step, so this returns to
  /// false and the page arrives in a short stagger every time the step changes.
  @State private var hasAppeared = false

  /// Checklist rows follow the headline, so their beats start after it. The prompt and the tip
  /// continue the same count, which is why they are indexed off the row count rather than hard-coded.
  private var checklistOffset: Int {
    1
  }

  private var trailingIndex: Int {
    checklistOffset + state.currentStep.challenges.count
  }

  private var activeChallenge: CH93ShotOnboardingChallenge? {
    state.currentStep.challenges.first { !state.completedChallenges.contains($0) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      headline
        .entrance(0, appeared: hasAppeared)

      challengeChecklist
        .padding(.top, CH93ShotSpace.hero)

      if !state.currentStep.examplePrompt.isEmpty {
        promptCard
          .padding(.top, CH93ShotSpace.huge)
          .entrance(trailingIndex, appeared: hasAppeared)
      }

      if !state.currentStep.tip.isEmpty {
        tip
          .padding(.top, CH93ShotSpace.xxl)
          .entrance(trailingIndex + 1, appeared: hasAppeared)
      }

      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .onAppear {
      if isRevealed {
        hasAppeared = true
      }
    }
    .onChange(of: isRevealed) { revealed in
      if revealed {
        hasAppeared = true
      }
    }
  }

  // MARK: - Headline

  private var headline: some View {
    VStack(alignment: .leading, spacing: CH93ShotSpace.xl) {
      CH93ShotOnboardingOverline(
        L10n.Onboarding.stepIndicator(state.currentStep.stepNumber, CH93ShotOnboardingStep.allCases.count)
      )

      Text(state.currentStep.title)
        .font(.system(size: CH93ShotOnboardingType.display, weight: .bold))
        .tracking(CH93ShotOnboardingType.displayTracking)
        .foregroundStyle(CH93ShotGlassInk.primary)
        .fixedSize(horizontal: false, vertical: true)

      Text(state.currentStep.subtitle)
        .font(.system(size: CH93ShotOnboardingType.lede))
        .foregroundStyle(CH93ShotGlassInk.body)
        .lineSpacing(7)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Checklist

  private var challengeChecklist: some View {
    VStack(alignment: .leading, spacing: CH93ShotSpace.xl) {
      ForEach(Array(state.currentStep.challenges.enumerated()), id: \.element) { index, challenge in
        ChallengeRow(
          challenge: challenge,
          isDone: state.completedChallenges.contains(challenge),
          isActive: activeChallenge == challenge
        )
        .entrance(checklistOffset + index, appeared: hasAppeared)
      }
    }
    .animation(CH93ShotMotionPreferences.shared.spec(.settle).animation, value: state.completedChallenges)
  }

  // MARK: - Prompt Card

  private var promptText: String {
    if state.currentStep == .meetCH93Shot {
      switch state.step1Stage {
      case .readyToCapture:
        return L10n.Onboarding.stepCapturePromptReady
      case .selectingArea:
        return L10n.Onboarding.stepCapturePromptSelecting
      case .quickAccessFloating:
        return L10n.Onboarding.stepCapturePromptFloating
      case .annotateWindowOpen:
        return L10n.Onboarding.stepCapturePromptOpen
      }
    } else if state.currentStep == .quickAccess {
      switch state.step2Stage {
      case .readyToRecord:
        return L10n.Onboarding.stepRecordingPromptReady
      case .prerecordArea:
        return L10n.Onboarding.stepRecordingPromptFramed
      case .recordingActive:
        return L10n.Onboarding.stepRecordingPromptActive(state.recordingSeconds)
      case .videoQuickAccess:
        return L10n.Onboarding.stepRecordingPromptFloating
      case .videoEditorOpen:
        return L10n.Onboarding.stepRecordingPromptOpen
      }
    } else if state.currentStep == .shortcuts {
      if state.hasConflict {
        return L10n.Onboarding.stepShortcutsPromptConflicts
      } else {
        return L10n.Onboarding.stepShortcutsPromptResolved
      }
    }
    return state.currentStep.examplePrompt
  }

  /// The card that tells the user what the demo on the right is waiting for. It is a button
  /// because it *does* the thing: on every step except permissions, tapping it advances the
  /// simulation to the next stage, which is a faster way to discover the demo than reading about it.
  private var promptCard: some View {
    Button {
      triggerNextStage()
    } label: {
      VStack(alignment: .leading, spacing: CH93ShotSpace.lg) {
        CH93ShotOnboardingOverline(L10n.Onboarding.demoOverline, tint: CH93ShotGlassInk.muted)

        Text(promptText)
          .font(.system(size: CH93ShotOnboardingType.lede - 0.5).italic())
          .foregroundStyle(CH93ShotGlassInk.primary.opacity(0.94))
          .multilineTextAlignment(.leading)
          .lineSpacing(4)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, CH93ShotSpace.xxl + CH93ShotSpace.xs)
      .padding(.vertical, CH93ShotSpace.xxl)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(cardShape.fill(CH93ShotGlassInk.fillQuiet))
      .overlay(cardShape.strokeBorder(CH93ShotGlassInk.hairline, lineWidth: CH93ShotSurfaceGlass.specularLineWidth))
      .contentShape(cardShape)
    }
    .buttonStyle(CH93ShotPromptCardButtonStyle())
    .help(L10n.Onboarding.demoTooltip)
  }

  private var cardShape: RoundedRectangle {
    Radius.rect(CH93ShotRadius.card)
  }

  private func triggerNextStage() {
    switch state.currentStep {
    case .meetCH93Shot:
      switch state.step1Stage {
      case .readyToCapture:
        state.simulateAreaCapture()
      case .selectingArea:
        state.completeCaptureToQuickAccess()
      case .quickAccessFloating:
        state.openAnnotateFromQuickAccess()
      case .annotateWindowOpen:
        state.resetStep1Flow()
      }
    case .quickAccess:
      switch state.step2Stage {
      case .readyToRecord:
        state.simulateStartPrerecord()
      case .prerecordArea:
        state.simulateStartRecording()
      case .recordingActive:
        state.simulateFinishRecording()
      case .videoQuickAccess:
        state.openVideoEditorFromQuickAccess()
      case .videoEditorOpen:
        state.resetStep2Flow()
      }
    case .shortcuts:
      state.resolveShortcutConflicts()
    case .permissions:
      break
    }
  }

  // MARK: - Tip

  private var tip: some View {
    HStack(alignment: .top, spacing: CH93ShotSpace.lg) {
      Image(systemName: "info.circle")
        .font(.system(size: 12))
        .foregroundStyle(CH93ShotGlassInk.faint)
        .accessibilityHidden(true)

      Text(state.currentStep.tip)
        .font(.system(size: CH93ShotOnboardingType.caption))
        .foregroundStyle(CH93ShotGlassInk.muted)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - Challenge Row

private struct ChallengeRow: View {
  var challenge: CH93ShotOnboardingChallenge
  var isDone: Bool
  var isActive: Bool

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: CH93ShotSpace.xl) {
      marker
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }

      Text(challenge.label)
        .font(.system(size: CH93ShotOnboardingType.challenge, weight: isActive ? .semibold : .regular))
        .foregroundStyle(labelInk)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: CH93ShotSpace.md)

      if !challenge.keys.isEmpty {
        CH93ShotKeycapRow(keys: challenge.keys, emphasis: isActive)
          .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }
      }
    }
    .animation(CH93ShotMotionPreferences.shared.spec(.pop).animation, value: isDone)
  }

  private var labelInk: Color {
    if isActive {
      return CH93ShotGlassInk.primary
    }
    if isDone {
      return CH93ShotGlassInk.body
    }
    return CH93ShotGlassInk.muted
  }

  /// A ring that becomes a filled disc. The check enters at 0.7 rather than 0 — nothing in the
  /// real world appears out of nothing, and a mark growing from a point reads as a pop-up.
  private var marker: some View {
    ZStack {
      Circle()
        .fill(isDone ? Color(red: 0.14, green: 0.34, blue: 1.0) : Color.clear)

      Circle()
        .strokeBorder(
          isDone ? Color.clear : CH93ShotGlassInk.primary.opacity(isActive ? 0.78 : 0.24),
          lineWidth: isActive ? 1.4 : 1
        )

      if isDone {
        Image(systemName: "checkmark")
          .font(.system(size: 9.5, weight: .bold))
          .foregroundStyle(.white)
          .transition(.scale(scale: 0.7).combined(with: .opacity))
      }
    }
    .frame(width: 18, height: 18)
    .accessibilityHidden(true)
  }
}

// MARK: - Prompt Card Style

private struct CH93ShotPromptCardButtonStyle: ButtonStyle {
  @State private var isHovered = false

  private var cardShape: RoundedRectangle {
    Radius.rect(CH93ShotRadius.card)
  }

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .overlay(
        cardShape
          .fill(CH93ShotGlassInk.fillHover.opacity(pressOpacity(configuration.isPressed)))
          .overlay(
            cardShape.strokeBorder(
              CH93ShotGlassInk.hairlineStrong,
              lineWidth: CH93ShotSurfaceGlass.specularLineWidth
            )
            .opacity(pressOpacity(configuration.isPressed))
          )
      )
      .scaleEffect(configuration.isPressed ? 0.99 : 1.0)
      .onHover { hovering in
        withAnimation(CH93ShotMotionPreferences.shared.spec(.hover).animation) { isHovered = hovering }
      }
      .animation(CH93ShotMotionPreferences.shared.spec(.anticipation).animation, value: configuration.isPressed)
  }

  private func pressOpacity(_ isPressed: Bool) -> Double {
    if isPressed {
      return 0.6
    }
    return isHovered ? 1 : 0
  }
}
