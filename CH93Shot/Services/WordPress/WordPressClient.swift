import Foundation
import UniformTypeIdentifiers

nonisolated enum WordPressError: LocalizedError {
  case invalidSite, unavailable, credentials, insecureReply, unsupported, sourceDenied, missingLibrary
  case noVideoPress, interrupted, busy, fileChanged, keychain, history, staleLink, http(Int)

  var errorDescription: String? {
    switch self {
    case .invalidSite: return "Enter the HTTPS site address without a login, query, or fragment."
    case .unavailable: return "Couldn’t discover this site’s REST API. Check the site address and application password support."
    case .credentials: return "Check the WordPress username and application password. This account needs permission to upload files."
    case .insecureReply: return "The server returned an unexpected response. Check the site before trying again."
    case .unsupported: return "Select a screenshot, GIF, or video in a supported format."
    case .sourceDenied: return "This Library must allow ch93-shot through the pressshot_shot_sources filter."
    case .missingLibrary: return "The PressShot registration endpoint is unavailable on this site."
    case .noVideoPress: return "VideoPress is unavailable. Check the site’s Jetpack connection, video plan, and your VideoPress permissions."
    case .interrupted: return "VideoPress couldn’t confirm the recording. Check the site before uploading again."
    case .busy: return "Wait for the current WordPress upload to finish."
    case .fileChanged: return "The file is unavailable or has changed. Reopen the capture."
    case .keychain: return "Couldn’t access the WordPress application password in Keychain. Reconnect the site."
    case .history: return "Couldn’t open WordPress history. The saved file has been left in place."
    case .staleLink: return "The Library link has changed, expired, or been revoked. Open the Library to check it."
    case .http(let status): return "The site returned HTTP \(status). Check the site before retrying."
    }
  }
}

