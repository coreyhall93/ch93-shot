import AppKit
import Combine
import Foundation

struct WordPressDelivery: Identifiable, Codable, Equatable {
  let id: UUID
  let date: Date
  let siteID: UUID
  let filename: String
  let media: WordPressAttachment
  let needsLibrary: Bool
  var shareURL: URL?

  var expiresAt: Date?
  var expired: Bool { expiresAt.map { $0 <= Date() } ?? false }
  var pending: Bool { needsLibrary && shareURL == nil }
  var copyURL: URL? { needsLibrary ? (expired ? nil : shareURL) : media.file }
}

/// A manual, per-capture destination. It never rewrites the global cloud configuration
/// or the URL/key pair used to replace an existing Cloudup upload.
@MainActor
final class WordPressSharing: ObservableObject {
  static let shared = WordPressSharing()
  typealias Sender = @MainActor (URL) async throws -> Void
  typealias Prepare = @MainActor (Sender) async throws -> Void
  struct Shelf: Codable {
    var sites: [WordPressSite] = []
    var receipts: [WordPressDelivery] = []
  }

  @Published private(set) var shelf: Shelf
  @Published private(set) var busy = false
  @Published private(set) var status: String?
  @Published private(set) var failure: String?
  private(set) var unreadable = false
  private let storage: URL
  private let client: WordPressClient
  private var currentTask: Task<Void, Never>?
  private var toast: AppToastHandle?
  private var lastPercentage = -1

