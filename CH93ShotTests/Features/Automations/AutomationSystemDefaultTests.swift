//
//  AutomationSystemDefaultTests.swift
//  CH93ShotTests
//
//  Milestone 6 phase 01: the after-capture matrix as default automations.
//  Parity: every matrix combination × capture type × runtime flag runs the
//  same effects, in the same order, as the legacy `executeActions`.
//

import XCTest
@testable import CH93Shot

@MainActor
final class AutomationSystemDefaultTests: XCTestCase {
  private var directory: URL!
  private var screenshot: URL!
  private var recording: URL!
  private var suiteName: String!
  private var defaults: UserDefaults!

  override func setUpWithError() throws {
    try super.setUpWithError()
    directory = FileManager.default.temporaryDirectory.appendingPathComponent("AutomationSystemDefaultTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    screenshot = directory.appendingPathComponent("CH93Shot_shot.png")
    try Data([0x89, 0x50, 0x4E, 0x47]).write(to: screenshot)
    recording = directory.appendingPathComponent("CH93Shot_rec.mp4")
    try Data([0, 1, 2, 3]).write(to: recording)
    suiteName = "AutomationSystemDefaultTests.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
    defaults.removePersistentDomain(forName: suiteName)
    try super.tearDownWithError()
  }

  /// All combinations, including unsupported actions for each capture type.
  private static var allMatrices: [[AfterCaptureAction: Bool]] {
    (0..<64).map { bits in
      [
        .save: bits & 1 != 0,
        .copyFile: bits & 2 != 0,
        .showQuickAccess: bits & 4 != 0,
        .openAnnotate: bits & 8 != 0,
        .pin: bits & 16 != 0,
        .openVideoEditor: bits & 32 != 0,
      ]
    }
  }

  /// Expected delivery order, independent of the automation builder.
  private static func golden(
    _ type: CaptureType,
    _ matrix: [AfterCaptureAction: Bool],
    pin: Bool,
    skipQuickAccess: Bool
  ) -> [AutomationStepKind] {
    var effects: [AutomationStepKind] = []
    if matrix[.copyFile]! { effects.append(.copyFile) }
    if matrix[.showQuickAccess]!, !skipQuickAccess { effects.append(.showQuickAccess) }
    if type == .screenshot, pin || matrix[.pin] == true { effects.append(.pin) }
    if type == .screenshot, matrix[.openAnnotate]! { effects.append(.openAnnotate) }
    if type == .recording, matrix[.openVideoEditor] == true { effects.append(.openVideoEditor) }
    return effects
  }

  // MARK: - Parity

  func testEveryMatrixCombinationRunsLegacyEffectsInOrder() async throws {
    for type in CaptureType.allCases {
      for matrix in Self.allMatrices {
        for pin in [false, true] {
          for skipQuickAccess in [false, true] {
            let environment = FakeAutomationEnvironment()
            let runner = AutomationRunner(environment: environment)
            let automation = AutomationSystemDefault.make(for: type, matrix: matrix)
            let file: URL = type == .screenshot ? screenshot : recording

            let result = await runner.runDefault(
              automation,
              type: type,
              files: [file],
              pinToScreen: pin,
              skipQuickAccess: skipQuickAccess
            )

            let label = "\(type) \(matrix.filter(\.value).keys.map(\.rawValue).sorted()) pin=\(pin) skip=\(skipQuickAccess)"
            let expected = Self.golden(type, matrix, pin: pin, skipQuickAccess: skipQuickAccess)
            XCTAssertEqual(environment.events, expected, label)
            XCTAssertEqual(
              AutomationSystemDefault.legacyEffects(type: type, matrix: matrix, pinToScreen: pin, skipQuickAccess: skipQuickAccess),
              expected,
              label
            )
            XCTAssertEqual(result?.outcome, .succeeded, label)
            // Every standard capture lands in History, as before.
            XCTAssertEqual(environment.history, [file], label)
            // Screenshots get the default canvas preset, recordings don't.
            XCTAssertEqual(environment.preparedScreenshots, type == .screenshot ? [file] : [], label)
            // Quiet: no HUD, no activity log entry, no notification.
            // (Step titles still flow; the HUD ignores a run it never started.)
            XCTAssertFalse(environment.runUpdates.contains { if case .started = $0 { true } else { false } }, label)
            XCTAssertTrue(environment.runRecords.isEmpty, label)
            XCTAssertTrue(environment.notifications.isEmpty, label)
            // Video copies go through the file-reference path, like `copyToClipboard(isVideo:)`.
            if matrix[.copyFile]! {
              XCTAssertEqual(type == .screenshot ? environment.copiedImages : environment.copiedMedia.map { [$0] }, [[file]], label)
            }
          }
        }
      }
    }
  }

  func testBatchScreenshotsCopyAllShowEachAndAnnotateFirst() async throws {
    let second = directory.appendingPathComponent("CH93Shot_shot2.png")
    try Data([0x89, 0x50, 0x4E, 0x47]).write(to: second)
    let environment = FakeAutomationEnvironment()
    let runner = AutomationRunner(environment: environment)
    let matrix: [AfterCaptureAction: Bool] = [.save: true, .copyFile: true, .showQuickAccess: true, .openAnnotate: true]

    await runner.runDefault(AutomationSystemDefault.make(for: .screenshot, matrix: matrix), type: .screenshot, files: [screenshot, second])

    XCTAssertEqual(environment.copiedImages, [[screenshot, second]])
    XCTAssertEqual(environment.quickAccessShown, [screenshot, second])
    XCTAssertEqual(environment.annotated.map(\.0), [screenshot])
    XCTAssertEqual(environment.history, [screenshot, second])
  }

  func testCustomPipelineIsReportedAndLogged() async throws {
    let environment = FakeAutomationEnvironment()
    let runner = AutomationRunner(environment: environment)
    var automation = AutomationSystemDefault.make(for: .screenshot, matrix: AutomationSystemDefault.defaultMatrix(for: .screenshot))
    automation.steps.append(AutomationStep(.notify))
    XCTAssertTrue(automation.isCustomizedSystemDefault)

    await runner.runDefault(automation, type: .screenshot, files: [screenshot])

    XCTAssertEqual(environment.runRecords.count, 1)
    XCTAssertEqual(environment.runRecords.first?.invocation, AutomationInvocation.afterCapture.rawValue)
    XCTAssertFalse(environment.runUpdates.isEmpty)
    XCTAssertEqual(environment.notifications.count, 1)
  }

  func testUnreviewedImportedDefaultRunsItsSimpleForm() async throws {
    let environment = FakeAutomationEnvironment()
    let runner = AutomationRunner(environment: environment)
    var imported = AutomationSystemDefault.make(for: .screenshot, matrix: AutomationSystemDefault.defaultMatrix(for: .screenshot))
    imported.steps.append(AutomationStep(.webhook(AutomationWebhookConfig())))
    imported.needsReview = true

    await runner.runDefault(imported, type: .screenshot, files: [screenshot])

    XCTAssertEqual(environment.events, [.copyFile, .showQuickAccess])
    XCTAssertTrue(environment.sentRequests.isEmpty, "Unreviewed webhook never runs")
  }

  // MARK: - Automatic sharing

  func testAutoUploadRecognizesExistingOptInAndRoundTripsWithoutDuplicates() {
    let store = AutomationStore(defaults: defaults)
    let previous = store.defaultAutomation(for: .screenshot)
    XCTAssertEqual(store.autoUploadState(for: .screenshot), .off)
    var optedIn = previous
    optedIn.steps += [AutomationStep(.upload(.init())), AutomationStep(.copyLink(.init()))]
    store.update(optedIn)

    let reloaded = AutomationStore(defaults: defaults)
    XCTAssertEqual(reloaded.autoUploadState(for: .screenshot), .on)
    reloaded.setAutoUpload(true, for: .screenshot)
    XCTAssertEqual(reloaded.defaultAutomation(for: .screenshot), optedIn)
    reloaded.setAutoUpload(false, for: .screenshot)
    XCTAssertEqual(reloaded.defaultAutomation(for: .screenshot), previous)
    XCTAssertEqual(reloaded.autoUploadState(for: .recording), .off)
  }

  func testMatrixEditsKeepManagedUploadsLastAndPreserveStepIDs() {
    let store = AutomationStore(defaults: defaults)
    for type in CaptureType.allCases {
      XCTAssertEqual(store.defaultAutomation(for: type).activeActions.map(\.kind), [.copyFile, .showQuickAccess])
      store.setAutoUpload(true, for: type)
      let pair = store.defaultAutomation(for: type).steps.suffix(2)
      XCTAssertTrue(store.canEditDefaultMatrix(for: type))
      store.setDefaultMatrixAction(.showQuickAccess, for: type, enabled: false)
      store.setDefaultMatrixAction(.openAnnotate, for: type, enabled: true)
      store.setDefaultMatrixAction(.openVideoEditor, for: type, enabled: true)
      store.setDefaultMatrixAction(.pin, for: type, enabled: true)
      let expected: [AutomationStepKind] = type == .screenshot ? [.copyFile, .pin, .openAnnotate] : [.copyFile, .openVideoEditor]
      let updated = store.defaultAutomation(for: type)
      XCTAssertEqual(updated.activeActions.map(\.kind), expected + [.upload, .copyLink])
      XCTAssertEqual(updated.steps.suffix(2), pair)
      store.setAutoUpload(false, for: type)
      XCTAssertEqual(store.defaultAutomation(for: type).activeActions.map(\.kind), expected)
    }
  }

  func testAutoUploadLeavesCustomAndDisabledStepsIntact() {
    let store = AutomationStore(defaults: defaults)
    let upload = AutomationStep(.upload(.init()))
    let link = AutomationStep(.copyLink(.init()))
    let customSteps: [[AutomationStep]] = [
      [AutomationStep(.upload(.init(destination: .customUploader(UUID())))), link],
      [upload, AutomationStep(.copyLink(.init(style: .markdown)))],
      [AutomationStep(.upload(.init()), isEnabled: false), link],
      [upload, AutomationStep(.copyLink(.init()), isEnabled: false)],
      [AutomationStep(.upload(.init()), onFailure: .continue), link],
      [link], [upload], [link, upload], [upload, link, .init(.notify)], [upload, upload, link],
    ]
    for steps in customSteps {
      var custom = store.defaultAutomation(for: .recording)
      custom.steps = steps
      store.update(custom)
      XCTAssertEqual(store.autoUploadState(for: .recording), .custom)
      store.setAutoUpload(true, for: .recording)
      XCTAssertEqual(store.defaultAutomation(for: .recording), custom)
      store.setAutoUpload(false, for: .recording)
      XCTAssertEqual(store.defaultAutomation(for: .recording), custom)
    }
  }

  func testAutoUploadCannotEvictDetachedCanvasSteps() {
    let store = AutomationStore(defaults: defaults)
    var custom = store.defaultAutomation(for: .recording)
    let count = Automation.maxSteps - custom.steps.count - 1
    custom.canvas = AutomationCanvasLayout(detached: [(0..<count).map { _ in AutomationStep(.notify) }])
    store.update(custom)
    store.setAutoUpload(true, for: .recording)
    XCTAssertEqual(store.defaultAutomation(for: .recording), custom)
  }

  func testDisconnectDisarmsBothDefaultsAndPreservesCustomStepsAcrossRelaunch() async {
    let store = AutomationStore(defaults: defaults)
    let original = store.defaultAutomation(for: .recording)
    store.setAutoUpload(true, for: .recording)
    var custom = store.defaultAutomation(for: .screenshot)
    custom.steps += [AutomationStep(.upload(.init())), AutomationStep(.copyLink(.init(style: .markdown)))]
    store.update(custom)
    XCTAssertTrue(store.isAutoUploadEnabled(for: .screenshot))
    store.disarmAutoUploads()
    store.disarmAutoUploads()

    let reloaded = AutomationStore(defaults: defaults)
    XCTAssertEqual(reloaded.defaultAutomation(for: .recording), original)
    let paused = reloaded.defaultAutomation(for: .screenshot)
    XCTAssertEqual(paused.steps, custom.steps)
    XCTAssertTrue(paused.needsReview)
    XCTAssertFalse(reloaded.isAutoUploadEnabled(for: .screenshot))
    let environment = FakeAutomationEnvironment()
    let runner = AutomationRunner(environment: environment)
    await runner.runDefault(paused, type: .screenshot, files: [screenshot])
    XCTAssertTrue(environment.uploaded.isEmpty)
    XCTAssertEqual(environment.events, [.copyFile, .showQuickAccess])
    await runner.runDefault(custom, type: .screenshot, files: [screenshot])
    XCTAssertEqual(environment.uploaded, [screenshot])
  }

  func testDisconnectFollowsDefaultProviderReferencesAndLeavesExplicitDestinationsAlone() {
    let store = AutomationStore(defaults: defaults)
    let child = Automation(name: "Send", source: .input, steps: [AutomationStep(.upload(.init()))])
    XCTAssertTrue(store.add(child))
    var parent = store.defaultAutomation(for: .screenshot)
    parent.steps.append(AutomationStep(.runAutomation(.init(automationID: child.id))))
    store.update(parent)
    var custom = store.defaultAutomation(for: .recording)
    custom.steps.append(AutomationStep(.upload(.init(destination: .customUploader(UUID())))))
    store.update(custom)

    store.disarmAutoUploads()

    XCTAssertTrue(store.defaultAutomation(for: .screenshot).needsReview)
    XCTAssertEqual(store.defaultAutomation(for: .recording), custom)
    XCTAssertEqual(store.automation(id: child.id), child.normalized())
  }

  func testImportCannotArmAnUploadThroughAnExistingAfterCaptureReference() {
    let store = AutomationStore(defaults: defaults)
    var child = Automation(name: "Process", source: .input, steps: [AutomationStep(.notify)])
    XCTAssertTrue(store.add(child))
    var caller = store.defaultAutomation(for: .recording)
    caller.steps.append(AutomationStep(.runAutomation(.init(automationID: child.id))))
    store.update(caller)

    child.steps.append(AutomationStep(.upload(.init())))
    store.replaceAll([child])

    XCTAssertTrue(store.defaultAutomation(for: .recording).needsReview)
    XCTAssertFalse(store.isAutoUploadEnabled(for: .recording))
    XCTAssertEqual(store.automation(id: child.id), child.normalized())
  }

  func testImportedPairCannotBeArmedByCloudOrMatrixEdits() async {
    let store = AutomationStore(defaults: defaults)
    var incoming = store.defaultAutomation(for: .screenshot)
    incoming.steps += [AutomationStep(.upload(.init())), AutomationStep(.copyLink(.init()))]
    store.replaceSystemDefaults([incoming])
    store.setAutoUpload(false, for: .screenshot)
    store.setAutoUpload(true, for: .screenshot)
    store.setDefaultMatrixAction(.save, for: .screenshot, enabled: false)

    let pending = store.defaultAutomation(for: .screenshot)
    XCTAssertTrue(pending.needsReview)
    XCTAssertEqual(pending.steps, incoming.steps)
    XCTAssertEqual(store.autoUploadState(for: .screenshot), .custom)
    let environment = FakeAutomationEnvironment()
    await AutomationRunner(environment: environment).runDefault(pending, type: .screenshot, files: [screenshot])
    XCTAssertTrue(environment.uploaded.isEmpty)
  }

  // MARK: - Projection

  func testProjectionRoundTripsEveryMatrix() {
    for type in CaptureType.allCases {
      for matrix in Self.allMatrices {
        var expected = matrix
        if type == .recording {
          expected[.openAnnotate] = false
          expected[.pin] = false
        } else {
          expected[.openVideoEditor] = false
        }
        let automation = AutomationSystemDefault.make(for: type, matrix: matrix)
        XCTAssertEqual(AutomationSystemDefault.project(automation, type: type), expected)
        XCTAssertFalse(automation.isCustomizedSystemDefault)
        XCTAssertTrue(automation.isSystemDefault)
        XCTAssertEqual(automation.systemCaptureType, type)
      }
    }
  }

  func testProjectionRejectsCustomPipelines() {
    let base = AutomationSystemDefault.make(for: .screenshot, matrix: AutomationSystemDefault.defaultMatrix(for: .screenshot))

    var extra = base
    extra.steps.append(AutomationStep(.upload(AutomationUploadConfig())))
    XCTAssertNil(AutomationSystemDefault.project(extra, type: .screenshot))

    var reordered = base
    reordered.steps.reverse()
    XCTAssertNil(AutomationSystemDefault.project(reordered, type: .screenshot))

    var disabled = base
    disabled.steps[0].isEnabled = false
    XCTAssertNil(AutomationSystemDefault.project(disabled, type: .screenshot))
    // Lenient: a disabled copy step reads as "copy off".
    XCTAssertEqual(AutomationSystemDefault.lenientMatrix(disabled, type: .screenshot)[.copyFile], false)
  }

  func testSettingACellOnASimplePipelineKeepsStepIDs() throws {
    let base = AutomationSystemDefault.make(for: .screenshot, matrix: AutomationSystemDefault.defaultMatrix(for: .screenshot))
    let copyID = try XCTUnwrap(base.steps.first { $0.action?.kind == .copyFile }?.id)

    let changed = AutomationSystemDefault.setting(.openAnnotate, to: true, in: base, type: .screenshot)

    XCTAssertEqual(changed.steps.compactMap(\.action?.kind), [.copyFile, .showQuickAccess, .openAnnotate])
    XCTAssertEqual(changed.steps.first?.id, copyID)
    let saveOff = AutomationSystemDefault.setting(.save, to: false, in: changed, type: .screenshot)
    XCTAssertEqual(saveOff.captureSpec?.saveToExportDirectory, false)
  }

  func testSettingACellOnACustomPipelineOnlyTouchesThatKind() {
    var custom = AutomationSystemDefault.make(for: .screenshot, matrix: AutomationSystemDefault.defaultMatrix(for: .screenshot))
    custom.steps.append(AutomationStep(.upload(AutomationUploadConfig())))

    let noQuickAccess = AutomationSystemDefault.setting(.showQuickAccess, to: false, in: custom, type: .screenshot)
    XCTAssertEqual(noQuickAccess.steps.compactMap(\.action?.kind), [.copyFile, .upload])

    let withAnnotate = AutomationSystemDefault.setting(.openAnnotate, to: true, in: noQuickAccess, type: .screenshot)
    XCTAssertEqual(withAnnotate.steps.compactMap(\.action?.kind), [.copyFile, .upload, .openAnnotate])

    let backQuickAccess = AutomationSystemDefault.setting(.showQuickAccess, to: true, in: withAnnotate, type: .screenshot)
    XCTAssertEqual(backQuickAccess.steps.compactMap(\.action?.kind), [.copyFile, .upload, .showQuickAccess, .openAnnotate])
  }

  func testRuntimeFlagsInsertPinBeforeAnnotateAndDropQuickAccess() {
    let matrix: [AfterCaptureAction: Bool] = [.save: true, .copyFile: true, .showQuickAccess: true, .openAnnotate: true]
    let steps = AutomationSystemDefault.make(for: .screenshot, matrix: matrix).steps

    let pinned = AutomationSystemDefault.runtimeSteps(steps, type: .screenshot, pinToScreen: true, skipQuickAccess: false)
    XCTAssertEqual(pinned.compactMap(\.action?.kind), [.copyFile, .showQuickAccess, .pin, .openAnnotate])

    let skipped = AutomationSystemDefault.runtimeSteps(steps, type: .screenshot, pinToScreen: false, skipQuickAccess: true)
    XCTAssertEqual(skipped.compactMap(\.action?.kind), [.copyFile, .openAnnotate])

    // Recordings never pin.
    let recordingSteps = AutomationSystemDefault.make(for: .recording, matrix: matrix).steps
    XCTAssertEqual(
      AutomationSystemDefault.runtimeSteps(recordingSteps, type: .recording, pinToScreen: true, skipQuickAccess: false).compactMap(\.action?.kind),
      [.copyFile, .showQuickAccess]
    )
  }

  func testNormalizedKeepsAnEmptyDefaultAndDropsTriggers() {
    let off: [AfterCaptureAction: Bool] = [.save: false, .copyFile: false, .showQuickAccess: false, .openAnnotate: false]
    var automation = AutomationSystemDefault.make(for: .screenshot, matrix: off)
    automation.triggers = [.menuBar, .quickAccessAction]
    automation.isEnabled = false
    automation.externalInvocation = true

    let normalized = automation.normalized()

    XCTAssertTrue(normalized.steps.isEmpty)
    XCTAssertTrue(normalized.triggers.isEmpty)
    XCTAssertTrue(normalized.isEnabled)
    XCTAssertFalse(normalized.externalInvocation)
  }

  // MARK: - Store migration

  func testFirstLaunchMigratesTheStoredMatrix() throws {
    let screenshotMatrix: [AfterCaptureAction: Bool] = [
      .save: false, .copyFile: true, .showQuickAccess: false, .openAnnotate: true, .pin: false, .openVideoEditor: false,
    ]
    let store = AutomationStore(defaults: defaults, matrix: { type in
      type == .screenshot ? screenshotMatrix : AutomationSystemDefault.defaultMatrix(for: type)
    })

    let screenshotDefault = store.defaultAutomation(for: .screenshot)
    XCTAssertEqual(AutomationSystemDefault.project(screenshotDefault, type: .screenshot), screenshotMatrix)
    XCTAssertEqual(screenshotDefault.id, AutomationSystemDefault.id(for: .screenshot))
    XCTAssertEqual(store.systemAutomations.count, 2)
    // Not in the user list, not counted against the cap.
    XCTAssertFalse(store.automations.contains { $0.isSystemDefault })
    XCTAssertNotNil(defaults.data(forKey: PreferencesKeys.automationsSystemDefaults))

    // A later launch reads the stored automations, not the matrix.
    let reloaded = AutomationStore(defaults: defaults, matrix: { _ in
      [.save: true, .copyFile: false, .showQuickAccess: false, .openAnnotate: false]
    })
    XCTAssertEqual(reloaded.defaultAutomation(for: .screenshot), screenshotDefault)
  }

  func testMatrixChangesMirrorIntoTheLegacyKey() {
    let store = AutomationStore(defaults: defaults)
    var mirrored: [CaptureType: [AfterCaptureAction: Bool]] = [:]
    store.onSystemDefaultChanged = { mirrored[$0] = $1 }

    store.setDefaultMatrixAction(.showQuickAccess, for: .recording, enabled: false)

    XCTAssertEqual(mirrored[.recording]?[.showQuickAccess], false)
    XCTAssertEqual(store.defaultAutomation(for: .recording).steps.compactMap(\.action?.kind), [.copyFile])
  }

  func testPreferencesSetterWritesTheDefaultAutomation() {
    let preferences = PreferencesManager(defaults: defaults)
    let store = AutomationStore(defaults: defaults, matrix: { preferences.storedMatrix(for: $0) })
    store.onSystemDefaultChanged = { preferences.adoptDefaultAutomationMatrix($1, for: $0) }
    preferences.defaultAutomationWriter = { store.setDefaultMatrixAction($0, for: $1, enabled: $2) }

    preferences.setAction(.openAnnotate, for: .screenshot, enabled: true)

    XCTAssertTrue(store.defaultAutomation(for: .screenshot).contains(.openAnnotate))
    XCTAssertTrue(preferences.isActionEnabled(.openAnnotate, for: .screenshot))
    // Downgrade path: the legacy key a previous build reads holds the change.
    XCTAssertTrue(PreferencesManager(defaults: defaults).isActionEnabled(.openAnnotate, for: .screenshot))
  }

  func testEditorSaveOfACustomPipelineMirrorsLenientMatrix() {
    let preferences = PreferencesManager(defaults: defaults)
    let store = AutomationStore(defaults: defaults, matrix: { preferences.storedMatrix(for: $0) })
    store.onSystemDefaultChanged = { preferences.adoptDefaultAutomationMatrix($1, for: $0) }
    var custom = store.defaultAutomation(for: .screenshot)
    custom.steps = [AutomationStep(.upload(AutomationUploadConfig())), AutomationStep(.copyLink(AutomationLinkTemplate()))]

    store.update(custom)

    XCTAssertTrue(store.defaultAutomation(for: .screenshot).isCustomizedSystemDefault)
    XCTAssertFalse(preferences.isActionEnabled(.copyFile, for: .screenshot))
    XCTAssertFalse(preferences.isActionEnabled(.showQuickAccess, for: .screenshot))

    store.resetDefaultAutomation(for: .screenshot)
    XCTAssertFalse(store.defaultAutomation(for: .screenshot).isCustomizedSystemDefault)
    XCTAssertTrue(store.defaultAutomation(for: .screenshot).steps.isEmpty)
  }

  func testSystemDefaultsCannotBeAddedDuplicatedOrDeleted() {
    let store = AutomationStore(defaults: defaults)
    let system = store.defaultAutomation(for: .screenshot)

    XCTAssertFalse(store.add(system))
    XCTAssertNil(store.duplicate(id: system.id))
    store.delete(id: system.id)
    XCTAssertEqual(store.defaultAutomation(for: .screenshot), system)
  }

  func testReplaceAllRoutesSystemEntriesToTheDefaults() {
    let store = AutomationStore(defaults: defaults)
    var imported = store.defaultAutomation(for: .recording)
    imported.steps = []
    let user = Automation(name: "Mine", source: .input, steps: [AutomationStep(.copyFile)])

    store.replaceAll([imported, user])

    XCTAssertEqual(store.automations.map(\.name), ["Mine"])
    XCTAssertTrue(store.defaultAutomation(for: .recording).steps.isEmpty)
  }
}
