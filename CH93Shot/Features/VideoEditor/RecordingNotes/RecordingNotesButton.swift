import SwiftUI
import UniformTypeIdentifiers

struct RecordingNotesButton: View {
  @ObservedObject var state: VideoEditorState

  private enum Phase {
    case prepare
    case generating(Task<Void, Never>)
    case review(VideoEditorSessionData)
  }

  @State private var presented = false
  @State private var phase: Phase = .prepare
  @State private var status = ""
  @State private var speech = true
  @State private var frames = true
  @State private var draft = RecordingNotes()
  @State private var query = ""
  @FocusState private var searching: Bool

  private var snapshot: VideoEditorSessionData {
    .snapshot(from: state, sourceSnapshotURL: state.editingSourceURL)
  }

  private var generating: Bool {
    if case .generating = phase { return true }
    return false
  }

  private var muted: Bool { state.isMuted || state.exportSettings.audioMode == .mute }

  var body: some View {
    if !state.isGIF {
      BottomBarButton(
        icon: generating ? "hourglass" : "note.text",
        tooltip: generating ? "Generating notes on this Mac…" : "Recording notes (⇧⌘N)"
      ) {
        state.pause()
        presented.toggle()
      }
      .accessibilityLabel("Recording notes")
      .accessibilityIdentifier("video-editor.recording-notes")
      .keyboardShortcut("n", modifiers: [.command, .shift])
      .disabled(state.clips.isEmpty || state.isExporting)
      .popover(isPresented: $presented, arrowEdge: .top) {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text("Recording notes").font(.headline)
            Spacer()
            Button("Close") { presented = false }
              .keyboardShortcut(.cancelAction)
          }
          Divider()
          switch phase {
          case .prepare:
            options
          case .generating:
            Spacer()
            ProgressView().frame(maxWidth: .infinity)
            Text(status).frame(maxWidth: .infinity)
            Spacer()
            Button("Cancel generation") { cancel() }
          case .review(let recipe):
            if recipe == snapshot {
              review(recipe)
            } else {
              Text("The video changed. Generate new notes to include your edits.")
              Button("Start over") { reset() }
            }
          }
        }
        .padding(16)
        .frame(width: 500, height: 460, alignment: .topLeading)
      }
      .onDisappear { cancel() }
    }
  }

  private var options: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Build a bug report from the edited video on this Mac. Studio clicks become editable steps. No keystrokes are recorded.")
      Toggle("Read text on selected frames", isOn: $frames)
      Text("Set timeline bookmarks to choose up to 12 frames. With no bookmarks, the app samples up to 8 frames. Screen text and images stay out of the report until you select them.")
        .font(.callout).foregroundStyle(.secondary)
      Toggle("Transcribe speech", isOn: muted ? .constant(false) : $speech)
        .disabled(muted)
      Text(muted ? "The edited video is muted." : "Uses the caption language. macOS may download a speech model.")
        .font(.callout).foregroundStyle(.secondary)
      Spacer()
      Text(status).foregroundStyle(.secondary)
      Divider()
      HStack {
        Text("Notes are never uploaded.").foregroundStyle(.secondary)
        Spacer()
        Button("Generate notes") { generate() }
          .keyboardShortcut(.defaultAction)
      }
    }
  }

  private func review(_ recipe: VideoEditorSessionData) -> some View {
    let selected = draft.entries.filter(\.selected).count
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        TextField("Search steps, speech, screen text, or time", text: $query)
          .focused($searching)
        if !query.isEmpty {
          Button("Clear") { query = "" }
        }
      }
      Text("Check the text and pictures for private details. Editing text leaves the picture unchanged.")
        .font(.callout).foregroundStyle(.secondary)
      ForEach(draft.notices, id: \.self) { Text($0).font(.callout) }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          if draft.entries.isEmpty {
            Text("No notes found. Try including frames or another audio track.")
          } else if !draft.entries.contains(where: { $0.matches(query) }) {
            Text("No matching notes.")
          }
          ForEach($draft.entries) { $entry in
            if entry.matches(query) {
              RecordingNoteRow(entry: $entry)
              Divider()
            }
          }
        }
        .padding(4)
      }
      if !status.isEmpty { Text(status).font(.callout) }
      HStack {
        Button("Discard notes") { reset() }
        Spacer()
        Text(query.isEmpty ? "\(selected) selected" : "Clear search to export.")
          .monospacedDigit().foregroundStyle(.secondary)
        Button("Save Markdown…") { save(recipe) }
          .disabled(selected == 0 || !query.isEmpty)
          .help("Select notes and clear the search before saving.")
      }
    }
  }

  private func generate() {
    guard case .prepare = phase, !state.isExporting else { return }
    let recipe = snapshot
    status = "Preparing the video…"
    phase = .generating(Task { @MainActor in
      do {
        let result = try await RecordingNotesBuilder.generate(
          state: state, transcribe: speech, includeFrames: frames
        ) { message in
          if !Task.isCancelled { status = message }
        }
        try Task.checkCancellation()
        guard recipe == snapshot else {
          reset()
          status = "The video changed. Generate notes again."
          return
        }
        draft = result
        status = ""
        phase = .review(recipe)
        searching = true
      } catch {
        if Task.isCancelled { return }
        phase = .prepare
        status = "Couldn’t render the edited video. Check the media files and try again."
      }
    })
  }

  private func cancel() {
    guard case .generating(let task) = phase else { return }
    task.cancel()
    reset()
  }

  private func reset() {
    phase = .prepare
    draft = RecordingNotes()
    query = ""
    status = ""
  }

  private func save(_ recipe: VideoEditorSessionData) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Recording notes.md"
    panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
    panel.canCreateDirectories = true
    status = ""
    panel.begin { response in
      defer { presented = true }
      guard response == .OK, let url = panel.url else { return }
      guard case .review(let current) = phase, current == recipe, recipe == snapshot else { return }
      do {
        try draft.markdown.write(to: url, atomically: true, encoding: .utf8)
        status = "Saved \(url.lastPathComponent)"
      } catch {
        status = "Couldn’t save the notes. Try another folder."
      }
    }
  }
}

private struct RecordingNoteRow: View {
  @Binding var entry: RecordingNotes.Entry

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(entry.timestamp).monospacedDigit()
        Text(entry.kind.rawValue).foregroundStyle(.secondary)
        Spacer()
        Toggle("Include text", isOn: $entry.includeText)
        if entry.picture != nil {
          Toggle("Include picture", isOn: $entry.includePicture)
        }
      }
      .font(.callout)
      if let picture = entry.picture, let image = NSImage(data: picture) {
        Image(nsImage: image)
          .resizable().scaledToFit().frame(maxHeight: 240)
          .accessibilityLabel("Edited frame at \(entry.timestamp)")
      }
      TextField("Describe this step", text: $entry.text, axis: .vertical)
        .textFieldStyle(.roundedBorder)
    }
  }
}
