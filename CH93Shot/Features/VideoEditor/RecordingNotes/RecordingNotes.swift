import Foundation

/// A draft lives only in its editor window. All times refer to the rendered movie.
nonisolated struct RecordingNotes {
  struct Entry: Identifiable {
    enum Kind: String {
      case step = "Step"
      case speech = "Speech"
      case screen = "Screen"
    }

    let id = UUID()
    let time: TimeInterval
    let kind: Kind
    var text: String
    var includeText: Bool
    var picture: Data?
    var includePicture = false

    var timestamp: String { VideoEditorSubtitleWriter.timestamp(time, separator: ".") }

    var selected: Bool {
      (includeText && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        || (includePicture && picture != nil)
    }

    func matches(_ query: String) -> Bool {
      query.isEmpty || text.localizedStandardContains(query)
        || kind.rawValue.localizedStandardContains(query) || timestamp.contains(query)
    }
  }

  var entries: [Entry] = []
  var notices: [String] = []

  var markdown: String {
    var blocks = ["# Recording notes"]
    for entry in entries where entry.selected {
      blocks.append("### \(entry.timestamp) · \(entry.kind.rawValue)")
      if entry.includeText, !entry.text.isEmpty {
        // Keep recognized links, HTML, and Markdown literal, including after a line break.
        let lines = entry.text.components(separatedBy: .newlines)
        blocks.append(lines.map { "    " + $0 }.joined(separator: "\n"))
      }
      if entry.includePicture, let data = entry.picture {
        blocks.append("![Frame at \(entry.timestamp)](data:image/jpeg;base64,\(data.base64EncodedString()))")
      }
    }
    return blocks.joined(separator: "\n\n") + "\n"
  }

  static func steps(
    clicks: [RecordedClick], placements: [TimelineSequence.Placement], map: TimelineSequenceMap
  ) -> [Entry] {
    var steps: [Entry] = []
    for placement in placements where placement.clip.isPrimary {
      for click in clicks where click.phase == .down && placement.clip.contains(sourceTime: click.time) {
        guard !placement.clip.redactions.contains(where: { $0.covers(click.time, frameDuration: 0) }) else { continue }
        let time = map.toOutput(placement.sequenceTime(atSource: click.time))
        let action = switch click.button {
        case .left: "Click"
        case .right: "Right-click"
        case .other: "Press a mouse button"
        }
        steps.append(Entry(time: time, kind: .step, text: action, includeText: true))
      }
    }
    return steps.sorted { $0.time < $1.time }
  }

  /// Prefer explicit timeline markers. Otherwise sample across the edit, snapping to nearby clicks.
  static func frameTimes(duration: TimeInterval, bookmarks: [TimeInterval]?, steps: [Entry]) -> [TimeInterval] {
    guard duration.isFinite, duration > 0 else { return [] }
    if let bookmarks {
      return Array(bookmarks.filter { $0 >= 0 && $0 < duration }.sorted().prefix(12))
    }
    let count = Int(min(8, ceil(duration / 5)))
    let width = duration / Double(count)
    return (0 ..< count).map { i in
      let start = Double(i) * width
      let end = start + width
      return steps.first(where: { $0.time >= start && $0.time < end })?.time ?? (start + width / 2)
    }
  }
}
