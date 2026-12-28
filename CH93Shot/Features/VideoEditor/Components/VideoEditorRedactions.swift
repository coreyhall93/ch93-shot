import AVFoundation
import SwiftUI

extension VideoEditorState {
  var isDrawingRedactions: Bool {
    !isGIF && isLeftSidebarVisible && leftSidebarPanel == .redactions
  }

  func addRedaction(rect: CGRect) {
    guard !isGIF, !isExporting,
          let placement = TimelineSequence.activePlacement(at: currentTime.seconds, in: placements),
          placement.clip.redactions.count < PersistedVideoEditorEditState.maxDecodedItems,
          let mask = VideoRedaction(
            rect: rect, start: placement.sourceTime(at: currentTime.seconds), end: placement.clip.sourceEnd
          ) else { return }
    pause()
    var updated = clips
    updated[placement.index].redactions.append(mask)
    applyClipsReplacing(updated)
  }

  func replaceRedaction(clipID: UUID, maskID: UUID, with replacement: VideoRedaction?) {
    guard !isExporting, let i = clips.firstIndex(where: { $0.id == clipID }),
          let j = clips[i].redactions.firstIndex(where: { $0.id == maskID }) else { return }
    var updated = clips
    if let replacement {
      guard replacement.id == maskID else { return }
      updated[i].redactions[j] = replacement
    } else {
      updated[i].redactions.remove(at: j)
    }
    applyClipsReplacing(updated)
  }

  var previewRedactions: [VideoRedaction] {
    let fades = abuttingClipSeams.compactMap { seam -> ClosedRange<TimeInterval>? in
      guard seam.transition?.style == .crossfade, seam.effectiveDuration > 0 else { return nil }
      let half = seam.effectiveDuration / 2
      return (seam.cutTime - half) ... (seam.cutTime + half)
    }
    return VideoRedaction.projected(onto: placements, crossfades: fades)
  }
}

struct VideoRedactionPreview: View {
  let state: VideoEditorState
  @ObservedObject var playback: VideoEditorPlaybackState
  let masks: [VideoRedaction]
  let transform: VideoRedactionTransform
  let size: CGSize
  @GestureState private var selection: CGRect?

  var body: some View {
    let time = playback.currentTime.seconds
    let drawing = state.isDrawingRedactions && !playback.isPlaying
      && TimelineSequence.activePlacement(at: time, in: state.placements) != nil
    ZStack(alignment: .topLeading) {
      Color.clear
      // A split or duplicate can place both halves of the same mask at a seam.
      ForEach(masks.indices, id: \.self) { i in
        if masks[i].covers(time, frameDuration: 1 / state.nominalFrameRate) {
          let rect = transform.displayRect(for: masks[i].rect, in: size)
          if !rect.isNull {
            Rectangle().fill(Color.black)
              .frame(width: rect.width, height: rect.height)
              .offset(x: rect.minX, y: rect.minY)
              .transition(.identity)
          }
        }
      }
      if let selection {
        Rectangle().fill(Color.black)
          .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1))
          .frame(width: selection.width, height: selection.height)
          .offset(x: selection.minX, y: selection.minY)
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 2)
        .updating($selection) { value, rect, _ in rect = dragRect(value) }
        .onEnded { value in
          let rect = dragRect(value)
          guard drawing, rect.width >= 2, rect.height >= 2 else { return }
          state.addRedaction(rect: transform.sourceRect(for: rect, in: size))
        }
    )
    .allowsHitTesting(drawing)
    .transaction { $0.animation = nil }
    .accessibilityHidden(true)
  }

  private func dragRect(_ drag: DragGesture.Value) -> CGRect {
    CGRect(origin: drag.startLocation, size: drag.translation).standardized
  }
}

struct VideoRedactionPanel: View {
  @ObservedObject var state: VideoEditorState
  @ObservedObject var playback: VideoEditorPlaybackState
  @FocusState private var editing: Bool

