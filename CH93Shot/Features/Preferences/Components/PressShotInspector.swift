import SwiftUI

struct PressShotInspector: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var store: WordPressSharing
  let receipt: WordPressDelivery
  @State private var shot: PressShotLibrary?
  @State private var draft = PressShotLibrary.Selection(folder: 0, tags: [], expiresAt: nil)
  @State private var error: String?
  @State private var saving = false
  @State private var reload = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Manage shared shot").font(.title2.bold())
      Text(receipt.filename).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
      if let shot {
        Form {
          Section {
            Picker("Folder", selection: $draft.folder) {
              Text("No folder").tag(0)
              ForEach(shot.folders) { term in Text(shot.folderName(term)).tag(term.id) }
            }
            if shot.sharedFolder || draft.folder != shot.selection.folder && draft.folder != 0 {
              Text("People with a shared folder link can view its contents even after the shot link expires.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
          }
          Section("Tags") {
            if shot.tags.isEmpty { Text("Create tags in the Library first.").foregroundStyle(.secondary) }
            ForEach(shot.tags) { term in
              Toggle(term.name, isOn: Binding(get: { draft.tags.contains(term.id) }, set: { checked in
                if checked { draft.tags.insert(term.id) } else { draft.tags.remove(term.id) }
              }))
            }
          }
          Section("Share link") {
            if shot.currentLink == receipt.shareURL && (shot.selection.expiresAt ?? .distantFuture) > Date() {
              Toggle("Set expiration", isOn: Binding(get: { draft.expiresAt != nil }, set: { enabled in
                draft.expiresAt = enabled ? Date().addingTimeInterval(86400) : nil
              }))
              if draft.expiresAt != nil {
                DatePicker("Expires", selection: Binding(get: { draft.expiresAt ?? Date() }, set: { draft.expiresAt = $0 }),
                           in: Date()..., displayedComponents: [.date, .hourAndMinute])
              }
            } else {
              Text(WordPressError.staleLink.localizedDescription).fixedSize(horizontal: false, vertical: true)
            }
          }
        }.formStyle(.grouped).frame(height: 330).disabled(saving)
      } else if error == nil {
        ProgressView("Loading Library…").frame(maxWidth: .infinity, minHeight: 150)
      }
      if let error {
        Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        if let site = store.shelf.sites.first(where: { $0.id == receipt.siteID }) {
          Link("Open Library", destination: site.libraryURL)
        }
        Spacer()
        if saving { ProgressView().controlSize(.small) }
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(saving)
        if let shot {
          Button("Save") { save(shot) }.keyboardShortcut(.defaultAction)
            .disabled(saving || draft == shot.selection || (draft.expiresAt ?? .distantFuture) <= Date() && draft.expiresAt != shot.selection.expiresAt)
        } else if error != nil {
          Button("Reload") { reload += 1 }.keyboardShortcut(.defaultAction)
        }
      }
    }
    .padding(20).frame(width: 480)
    .interactiveDismissDisabled(saving)
    .task(id: reload) {
      error = nil
      do {
        let details = try await store.library(for: receipt)
        draft = details.selection
        shot = details
      } catch { self.error = error.localizedDescription }
    }
  }

  private func save(_ shot: PressShotLibrary) {
    saving = true
    error = nil
    Task {
      defer { saving = false }
      do {
        try await store.save(draft, shot: shot, receipt: receipt)
        dismiss()
      } catch {
        self.error = "Check the Library before retrying. " + error.localizedDescription
        self.shot = nil
      }
    }
  }
}
