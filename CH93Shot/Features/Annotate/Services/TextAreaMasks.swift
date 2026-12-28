import AppKit
import SwiftUI
import Vision

/// Geometry only. No recognized characters are saved or sent to the clipboard.
nonisolated enum TextAreaMasks {
  static func detect(_ image: CGImage, size: CGSize, area: CGRect) -> [CGRect] {
    guard size.width > 0, size.height > 0, !area.isEmpty else { return [] }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.minimumTextHeight = 0.002
    request.regionOfInterest = area.applying(.init(scaleX: 1 / size.width, y: 1 / size.height))
    do { try VNImageRequestHandler(cgImage: image).perform([request]) }
    catch { return [] }
    return boxes((request.results ?? []).map(\.boundingBox), size: size, area: area)
  }

  static func boxes(_ normalized: [CGRect], size: CGSize, area: CGRect) -> [CGRect] {
    normalized.compactMap { box in
      let line = AnnotateTextSnapDetector.imagePointRect(fromVisionBoundingBox: box, imagePointSize: size)
      guard !line.isEmpty, line.intersects(area) else { return nil }
      let pad = max(2, ceil(line.height * 0.18))
      return line.insetBy(dx: -pad, dy: -pad).integral.intersection(area)
    }
  }

  @MainActor static func mask(_ bounds: CGRect) -> AnnotationItem {
    AnnotationItem(type: .filledRectangle, bounds: bounds,
      properties: AnnotationProperties(strokeColor: .black, fillColor: .black, strokeWidth: 1))
  }
}