  var body: some View {
    let active = TimelineSequence.activePlacement(at: playback.currentTime.seconds, in: state.placements)
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Label("Redactions", systemImage: "eye.slash").font(.headline)
        Text("Pause and drag a rectangle over the video. Each mask starts at the playhead and lasts to the end of its clip.")
        Button("Add centered mask") {
          let camera = state.cameraState(at: state.currentTime.seconds)
          let transform = VideoRedactionTransform(zoom: camera.zoomLevel, center: camera.center)
          let rect = transform.sourceRect(for: CGRect(x: 30, y: 44, width: 40, height: 12), in: CGSize(width: 100, height: 100))
          state.addRedaction(rect: rect)
        }
        .disabled(active == nil || (active?.clip.redactions.count ?? 0) >= PersistedVideoEditorEditState.maxDecodedItems)
        .help("Move the playhead onto a video clip to add a mask.")
        Text("Share the exported video. Editable projects still contain the original footage.")
          .foregroundStyle(.secondary)
        ForEach(state.placements) { placement in
          ForEach(placement.clip.redactions) { mask in
            VideoRedactionInspector(state: state, placement: placement, mask: mask)
          }
        }
      }
      .font(.callout)
      .padding(12)
    }
    .focused($editing)
    .onChange(of: editing) { focused in
      if focused { state.beginTextFieldEditing(token: "redactions") }
      else { state.endTextFieldEditing(token: "redactions") }
    }
    .onDisappear { state.endTextFieldEditing(token: "redactions") }
    .accessibilityIdentifier("video-editor.redactions")
  }
}

private struct VideoRedactionInspector: View {
  let state: VideoEditorState
  let placement: TimelineSequence.Placement
  let mask: VideoRedaction

  var body: some View {
    let offset = placement.start - placement.sourceAxisStart
    let visible = mask.clipped(to: placement.clip.sourceRange)
    VStack(alignment: .leading, spacing: 8) {
      Divider()
      HStack {
        Text("Clip \(placement.index + 1)").fontWeight(.semibold)
        Spacer()
        Button("Show") {
          if let visible {
            state.pause()
            state.seek(to: CMTime(seconds: visible.start + offset, preferredTimescale: 600))
          }
        }
        .disabled(visible == nil)
        .help("Jump to the first visible frame of this mask.")
        Button(role: .destructive) {
          state.replaceRedaction(clipID: placement.clip.id, maskID: mask.id, with: nil)
        } label: {
          Label("Remove mask", systemImage: "trash").labelStyle(.iconOnly)
        }
        .help("Remove mask")
      }
      if visible == nil { Text("Outside the current trim").foregroundStyle(.secondary) }
      HStack {
        field("Start (s)", mask.start + offset) { replace(start: max(placement.sourceAxisStart, $0 - offset)) }
        field("End (s)", mask.end + offset) { replace(end: min(placement.sourceAxisEnd, $0 - offset)) }
      }
      HStack {
        field("Left (%)", mask.rect.minX * 100) {
          var rect = mask.rect
          rect.origin.x = min(max(0, $0 / 100), 1 - rect.width)
          replace(rect: rect)
        }
        field("Top (%)", mask.rect.minY * 100) {
          var rect = mask.rect
          rect.origin.y = min(max(0, $0 / 100), 1 - rect.height)
          replace(rect: rect)
        }
      }
      HStack {
        field("Width (%)", mask.rect.width * 100) {
          var rect = mask.rect
          rect.size.width = min($0 / 100, 1 - rect.minX)
          replace(rect: rect)
        }
        field("Height (%)", mask.rect.height * 100) {
          var rect = mask.rect
          rect.size.height = min($0 / 100, 1 - rect.minY)
          replace(rect: rect)
        }
      }
      Button("Cover entire clip") {
        replace(start: placement.sourceAxisStart, end: placement.sourceAxisEnd)
      }
    }
    .controlSize(.small)
  }

  private func field(_ label: String, _ value: Double, set: @escaping (Double) -> Void) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).foregroundStyle(.secondary)
      TextField(label, value: Binding(get: { value }, set: set), format: .number.precision(.fractionLength(0 ... 3)))
        .monospacedDigit()
    }
  }

  private func replace(rect: CGRect? = nil, start: Double? = nil, end: Double? = nil) {
    guard let replacement = VideoRedaction(
      id: mask.id, rect: rect ?? mask.rect, start: start ?? mask.start, end: end ?? mask.end
    ) else { return }
    state.replaceRedaction(clipID: placement.clip.id, maskID: mask.id, with: replacement)
  }
}
