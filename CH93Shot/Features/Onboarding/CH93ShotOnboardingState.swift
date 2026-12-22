//
//  CH93ShotOnboardingState.swift
//  CH93Shot
//
//  Observable state manager for interactive onboarding, fully compatible with macOS 13.0+.
//

import AppKit
import Combine
import SwiftUI

enum MockAnnotateTool: String, CaseIterable, Identifiable {
  case arrow
  case rect
  case counter
  case blur

  var id: String { rawValue }

  var icon: String {
    switch self {
    case .arrow: return "arrow.up.right"
    case .rect: return "rectangle"
    case .counter: return "1.circle.fill"
    case .blur: return "checkerboard.rectangle"
    }
  }

  var label: String {
    switch self {
    case .arrow: return "Arrow"
    case .rect: return "Rectangle"
    case .counter: return "Counter"
    case .blur: return "Blur"
    }
  }
}

struct MockAnnotateItem: Identifiable, Equatable {
  let id = UUID()
  let tool: MockAnnotateTool
  var position: CGPoint
}

enum Step1WorkflowStage: Equatable {
  case readyToCapture
  case selectingArea
  case quickAccessFloating
  case annotateWindowOpen
}

enum Step2WorkflowStage: Equatable {
  case readyToRecord
  case prerecordArea
  case recordingActive
  case videoQuickAccess
  case videoEditorOpen
}

@MainActor
final class CH93ShotOnboardingState: ObservableObject {
  /// Which way the last step change travelled. Clicking back to an earlier step should slide the
  /// page the other way than advancing, so the motion keeps telling the truth about direction.
  enum NavigationDirection { case forward, backward }

  @Published var currentStep: CH93ShotOnboardingStep = .meetCH93Shot
  @Published var completedSteps: Set<CH93ShotOnboardingStep> = []
  @Published var completedChallenges: Set<CH93ShotOnboardingChallenge> = []
  private(set) var navigationDirection: NavigationDirection = .forward
  /// How many steps the last change jumped, so a long click-back travels further than an advance.
  private(set) var navigationDistance: Int = 1
  /// True from the moment a step change starts until the mock stage reports its glide landed.
  /// Set outside the animated transaction so AppKit-backed controls on the stage swap for their
  /// stand-ins immediately instead of lingering until the page animation ends.
  @Published var isStageInFlight: Bool = false

  init(restoreSavedStep: Bool = true) {
    if restoreSavedStep,
       let savedStepRaw = UserDefaults.standard.string(forKey: PreferencesKeys.onboardingActiveStep),
       let savedStep = CH93ShotOnboardingStep(rawValue: savedStepRaw) {
      self.currentStep = savedStep
      self.resetStateForStep(savedStep)
    }
  }

  // Step 1: Capture > Quick Access > Annotate Lifecycle State
  @Published var step1Stage: Step1WorkflowStage = .readyToCapture
  @Published var screenFlashOpacity: Double = 0
  @Published var hasAreaSelection: Bool = false
  @Published var selectedTool: MockAnnotateTool? = nil
  @Published var annotationItems: [MockAnnotateItem] = []
  @Published var isSimulatingSelection: Bool = false

  // Step 2: Screen Recording & Video Editor Lifecycle State
  @Published var step2Stage: Step2WorkflowStage = .readyToRecord
  @Published var recordingSeconds: Int = 0
  @Published var isRecordingTimerRunning: Bool = false
  @Published var isPlayingPreview: Bool = false
  @Published var isQuickAccessHovered: Bool = false
  @Published var quickAccessFeedbackText: String? = nil
  @Published var isCardPinned: Bool = false
  private var recordingTimer: Timer? = nil

  // Step 3: Shortcuts & Config Mock State
  @Published var hasConflict: Bool = true
  @Published var hasFullscreenConflict: Bool = true
  @Published var hasAreaConflict: Bool = true
  @Published var hasRecordingConflict: Bool = true
  @Published var isCheckingConflict: Bool = false
  @Published var isConfigGranted: Bool = false
  @Published var diagnosticsOptIn: Bool = true

  var isCurrentStepComplete: Bool {
    let required = currentStep.challenges
    return required.allSatisfy { completedChallenges.contains($0) }
  }