nonisolated struct WordPressSite: Identifiable, Codable, Equatable, Sendable {
  let id: UUID
  let root: URL
  let userID: Int
  let username: String
  let library: Bool
  let videoPress: Bool
  var title: String { "\(root.absoluteString.dropFirst("https://".count)) · \(username)" }
  var libraryURL: URL { root.appendingPathComponent("shots", isDirectory: true) }
}

nonisolated struct WordPressAttachment: Codable, Equatable, Sendable {
  let id: Int
  let file: URL
  let videoGUID: String?
}

nonisolated struct WordPressTarget: Identifiable, Sendable {
  let site: WordPressSite
  let register: Bool
  let useVideoPress: Bool
  var id: String { "\(site.id)-\(register)-\(useVideoPress)" }
  var kind: String {
    if register { return useVideoPress ? "VideoPress + shared Library" : "Shared Library" }
    return useVideoPress ? "VideoPress" : "Media Library"
  }
  var title: String { "\(site.title) · \(kind)" }

  static func choices(for site: WordPressSite, movie: Bool) -> [Self] {
    var values = [Self(site: site, register: false, useVideoPress: false)]
    if site.library { values.append(Self(site: site, register: true, useVideoPress: false)) }
    if movie && site.videoPress {
      values.append(Self(site: site, register: false, useVideoPress: true))
      if site.library { values.append(Self(site: site, register: true, useVideoPress: true)) }
    }
    return values
  }
}

/// Refuse redirects, even within the site. Credentials and upload bodies stay on the chosen endpoint.
private final class WordPressTransport: NSObject, URLSessionTaskDelegate {
  nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

nonisolated struct WordPressClient: Sendable {
  typealias Transport = @concurrent @Sendable (URLRequest, URL?) async throws -> (Data, HTTPURLResponse)
  let send: Transport

  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.urlCache = nil
    config.timeoutIntervalForResource = 1800
    return URLSession(configuration: config, delegate: WordPressTransport(), delegateQueue: nil)
  }()

  init(send: @escaping Transport = WordPressClient.live) { self.send = send }

  @concurrent private static func live(_ request: URLRequest, file: URL?) async throws -> (Data, HTTPURLResponse) {
    let result: (Data, URLResponse)
    if let file { result = try await session.upload(for: request, fromFile: file) }
    else { result = try await session.data(for: request) }
    guard let http = result.1 as? HTTPURLResponse else { throw WordPressError.insecureReply }
    return (result.0, http)
  }

  static func checkedURL(_ text: String) throws -> URL {
    guard let url = URL(string: text), url.scheme?.lowercased() == "https",
          let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
          url.fragment == nil else { throw WordPressError.insecureReply }
    return url
  }

  static func siteURL(_ input: String) throws -> URL {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let address = name.contains("://") ? name : "https://" + name
    guard let url = try? checkedURL(address), url.query == nil, !url.pathComponents.contains(".."),
      !name.contains("\\"), !name.contains(" ") else { throw WordPressError.invalidSite }
    guard var parts = URLComponents(url: url.standardized, resolvingAgainstBaseURL: false) else {
      throw WordPressError.invalidSite
    }
    parts.host = parts.host?.lowercased()
    if parts.port == 443 { parts.port = nil }
    while parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
    guard let normalized = parts.url else { throw WordPressError.invalidSite }
    return normalized
  }

  static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
    a.scheme?.lowercased() == b.scheme?.lowercased() && a.host?.lowercased() == b.host?.lowercased()
      && (a.port ?? 443) == (b.port ?? 443)
  }

  struct Connection: Sendable {
    let root: URL
    let user: String
    let password: String

    func request(_ route: String, method: String = "GET") throws -> URLRequest {
      guard try WordPressClient.checkedURL(root.absoluteString) == root, root.query == nil,
            !user.contains(":"), !user.isEmpty, !password.isEmpty else { throw WordPressError.credentials }
      let api = root.appendingPathComponent("wp-json", isDirectory: true)
      var request = URLRequest(url: route.isEmpty ? api : api.appendingPathComponent(route))
      request.httpMethod = method
      let auth = Data("\(user):\(password)".utf8).base64EncodedString()
      request.setValue("Basic " + auth, forHTTPHeaderField: "Authorization")
      return request
    }
  }

  func object(_ request: URLRequest, file: URL? = nil, forbidden: WordPressError = .credentials) async throws -> [String: Any] {
    try Task.checkCancellation()
    let (data, http) = try await send(request, file)
    let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    switch http.statusCode {
    case 200...299:
      guard let fields else { throw WordPressError.insecureReply }
      return fields
    case 403 where fields?["code"] as? String == "rest_forbidden": throw forbidden
    case 401, 403: throw WordPressError.credentials
    case 400 where fields?["code"] as? String == "pressshot_unknown_source": throw WordPressError.sourceDenied
    default: throw WordPressError.http(http.statusCode)
    }
  }

  func approvalPage(site: URL) async throws -> URL {
    let index = try await object(URLRequest(url: site.appendingPathComponent("wp-json", isDirectory: true)))
    guard let auth = index["authentication"] as? [String: Any],
          let appPasswords = auth["application-passwords"] as? [String: Any],
          let endpoints = appPasswords["endpoints"] as? [String: Any],
          let text = endpoints["authorization"] as? String,
          let url = try? Self.checkedURL(text), Self.sameOrigin(site, url) else { throw WordPressError.unavailable }
    return url
  }

  func verify(_ login: Connection) async throws -> WordPressSite {
    var request = try login.request("wp/v2/users/me")
    request.url = request.url?.appending(queryItems: [.init(name: "context", value: "edit"), .init(name: "_fields", value: "id,capabilities")])
    let user = try await object(request)
    guard let id = user["id"] as? Int, id > 0, let caps = user["capabilities"] as? [String: Any],
          caps["upload_files"] as? Bool == true else { throw WordPressError.credentials }
    let index = try await object(login.request(""))
    let routes = index["routes"] as? [String: Any] ?? [:]
    let ns = index["namespaces"] as? [String] ?? []
    guard routes["/wp/v2/media"] != nil || ns.contains("wp/v2") else { throw WordPressError.unavailable }
    return WordPressSite(id: UUID(), root: login.root, userID: id, username: login.user,
      library: ns.contains("pressshot/v1") || routes.keys.contains { $0.hasPrefix("/pressshot/v1/captures/") },
      videoPress: routes["/wpcom/v2/videopress/upload-jwt"] != nil)
  }

  static func mime(_ file: URL) throws -> String {
    guard file.isFileURL, let type = UTType(filenameExtension: file.pathExtension),
      type.conforms(to: .image) || type.conforms(to: .movie), !type.conforms(to: .svg),
      let mime = type.preferredMIMEType else { throw WordPressError.unsupported }
    return mime
  }

  func upload(_ file: URL, to login: Connection) async throws -> WordPressAttachment {
    let mime = try Self.mime(file)
    var request = try login.request("wp/v2/media", method: "POST")
    request.setValue(mime, forHTTPHeaderField: "Content-Type")
    let name = "capture-\(UUID().uuidString).\(file.pathExtension.lowercased())"
    request.setValue("attachment; filename=\"\(name)\"", forHTTPHeaderField: "Content-Disposition")
    let media = try await object(request, file: file)
    guard let id = media["id"] as? Int, id > 0, let raw = media["source_url"] as? String else {
      throw WordPressError.insecureReply
    }
    return try WordPressAttachment(id: id, file: Self.checkedURL(raw), videoGUID: nil)
  }

  func register(_ media: WordPressAttachment, on login: Connection) async throws -> URL {
    var request = try login.request("pressshot/v1/captures/\(media.id)/register", method: "POST")
    var fields = ["source": "ch93-shot"]
    fields["videopressGuid"] = media.videoGUID
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(fields)
    let response: [String: Any]
    do { response = try await object(request) }
    catch WordPressError.http(404) { throw WordPressError.missingLibrary }
    guard response["id"] as? Int == media.id, response["source"] as? String == fields["source"],
          let url = try? Self.checkedURL(response["shareUrl"] as? String ?? ""),
          Self.sameOrigin(url, login.root), url.deletingLastPathComponent().path == login.root.appendingPathComponent("s").path,
          !url.lastPathComponent.isEmpty else { throw WordPressError.insecureReply }
    return url
  }
}
