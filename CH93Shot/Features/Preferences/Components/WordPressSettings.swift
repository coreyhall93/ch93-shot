import SwiftUI

struct WordPressSettings: View {
  @ObservedObject private var store = WordPressSharing.shared
  @State private var connecting = false
  @State private var removing: WordPressSite?
  @State private var organizing: WordPressDelivery?
  @State private var retrying: WordPressDelivery?
  @State private var error: String?
  @State private var showHistory = false

  var body: some View {
    Section {
      ForEach(store.shelf.sites) { site in
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text(site.title).lineLimit(1).truncationMode(.middle)
            Text(["Media"] + (site.library ? ["PressShot Library"] : []) + (site.videoPress ? ["VideoPress"] : []), format: .list(type: .and))
              .font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          if site.library { Link("Open Library", destination: site.libraryURL) }
          Button("Disconnect…") { removing = site }.disabled(store.busy)
        }
      }
      HStack {
        Button("Connect a Site…") { connecting = true }.disabled(store.busy || store.unreadable)
        if let status = store.status {
          ProgressView().controlSize(.small)
          Text(status).lineLimit(1).truncationMode(.middle)
          Button("Cancel") { store.cancel() }
        }
      }
      if let issue = error ?? store.failure {
        Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          .fixedSize(horizontal: false, vertical: true)
      }
      if !store.shelf.receipts.isEmpty {
        DisclosureGroup("WordPress Uploads (\(store.shelf.receipts.count))", isExpanded: $showHistory) {
          ForEach(store.shelf.receipts) { row in
            HStack {
              VStack(alignment: .leading) {
                Text(row.filename).lineLimit(1).truncationMode(.middle)
                Text(store.shelf.sites.first(where: { $0.id == row.siteID })?.title ?? "")
                  .font(.caption).foregroundStyle(.secondary)
                Text(row.date, style: .date).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              if row.pending {
                Button("Retry Library…") { retrying = row }.disabled(store.busy)
              }
              if let share = row.shareURL {
                Button("Manage…") { organizing = row }.disabled(store.busy)
                Button(row.expired ? "Expired" : "Copy Share Link") { copy(share) }.disabled(row.expired)
              } else {
                Button("Copy File Link") { copy(row.media.file) }
                  .help("This link may still work after a share page is revoked.")
              }
            }
          }
        }
      }
    } header: {
      Label("WordPress", systemImage: "globe")
    } footer: {
      Text("Choose a site for one capture in Annotate, the video editor, Quick Access, or History. Your default upload destination stays the same. Everyone with Library access can see shared shots. Direct file links can outlive a revoked share page.")
        .fixedSize(horizontal: false, vertical: true)
    }
    .sheet(item: $organizing) { receipt in
      PressShotInspector(store: store, receipt: receipt)
    }
    .sheet(isPresented: $connecting) { WordPressConnectSheet(store: store) }
    .alert("Disconnect this site?", isPresented: showing($removing), presenting: removing) { site in
      Button("Disconnect", role: .destructive) {
        do { try store.disconnect(site); error = nil } catch { self.error = error.localizedDescription }
      }
      Button("Cancel", role: .cancel) {}
    } message: { site in
      Text("Remove the local password and WordPress upload history for \(site.title). Files and links stay on WordPress. Revoke the application password in your WordPress profile.")
    }
    .alert("Retry Library registration?", isPresented: showing($retrying), presenting: retrying) { item in
      Button("Register and Copy Link") { store.retry(item) }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("This reuses the existing file. If its previous link was revoked, registering again can create a new share link.")
    }
  }

  private func showing<T>(_ item: Binding<T?>) -> Binding<Bool> {
    Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
  }

  private func copy(_ link: URL) {
    ClipboardHelper.copyText(link.absoluteString)
    AppToastManager.shared.show(message: "Link copied", style: .success)
  }
}

private struct WordPressConnectSheet: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var store: WordPressSharing
  @State private var address = ""
  @State private var manual = false
  @State private var user = ""
  @State private var password = ""
  @State private var error: String?
  @State private var connection: Task<Void, Never>?
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Connect a WordPress site").font(.title2.bold())
      Form {
        TextField("Site address", text: $address, prompt: Text("https://example.com")).focused($focused)
        Toggle("Use an existing application password", isOn: $manual)
        if manual {
          TextField("Username", text: $user)
          SecureField("Application password", text: $password)
        }
      }.disabled(connection != nil)
      Text(manual
        ? "Create a dedicated application password in your WordPress profile. Never enter your normal login password."
        : "Approve CH93 Shot on the site. The application password is stored in your Mac’s Keychain.")
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if let error {
        Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        if connection != nil { ProgressView().controlSize(.small) }
        Spacer()
        Button("Cancel") { connection?.cancel(); dismiss() }.keyboardShortcut(.cancelAction)
        Button(manual ? "Connect" : "Continue in Browser", action: connect)
          .keyboardShortcut(.defaultAction)
          .disabled(connection != nil || address.isEmpty || (manual && (user.isEmpty || password.isEmpty)))
      }
    }
    .padding(22).frame(width: 460)
    .onAppear { focused = true }
    .onDisappear { connection?.cancel(); password = "" }
  }

  private func connect() {
    guard connection == nil, let window = NSApp.keyWindow else { return }
    error = nil
    connection = Task { @MainActor in
      defer { connection = nil }
      do {
        let site = try WordPressClient.siteURL(address)
        let login: WordPressClient.Connection
        if manual {
          login = .init(root: site, user: user.trimmingCharacters(in: .whitespacesAndNewlines),
                        password: password.filter { !$0.isWhitespace })
        } else {
          login = try await WordPressApproval(window: window).authorize(site: site)
        }
        try Task.checkCancellation()
        try await store.connect(login)
        dismiss()
      } catch is CancellationError {
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}
