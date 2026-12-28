import CoreGraphics
import Foundation

/// Stored on a clip in source seconds, with a top-left, unit-square rectangle.
/// Splitting, trimming, moving and duplicating a clip all keep the same source coordinates.
nonisolated struct VideoRedaction: Identifiable, Equatable, Hashable, Codable, Sendable {
  let id: UUID
  let rect: CGRect
  let start: TimeInterval
  let end: TimeInterval

  init?(id: UUID = UUID(), rect: CGRect, start: TimeInterval, end: TimeInterval) {
    guard start.isFinite, end.isFinite, start >= 0, end > start,
          rect.size.width > 0, rect.size.height > 0,
          rect.minX >= 0, rect.minY >= 0, rect.maxX <= 1, rect.maxY <= 1 else { return nil }
    self.id = id
    self.rect = rect
    self.start = start
    self.end = end
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let valid = try Self(
      id: c.decode(UUID.self, forKey: .id),
      rect: c.decode(CGRect.self, forKey: .rect),
      start: c.decode(TimeInterval.self, forKey: .start),
      end: c.decode(TimeInterval.self, forKey: .end)
    ) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid video mask"))
    }
    self = valid
  }

  func clipped(to range: ClosedRange<TimeInterval>) -> Self? {
    Self(id: id, rect: rect, start: max(start, range.lowerBound), end: min(end, range.upperBound))
  }

  /// Both the structural preview and the compact, speed-adjusted export use this mapping.
  /// Cover the whole dissolve whenever it samples a protected interval on either track.
  static func projected(
    onto placements: [TimelineSequence.Placement],
    mapTime: (TimeInterval) -> TimeInterval = { $0 },
    crossfades: [ClosedRange<TimeInterval>]
  ) -> [Self] {
    var result: [Self] = []
    for placement in placements {
      for mask in placement.clip.redactions {
        guard let visible = mask.clipped(to: placement.clip.sourceRange) else { continue }
        var start = mapTime(placement.sequenceTime(atSource: visible.start))
        var end = mapTime(placement.sequenceTime(atSource: visible.end))
        for fade in crossfades where fade.lowerBound < end && fade.upperBound > start {
          start = min(start, fade.lowerBound)
          end = max(end, fade.upperBound)
        }
        if let mapped = Self(id: mask.id, rect: mask.rect, start: start, end: end) {
          result.append(mapped)
        }
      }
    }
    return result
  }

  func covers(_ time: TimeInterval, frameDuration: TimeInterval) -> Bool {
    // Include a frame straddling either boundary, including rounding to the 600 Hz composition clock.
    time + frameDuration > start - 1.0 / 600 && time < end + 1.0 / 600
  }
}

/// A normalized top-left crop. Use the same transform for drag input, preview and export.
nonisolated struct VideoRedactionTransform {
  let crop: CGRect
  let shutter: VideoEditorMotionBlurEngine.ShutterPlan

  init(zoom: CGFloat, center: CGPoint, shutter: VideoEditorMotionBlurEngine.ShutterPlan = .inactive) {
    let ciCrop = ZoomCalculator.calculateCropRect(center: center, zoomLevel: zoom, frameSize: CGSize(width: 1, height: 1))
    crop = CGRect(x: ciCrop.minX, y: 1 - ciCrop.maxY, width: ciCrop.width, height: ciCrop.height)
    self.shutter = shutter
  }

  func sourceRect(for selection: CGRect, in size: CGSize) -> CGRect {
    let clipped = selection.standardized.intersection(CGRect(origin: .zero, size: size))
    guard !clipped.isNull, size.width > 0, size.height > 0 else { return .zero }
    return CGRect(
      x: crop.minX + clipped.minX / size.width * crop.width,
      y: crop.minY + clipped.minY / size.height * crop.height,
      width: clipped.width / size.width * crop.width,
      height: clipped.height / size.height * crop.height
    ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
  }

  func displayRect(for rect: CGRect, in size: CGSize) -> CGRect {
    func projected(_ window: CGRect) -> CGRect {
      CGRect(
        x: (rect.minX - window.minX) / window.width * size.width,
        y: (rect.minY - window.minY) / window.height * size.height,
        width: rect.width / window.width * size.width,
        height: rect.height / window.height * size.height
      )
    }
    var bounds = projected(crop)
    if shutter.isActive {
      for tap in shutter.taps {
        bounds = bounds.union(projected(CGRect(
          x: CGFloat(tap.uvMinX), y: CGFloat(tap.uvMinY),
          width: CGFloat(tap.uvSpanX), height: CGFloat(tap.uvSpanY)
        )))
      }
    }
    return bounds.integral.intersection(CGRect(origin: .zero, size: size))
  }
}

/// Per-source geometry for the custom compositor, which receives native, unrotated pixels.
/// AVPlayer displays each clip aspect-fitted inside the primary video's oriented bounds.
nonisolated struct VideoRedactionExport {
  struct Source {
    let start: TimeInterval
    let transform: CGAffineTransform
  }

  let masks: [VideoRedaction]
  let sources: [Source]
  let size: CGSize

  func transform(at time: TimeInterval) -> CGAffineTransform {
    sources.last(where: { $0.start <= time })?.transform ?? .identity
  }
}