  var canGoBack: Bool {
    currentStep.stepNumber > 1
  }

  var canGoForward: Bool {
    currentStep.stepNumber < CH93ShotOnboardingStep.allCases.count
  }

  func markCurrentStepVisited() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      _ = completedSteps.insert(currentStep)
    }
  }

  func completeChallenge(_ challenge: CH93ShotOnboardingChallenge, playSound: Bool = true) {
    let wasCompleted = completedChallenges.contains(challenge)
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      completedChallenges.insert(challenge)
      if isCurrentStepComplete {
        completedSteps.insert(currentStep)
      }
    }
    if playSound && !wasCompleted {
      CH93ShotOnboardingWelcomeAudio.shared.playChallengeComplete()
    }
  }

  func setChallenge(_ challenge: CH93ShotOnboardingChallenge, completed: Bool) {
    guard completedChallenges.contains(challenge) != completed else { return }
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      if completed {
        completedChallenges.insert(challenge)
        if isCurrentStepComplete { completedSteps.insert(currentStep) }
      } else {
        completedChallenges.remove(challenge)
        completedSteps.remove(currentStep)
      }
    }
  }

  func nextStep() {
    guard let currentIndex = CH93ShotOnboardingStep.allCases.firstIndex(of: currentStep),
          currentIndex + 1 < CH93ShotOnboardingStep.allCases.count else { return }
    let next = CH93ShotOnboardingStep.allCases[currentIndex + 1]
    transition(to: next)
  }

  func previousStep() {
    guard let currentIndex = CH93ShotOnboardingStep.allCases.firstIndex(of: currentStep),
          currentIndex > 0 else { return }
    let prev = CH93ShotOnboardingStep.allCases[currentIndex - 1]
    transition(to: prev)
  }

  func transition(to step: CH93ShotOnboardingStep) {
    guard step != currentStep else { return }
    navigationDirection = step.stepNumber < currentStep.stepNumber ? .backward : .forward
    navigationDistance = abs(step.stepNumber - currentStep.stepNumber)
    if navigationDirection == .forward {
      CH93ShotOnboardingWelcomeAudio.shared.playStepForward()
    } else {
      CH93ShotOnboardingWelcomeAudio.shared.playStepBackward()
    }
    // The arriving scene is reset before the page moves and without animation, so it glides in
    // already at rest instead of replaying its own window transitions mid-flight.
    var reset = Transaction()
    reset.disablesAnimations = true
    withTransaction(reset) {
      isStageInFlight = true
      resetStateForStep(step)
    }
    withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
      currentStep = step
    }
    UserDefaults.standard.set(step.rawValue, forKey: PreferencesKeys.onboardingActiveStep)
  }

  private func resetStateForStep(_ step: CH93ShotOnboardingStep) {
    switch step {
    case .meetCH93Shot:
      step1Stage = .readyToCapture
      screenFlashOpacity = 0
      hasAreaSelection = false
      selectedTool = nil
      annotationItems = []
    case .quickAccess:
      resetStep2Flow(animated: false)
    case .shortcuts:
      hasFullscreenConflict = true
      hasAreaConflict = true
      hasRecordingConflict = true
      hasConflict = true
    case .permissions:
      break
    }
  }

  // MARK: - Interactive Simulation Actions

  func simulateAreaCapture() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      step1Stage = .selectingArea
      hasAreaSelection = true
      completeChallenge(.selectArea)
    }
  }

  func completeCaptureToQuickAccess() {
    CH93ShotOnboardingWelcomeAudio.shared.playShutterSnap()
    withAnimation(.easeOut(duration: 0.12)) {
      screenFlashOpacity = 0.65
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
      withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
        self?.screenFlashOpacity = 0
        self?.step1Stage = .quickAccessFloating
        self?.completeChallenge(.captureToQuickAccess, playSound: false)
      }
    }
  }

  func openAnnotateFromQuickAccess() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
      step1Stage = .annotateWindowOpen
      completeChallenge(.openAnnotateWindow)
    }
  }

  func resetStep1Flow() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
      step1Stage = .readyToCapture
      hasAreaSelection = false
      selectedTool = nil
      annotationItems = []
    }
  }

  func selectAnnotationTool(_ tool: MockAnnotateTool) {
    let hadChallenge = completedChallenges.contains(.addAnnotation)
    withAnimation(CH93ShotMotionPreferences.shared.spec(.hover).animation) {
      selectedTool = tool
      if !annotationItems.contains(where: { $0.tool == tool }) {
        let defaultPosition: CGPoint
        switch tool {
        case .arrow: defaultPosition = CGPoint(x: 220, y: 150)
        case .rect: defaultPosition = CGPoint(x: 140, y: 110)
        case .counter: defaultPosition = CGPoint(x: 80, y: 80)
        case .blur: defaultPosition = CGPoint(x: 180, y: 200)
        }
        annotationItems.append(MockAnnotateItem(tool: tool, position: defaultPosition))
      }
      completeChallenge(.addAnnotation)
    }
    if hadChallenge {
      CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
    }
  }

  func simulateQuickAccessAction(_ actionName: String) {
    let hadChallenge = completedChallenges.contains(.triggerQuickAction)
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      quickAccessFeedbackText = actionName
      completeChallenge(.triggerQuickAction)
    }
    if hadChallenge {
      CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
      withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
        self?.quickAccessFeedbackText = nil
      }
    }
  }

  // MARK: - Step 2: Screen Recording Simulation Actions

  func simulateStartPrerecord() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      step2Stage = .prerecordArea
      completeChallenge(.selectRecordArea)
    }
  }

  func simulateStartRecording() {
    CH93ShotOnboardingWelcomeAudio.shared.playButtonTap()
    recordingTimer?.invalidate()
    recordingTimer = nil
    recordingSeconds = 0
    isRecordingTimerRunning = true

    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      step2Stage = .recordingActive
    }

    recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        if self.recordingSeconds < 3 {
          self.recordingSeconds += 1
        }
        if self.recordingSeconds >= 3 {
          self.recordingTimer?.invalidate()
          self.recordingTimer = nil
          self.simulateFinishRecording()
        }
      }
    }
  }

  func simulateFinishRecording() {
    CH93ShotOnboardingWelcomeAudio.shared.playShutterSnap()
    recordingTimer?.invalidate()
    recordingTimer = nil
    isRecordingTimerRunning = false

    withAnimation(.easeOut(duration: 0.12)) {
      screenFlashOpacity = 0.65
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
      withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
        self?.screenFlashOpacity = 0
        self?.step2Stage = .videoQuickAccess
        self?.completeChallenge(.recordVideo3s, playSound: false)
      }
    }
  }

  func openVideoEditorFromQuickAccess() {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
      step2Stage = .videoEditorOpen
      completeChallenge(.openVideoEditor)
    }
  }

  func resetStep2Flow(animated: Bool = true) {
    recordingTimer?.invalidate()
    recordingTimer = nil
    isRecordingTimerRunning = false
    recordingSeconds = 0
    isPlayingPreview = false
    isQuickAccessHovered = false
    quickAccessFeedbackText = nil
    isCardPinned = false

    if animated {
      withAnimation(CH93ShotMotionPreferences.shared.spec(.morph).animation) {
        step2Stage = .readyToRecord
      }
    } else {
      step2Stage = .readyToRecord
    }
  }

  // MARK: - Step 3: Shortcuts & Conflict Resolution

  func updateShortcutConflicts(fullscreenConflict: Bool, areaConflict: Bool, recordingConflict: Bool) {
    withAnimation(CH93ShotMotionPreferences.shared.spec(.settle).animation) {
      hasFullscreenConflict = fullscreenConflict
      hasAreaConflict = areaConflict
      hasRecordingConflict = recordingConflict
      hasConflict = fullscreenConflict || areaConflict || recordingConflict
      if !hasConflict {
        completeChallenge(.checkShortcuts)
      } else {
        completedChallenges.remove(.checkShortcuts)
        completedSteps.remove(.shortcuts)
      }
    }
  }

  func resolveShortcutConflicts() {
    updateShortcutConflicts(fullscreenConflict: false, areaConflict: false, recordingConflict: false)
  }
}
