import AppKit
import SwiftUI
import Vision

/// Geometry only. No recognized characters are saved or sent to the clipboard.
nonisolated enum TextAreaMasks {
  static func detect(_ image: CGImage, size: CGSize, area: CGRect) -> [CGRect] {
    guard size.width > 0, size.height > 0, !area.isEmpty else { return [] }
    // Vision reports boxes relative to the area it reads. Give it only the selected
    // pixels, then map the actual integral crop back into bottom-left image points.
    let sx = CGFloat(image.width) / size.width
    let sy = CGFloat(image.height) / size.height
    let pixels = CGRect(x: area.minX * sx, y: (size.height - area.maxY) * sy,
                        width: area.width * sx, height: area.height * sy).integral
      .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard !pixels.isEmpty, let crop = image.cropping(to: pixels) else { return [] }
    let region = CGRect(x: pixels.minX / sx, y: size.height - pixels.maxY / sy,
                        width: pixels.width / sx, height: pixels.height / sy)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.minimumTextHeight = 0.002
    do { try VNImageRequestHandler(cgImage: crop).perform([request]) }
    catch { return [] }
    let localArea = area.offsetBy(dx: -region.minX, dy: -region.minY)
    return boxes((request.results ?? []).map(\.boundingBox), size: region.size, area: localArea)
      .map { $0.offsetBy(dx: region.minX, dy: region.minY) }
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
