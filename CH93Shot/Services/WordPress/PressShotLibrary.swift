import Foundation

/// A shot is an existing attachment. Only submit the changes the person made, so
/// a teammate adding another tag while the panel is open keeps their change.
nonisolated struct PressShotLibrary: Sendable {
  struct Term: Decodable, Identifiable, Sendable {
    let id: Int
    let name: String
    let parent: Int?
  }

  struct Selection: Equatable, Sendable {
    var folder: Int
    var tags: Set<Int>
    var expiresAt: Date?
  }

  let attachmentID: Int
  let folders: [Term]
  let tags: [Term]
  let selection: Selection
  let sharedFolder: Bool
  let currentLink: URL?

  func folderName(_ term: Term) -> String {
    var path = [term.name]
    var seen = Set([term.id])
    var parent = term.parent
    while let id = parent, id > 0, seen.insert(id).inserted,
          let next = folders.first(where: { $0.id == id }) {
      path.append(next.name)
      parent = next.parent
    }
    return path.reversed().joined(separator: " / ")
  }
}

extension WordPressClient {
  private func terms(_ taxonomy: String, on login: Connection) async throws -> [PressShotLibrary.Term] {
    var all: [PressShotLibrary.Term] = []
    var seen = Set<Int>()
    var page = 1
    while true {
      try Task.checkCancellation()
      var request = try login.request("wp/v2/pressshot-" + taxonomy)
      request.url = request.url?.appending(queryItems: [
        .init(name: "per_page", value: "100"), .init(name: "page", value: String(page)),
        .init(name: "hide_empty", value: "false"), .init(name: "_fields", value: "id,name,parent")
      ])
      let (data, http) = try await send(request, nil)
      guard (200...299).contains(http.statusCode) else { throw WordPressError.http(http.statusCode) }
      let batch = try JSONDecoder().decode([PressShotLibrary.Term].self, from: data)
      guard batch.allSatisfy({ $0.id > 0 && seen.insert($0.id).inserted }) else { throw WordPressError.insecureReply }
      all.append(contentsOf: batch)
      let pages = Int(http.value(forHTTPHeaderField: "X-WP-TotalPages") ?? "") ?? 1
      if batch.isEmpty || page >= pages { return all }
      page += 1
    }
  }

  func library(_ id: Int, on login: Connection) async throws -> PressShotLibrary {
    let item = try await object(login.request("pressshot/v1/shots/\(id)"))
    guard item["id"] as? Int == id, item["trashed"] as? Bool == false,
          let folder = item["folderId"] as? Int, let ids = item["tagIds"] as? [Int] else {
      throw WordPressError.missingLibrary
    }
    let link = item["link"] as? [String: Any]
    var current: URL?
    if let raw = link?["url"] as? String {
      let url = try Self.checkedURL(raw)
      guard Self.sameOrigin(url, login.root), link?["target"] as? Int == id,
            link?["kind"] as? String == "shot" else { throw WordPressError.staleLink }
      current = url
    }
    var expiry: Date?
    if let raw = link?["expiresAt"] as? String {
      guard let date = ISO8601DateFormatter().date(from: raw) else { throw WordPressError.insecureReply }
      expiry = date
    }
    let folders = try await terms("folders", on: login)
    let tags = try await terms("tags", on: login)
    return PressShotLibrary(attachmentID: id, folders: folders, tags: tags,
      selection: .init(folder: folder, tags: Set(ids), expiresAt: expiry),
      sharedFolder: item["folderLinked"] as? Bool == true, currentLink: current)
  }

  func organize(_ shot: PressShotLibrary, selection: PressShotLibrary.Selection, on login: Connection) async throws {
    var edits: [String: Any] = ["ids": [shot.attachmentID]]
    if shot.selection.folder != selection.folder { edits["folder"] = selection.folder }
    if shot.selection.tags != selection.tags {
      edits["addTags"] = selection.tags.subtracting(shot.selection.tags).sorted()
      edits["removeTags"] = shot.selection.tags.subtracting(selection.tags).sorted()
    }
    guard edits.count > 1 else { return }
    var request = try login.request("pressshot/v1/shots/organize", method: "POST")
    request.httpBody = try JSONSerialization.data(withJSONObject: edits)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let reply = try await object(request)
    guard let items = reply["items"] as? [[String: Any]], let item = items.first,
          item["id"] as? Int == shot.attachmentID, let ids = item["tagIds"] as? [Int],
          selection.tags.subtracting(shot.selection.tags).isSubset(of: ids),
          shot.selection.tags.subtracting(selection.tags).isDisjoint(with: ids),
          edits["folder"] == nil || item["folderId"] as? Int == selection.folder else {
      throw WordPressError.insecureReply
    }
  }

  /// The plugin can mint a link when none exists. Never POST on an open, on a
  /// metadata-only edit, or when the saved link no longer matches the server.
  func changeExpiry(id: Int, url: URL, expiry: Date?, on login: Connection) async throws {
    let path = "pressshot/v1/shots/\(id)/link"
    let reply = try await object(login.request(path))
    guard let link = reply["link"] as? [String: Any], link["url"] as? String == url.absoluteString,
          link["target"] as? Int == id, link["kind"] as? String == "shot",
          expiry.map({ $0 > Date() }) ?? true else { throw WordPressError.staleLink }
    let formatter = ISO8601DateFormatter()
    if let value = link["expiresAt"] as? String, (formatter.date(from: value) ?? .distantPast) <= Date() {
      throw WordPressError.staleLink
    }
    var request = try login.request(path, method: "POST")
    let value = expiry.map { formatter.string(from: $0) }
    request.httpBody = try JSONEncoder().encode(["expiresAt": value])
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let changed = try await object(request)
    guard changed["url"] as? String == url.absoluteString, changed["target"] as? Int == id,
          changed["expiresAt"] != nil, changed["expiresAt"] as? String == value else {
      throw WordPressError.staleLink
    }
  }
}
