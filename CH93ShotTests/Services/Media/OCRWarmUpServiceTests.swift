//
//  OCRWarmUpServiceTests.swift
//  CH93ShotTests
//
//  The launch warm-up only compiles the recognizer if its sample image has text in it.
//

@testable import CH93Shot
import XCTest

@MainActor
final class OCRWarmUpServiceTests: XCTestCase {
  func testSampleImage_isRecognizedByVision() async throws {
    try skipIfRunningInCI("Vision OCR is nondeterministic in CI")

    let image = try XCTUnwrap(OCRWarmUpService.makeSampleImage())
    let profile = VisionOCRProfile.resolve(for: OCRRequest(image: image, preferredLanguageIdentifier: "en"))

    let observations = try await VisionOCRWorker.recognizeText(
      in: image,
      configuration: profile.recognitionConfiguration,
      qos: .utility
    )

    let text = observations.compactMap { $0.candidates.first?.string }.joined(separator: " ")
    XCTAssertTrue(text.contains("CH93Shot"), "recognized: \(text)")
  }
}
