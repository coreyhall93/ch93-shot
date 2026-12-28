import SwiftUI
import UniformTypeIdentifiers

/// Native menus keep the destination explicit without changing the default uploader.
struct WordPressMenu: View {
  @ObservedObject private var store = WordPressSharing.shared
  let movie: Bool
  var compact = true
  let action: (WordPressTarget) -> Void

  var body: some View {
    if !store.shelf.sites.isEmpty {
      if compact {
        Menu { choices } label: {
          Image(systemName: "globe").frame(width: ControlMetrics.toolbarButton, height: ControlMetrics.toolbarButton)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Upload to WordPress")
        .accessibilityLabel("Upload to WordPress")
      } else {
        Menu("Upload to WordPress") { choices }
      }
    }
  }

  @ViewBuilder private var choices: some View {
    ForEach(store.shelf.sites) { site in
      Section(site.title) {
        ForEach(WordPressTarget.choices(for: site, movie: movie)) { target in
          Button(target.kind) { action(target) }.disabled(store.busy)
        }
        if site.library { Link("Open Library", destination: site.libraryURL) }
      }
    }
    Divider()
    Button("Manage Sites and Uploads…") { PreferencesWindowController.shared.show(tab: .cloud) }
  }

  static func isMovie(_ file: URL) -> Bool {
    UTType(filenameExtension: file.pathExtension)?.conforms(to: .movie) == true
  }
}

extension WordPressSharing {
  func shareImage(_ state: AnnotateState, to target: WordPressTarget) {
    guard !state.isSensitiveRedactionScanning else { return }
    if state.editingTextAnnotationId != nil { state.commitTextEditing() }
    guard let snapshot = state.makeRenderSnapshot() else { return }
    start(target) { send in
      guard let image = await AnnotateExporter.renderFinalImage(snapshot: snapshot),
            let data = AnnotateExporter.imageData(from: image, for: "png") else {
        throw WordPressError.fileChanged
      }
      let url = FileManager.default.temporaryDirectory.appendingPathComponent("Capture-\(UUID().uuidString).png")
      try data.write(to: url, options: .withoutOverwriting)
      defer { try? FileManager.default.removeItem(at: url) }
      try await send(url)
    }
  }

  func shareMovie(_ state: VideoEditorState, to target: WordPressTarget) {
    guard !state.isExporting, !busy else { return }
    start(target) { send in
      state.isExporting = true
      defer { state.isExporting = false }
      try await VideoShareExport.withRenderedFile(state: state, send: send)
    }
  }
}