  init(client: WordPressClient = .init(), storage: URL? = nil) {
    self.client = client
    self.storage = storage ?? URL.applicationSupportDirectory
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "CH93Shot", isDirectory: true)
      .appendingPathComponent("WordPress.json")
    do {
      shelf = try JSONDecoder().decode(Shelf.self, from: Data(contentsOf: self.storage))
    } catch {
      shelf = Shelf()
      if FileManager.default.fileExists(atPath: self.storage.path) {
        unreadable = true
        failure = WordPressError.history.localizedDescription
      }
    }
  }

  private func persist(_ next: Shelf) throws {
    guard !unreadable else { throw WordPressError.history }
    let folder = storage.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(next).write(to: storage, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storage.path)
    shelf = next
  }

  func connect(_ login: WordPressClient.Connection) async throws {
    guard !busy else { throw WordPressError.busy }
    busy = true
    defer { busy = false }
    guard !unreadable else { throw WordPressError.history }
    var site = try await client.verify(login)
    try Task.checkCancellation()
    var next = shelf
    if let old = next.sites.first(where: { $0.root == site.root && $0.userID == site.userID }) {
      site = WordPressSite(id: old.id, root: site.root, userID: site.userID, username: site.username,
                           library: site.library, videoPress: site.videoPress)
      next.sites.removeAll { $0.id == old.id }
    }
    let saved = [site.root.absoluteString, site.username, String(site.userID), login.password]
    let value = try JSONEncoder().encode(saved).base64EncodedString()
    _ = try CloudKeychainStore.upsert(item: .wordPress(site.id), value: value)
    next.sites.append(site)
    try persist(next)
    failure = nil
  }

  func disconnect(_ site: WordPressSite) throws {
    guard !busy else { throw WordPressError.busy }
    guard CloudKeychainStore.delete(item: .wordPress(site.id)).isEmpty else { throw WordPressError.keychain }
    var next = shelf
    next.sites.removeAll { $0.id == site.id }
    next.receipts.removeAll { $0.siteID == site.id }
    try persist(next)
    failure = nil
  }

  private func credentials(_ site: WordPressSite) throws -> WordPressClient.Connection {
    guard shelf.sites.contains(site),
      case .success(let encoded) = CloudKeychainStore.read(item: .wordPress(site.id), context: "WordPress upload"),
      let data = Data(base64Encoded: encoded),
      let values = try? JSONDecoder().decode([String].self, from: data),
      values.count == 4, values[0] == site.root.absoluteString,
      values[1] == site.username, values[2] == String(site.userID) else { throw WordPressError.keychain }
    return .init(root: site.root, user: site.username, password: values[3])
  }

  func sendFile(_ file: URL, to target: WordPressTarget) {
    start(target) { send in try await send(file) }
  }

  func start(_ target: WordPressTarget, prepare: @escaping Prepare) {
    run(message: "Preparing for \(target.site.title)…") {
      let login = try self.credentials(target.site)
      try await prepare { file in
        try Task.checkCancellation()
        let access = SandboxFileAccessManager.shared.beginAccessingURL(file)
        defer { access.stop() }
        self.update("Uploading to \(target.title)…")
        let receipt = try await self.deliver(file: file, target: target, login: login)
        try Task.checkCancellation()
        self.finish(receipt)
      }
    }
  }

  /// Save the attachment ID *before* registering it. Only explicit user action can
  /// repeat registration because a new registration can recreate a revoked link.
  func deliver(file: URL, target: WordPressTarget, login: WordPressClient.Connection) async throws -> WordPressDelivery {
    guard !unreadable, shelf.sites.contains(target.site), target.site.root == login.root, target.site.username == login.user else { throw WordPressError.credentials }
    let media: WordPressAttachment
    if target.useVideoPress {
      media = try await client.uploadVideo(file, to: login) { progress in
        await self.videoProgress(progress)
      }
    } else {
      media = try await client.upload(file, to: login)
    }
    let receipt = WordPressDelivery(id: UUID(), date: Date(), siteID: target.site.id,
      filename: file.lastPathComponent, media: media, needsLibrary: target.register)
    var next = shelf
    next.receipts.insert(receipt, at: 0)
    try persist(next)
    guard target.register else { return receipt }
    return try await register(receipt, login: login)
  }

  func register(_ receipt: WordPressDelivery, login: WordPressClient.Connection) async throws -> WordPressDelivery {
    guard receipt.pending, shelf.receipts.contains(receipt),
          shelf.sites.contains(where: { $0.id == receipt.siteID && $0.root == login.root && $0.username == login.user })
    else { throw WordPressError.credentials }
    update("Adding to the PressShot Library…")
    do {
      var result = receipt
      result.shareURL = try await client.register(receipt.media, on: login)
      var next = shelf
      guard let index = next.receipts.firstIndex(of: receipt) else { throw WordPressError.credentials }
      next.receipts[index] = result
      try persist(next)
      return result
    } catch {
      throw RegistrationFailure(detail: error.localizedDescription)
    }
  }

  private struct RegistrationFailure: LocalizedError {
    let detail: String
    var errorDescription: String? {
      "File uploaded. No share link copied. \(detail) Retry in Settings → Cloud → WordPress."
    }
  }

  func library(for receipt: WordPressDelivery) async throws -> PressShotLibrary {
    guard shelf.receipts.contains(receipt), receipt.shareURL != nil,
          let site = shelf.sites.first(where: { $0.id == receipt.siteID }) else { throw WordPressError.missingLibrary }
    return try await client.library(receipt.media.id, on: credentials(site))
  }

  func save(_ selection: PressShotLibrary.Selection, shot: PressShotLibrary, receipt: WordPressDelivery) async throws {
    guard !busy else { throw WordPressError.busy }
    guard let index = shelf.receipts.firstIndex(of: receipt), receipt.media.id == shot.attachmentID,
          let site = shelf.sites.first(where: { $0.id == receipt.siteID }) else { throw WordPressError.missingLibrary }
    busy = true
    defer { busy = false }
    let login = try credentials(site)
    if selection.expiresAt != shot.selection.expiresAt {
      guard let url = receipt.shareURL, shot.currentLink == url else { throw WordPressError.staleLink }
      try await client.changeExpiry(id: receipt.media.id, url: url, expiry: selection.expiresAt, on: login)
      var next = shelf
      next.receipts[index].expiresAt = selection.expiresAt
      try persist(next)
    }
    try await client.organize(shot, selection: selection, on: login)
  }

  func retry(_ receipt: WordPressDelivery) {
    guard let site = shelf.sites.first(where: { $0.id == receipt.siteID }) else { return }
    run(message: "Retrying Library registration…") {
      let result = try await self.register(receipt, login: self.credentials(site))
      try Task.checkCancellation()
      self.finish(result)
    }
  }

  func cancel() { currentTask?.cancel() }

  private func run(message: String, operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else {
      AppToastManager.shared.show(message: WordPressError.busy.localizedDescription, style: .warning)
      return
    }
    busy = true
    failure = nil
    lastPercentage = -1
    status = message
    toast = AppToastManager.shared.show(message: message, style: .info, duration: nil, iconMode: .spinner)
    currentTask = Task {
      defer {
        self.currentTask = nil
        self.busy = false
        self.status = nil
        self.toast = nil
      }
      do { try await operation() }
      catch {
        let text = Task.isCancelled ? "Canceled. Check the site before uploading again." : error.localizedDescription
        self.failure = text
        AppToastManager.shared.show(message: text, style: .warning, duration: 7)
      }
    }
  }

  private func videoProgress(_ progress: Double) {
    let percent = Int(progress * 100)
    guard percent != lastPercentage else { return }
    lastPercentage = percent
    update("Uploading to VideoPress · \(percent)%")
  }

  private func update(_ message: String) {
    guard busy else { return }
    status = message
    if let toast { AppToastManager.shared.update(toast, message: message, style: .info, duration: nil, iconMode: .spinner) }
  }

  private func finish(_ receipt: WordPressDelivery) {
    guard let url = receipt.copyURL else { return }
    ClipboardHelper.copyText(url.absoluteString)
    AppToastManager.shared.show(message: receipt.needsLibrary ? "Library share link copied" : "WordPress link copied", style: .success)
  }
}
