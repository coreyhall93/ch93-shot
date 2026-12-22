//
//  CloudupCloudProvider.swift
//  CH93Shot
//
//  Cloudup.com cloud provider. Supports zero-setup Cloudup account login
//  (app token + device fingerprint stored in Keychain; password never saved)
//  as well as OAuth 2.0 Bearer tokens against https://api.cloudup.com.
//

import Foundation
import os.log

private let logger = Logger(subsystem: "CH93Shot", category: "CloudupCloudProvider")

// MARK: - Cloudup Link Style

/// Controls which Cloudup URL is copied and saved after upload.
nonisolated enum CloudupLinkStyle: String, Codable, CaseIterable, Identifiable {
  /// Cloudup share page for the uploaded item (`https://cloudup.com/{itemUID}`).
  case sharePage = "share_page"
  /// Direct file link (`https://cldup.com/{remote}`), useful for Markdown image embeds.
  case directLink = "direct_link"
  /// Cloudup stream page (`https://cloudup.com/{streamUID}`).
  case streamPage = "stream_page"

  static let defaultStyle: CloudupLinkStyle = .sharePage

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .sharePage: return L10n.CloudSettings.cloudupLinkStyleSharePage
    case .directLink: return L10n.CloudSettings.cloudupLinkStyleDirectLink
    case .streamPage: return L10n.CloudSettings.cloudupLinkStyleStreamPage
    }
  }

  static func stored(userDefaults: UserDefaults = .standard) -> CloudupLinkStyle {
    guard let raw = userDefaults.string(forKey: PreferencesKeys.cloudCloudupLinkStyle),
      let style = CloudupLinkStyle(rawValue: raw)
    else {
      return .defaultStyle
    }
    return style
  }
}

// MARK: - Cloudup Login Result

/// Result returned when exchanging Cloudup credentials for a device app token.
struct CloudupLoginResult: Equatable {
  let uid: String
  let username: String
  let email: String
  let name: String
  let appToken: String
  let fingerprint: String

  var accountDisplay: String {
    let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedEmail.isEmpty { return trimmedEmail }
    let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedUsername.isEmpty { return trimmedUsername }
    return name.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

// MARK: - Cloudup Cloud Provider

final class CloudupCloudProvider: CloudProvider {
  let providerType: CloudProviderType = .cloudup

  static let defaultAPIBaseURL = URL(string: "https://api.cloudup.com")!
  static let defaultWebBaseURL = URL(string: "https://cloudup.com")!
  static let defaultDirectBaseURL = URL(string: "https://cldup.com")!
  /// Standard Cloudup per-file upload limit (200 MB).
  static let maxFileSize: Int64 = 200 * 1024 * 1024
  private static let userAgent = "CH93Shot (os: darwin)"

  private let token: String
  /// Non-empty for Cloudup app-token auth (`X-Cloudup-Token` + `X-Cloudup-Fingerprint`).
  /// Empty for OAuth 2.0 Bearer token auth (`Authorization: Bearer ...`).
  private let fingerprint: String
  private let linkStyle: CloudupLinkStyle
  private let apiBaseURL: URL
  private let webBaseURL: URL
  private let directBaseURL: URL
  private let sessionConfiguration: URLSessionConfiguration

  /// Resolved account label (email or username) populated during `validate()`.
  private(set) var resolvedAccountDisplay: String?

  var usesLegacyAppToken: Bool {
    !fingerprint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  init(
    token: String,
    fingerprint: String,
    linkStyle: CloudupLinkStyle = CloudupLinkStyle.stored(),
    apiBaseURL: URL = CloudupCloudProvider.defaultAPIBaseURL,
    webBaseURL: URL = CloudupCloudProvider.defaultWebBaseURL,
    directBaseURL: URL = CloudupCloudProvider.defaultDirectBaseURL,
    sessionConfiguration: URLSessionConfiguration = .default
  ) {
    self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    self.fingerprint = fingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
    self.linkStyle = linkStyle
    self.apiBaseURL = apiBaseURL
    self.webBaseURL = webBaseURL
    self.directBaseURL = directBaseURL
    self.sessionConfiguration = sessionConfiguration
  }

  // MARK: - Account Login

  /// Sign in with a Cloudup email/username and password to obtain a persistent 100-char app token.
  /// The password is never persisted; only the returned `appToken` and `fingerprint` are stored in Keychain.
  static func login(
    login: String,
    password: String,
    fingerprint: String = UUID().uuidString.lowercased(),
    apiBaseURL: URL = CloudupCloudProvider.defaultAPIBaseURL,
    sessionConfiguration: URLSessionConfiguration = .default
  ) async throws -> CloudupLoginResult {
    let trimmedLogin = login.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedLogin.isEmpty, !password.isEmpty else {
      throw CloudError.invalidCredentials
    }

    var request = URLRequest(url: apiBaseURL.appendingPathComponent("app/login"))
    request.httpMethod = "POST"
    request.timeoutInterval = 30
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(fingerprint, forHTTPHeaderField: "X-Cloudup-Fingerprint")
    request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

    let payload: [String: String] = [
      "login": trimmedLogin,
      "pass": password,
      "platform": "darwin",
    ]
    request.httpBody = try JSONSerialization.data(withJSONObject: payload)

    let session = URLSession(configuration: sessionConfiguration)
    defer { session.finishTasksAndInvalidate() }

    let (data, response) = try await performRequest(request, session: session)
    let http = try requireHTTPResponse(response)

    if http.statusCode == 401 || http.statusCode == 403 {
      throw CloudError.invalidCredentials
    }
    guard (200..<300).contains(http.statusCode) else {
      throw CloudError.uploadFailed(
        statusCode: http.statusCode,
        message: Self.extractErrorMessage(from: data, statusCode: http.statusCode)
      )
    }

    struct LoginResponse: Decodable {
      let uid: String?
      let username: String?
      let email: String?
      let name: String?
      let appToken: String?

      enum CodingKeys: String, CodingKey {
        case uid, username, email, name
        case appToken = "app_token"
      }
    }

    guard let decoded = try? JSONDecoder().decode(LoginResponse.self, from: data),
      let appToken = decoded.appToken, !appToken.isEmpty
    else {
      throw CloudError.invalidResponse
    }

    return CloudupLoginResult(
      uid: decoded.uid ?? "",
      username: decoded.username ?? "",
      email: decoded.email ?? "",
      name: decoded.name ?? "",
      appToken: appToken,
      fingerprint: fingerprint
    )
  }

  // MARK: - CloudProvider

  /// Cloudup creates a fresh item per upload; `existingKey` is ignored.
  func upload(
    fileURL: URL,
    contentType: String,
    expireTime: CloudExpireTime,
    existingKey: String?,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> CloudUploadResult {
    guard !token.isEmpty else {
      throw CloudError.notConfigured
    }
    guard FileManager.default.fileExists(atPath: fileURL.path) else {
      throw CloudError.fileNotFound(fileURL)
    }
    let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
    let fileSize = (attributes[.size] as? NSNumber)?.int64Value ?? 0
    guard fileSize > 0 else {
      throw CloudError.uploadFailed(statusCode: 400, message: "Cannot upload an empty file.")
    }
    guard fileSize <= Self.maxFileSize else {
      throw CloudError.fileTooLarge(provider: providerType.displayName, limitBytes: Self.maxFileSize)
    }

    logger.info("Cloudup upload starting (\(fileSize) bytes, legacyAppToken=\(self.usesLegacyAppToken))")

    if usesLegacyAppToken {
      return try await uploadViaLegacyAppToken(
        fileURL: fileURL,
        fileSize: fileSize,
        contentType: contentType,
        progress: progress
      )
    } else {
      return try await uploadViaOAuthBearer(
        fileURL: fileURL,
        fileSize: fileSize,
        contentType: contentType,
        progress: progress
      )
    }
  }

  func generatePublicURL(for key: String) -> URL {
    webBaseURL.appendingPathComponent(key)
  }

  func delete(key: String) async throws {
    guard !usesLegacyAppToken else {
      logger.info("Cloudup delete skipped in app-token mode; open item page to delete")
      return
    }
    guard !token.isEmpty else { throw CloudError.notConfigured }

    let request = makeAuthorizedRequest(
      path: "items/\(key)",
      method: "DELETE"
    )
    let session = URLSession(configuration: sessionConfiguration)
    defer { session.finishTasksAndInvalidate() }

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)
    if http.statusCode == 401 || http.statusCode == 403 {
      throw CloudError.invalidCredentials
    }
    guard (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
      throw CloudError.uploadFailed(
        statusCode: http.statusCode,
        message: Self.extractErrorMessage(from: data, statusCode: http.statusCode)
      )
    }
  }

  /// Cloudup does not use bucket lifecycle expiration rules.
  func setExpiration(days: Int) async throws {}

  func removeExpiration() async throws {}

  func validate() async throws {
    guard !token.isEmpty else {
      throw CloudError.invalidCredentials
    }

    let path = usesLegacyAppToken ? "legacy/users/me" : "users/me"
    let request = makeAuthorizedRequest(path: path, method: "GET")

    let session = URLSession(configuration: sessionConfiguration)
    defer { session.finishTasksAndInvalidate() }

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)

    if http.statusCode == 401 || http.statusCode == 403 {
      throw CloudError.invalidCredentials
    }
    guard (200..<300).contains(http.statusCode) else {
      throw CloudError.uploadFailed(
        statusCode: http.statusCode,
        message: Self.extractErrorMessage(from: data, statusCode: http.statusCode)
      )
    }

    struct UserProfile: Decodable {
      let username: String?
      let email: String?
      let name: String?
    }

    if let profile = try? JSONDecoder().decode(UserProfile.self, from: data) {
      let email = profile.email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let username = profile.username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let name = profile.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      resolvedAccountDisplay = !email.isEmpty ? email : (!username.isEmpty ? username : (!name.isEmpty ? name : nil))
    }
  }

  // MARK: - App Token Upload Flow

  private func uploadViaLegacyAppToken(
    fileURL: URL,
    fileSize: Int64,
    contentType: String,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> CloudUploadResult {
    let session = URLSession(configuration: sessionConfiguration)
    defer { session.finishTasksAndInvalidate() }

    let fileName = fileURL.lastPathComponent
    let title = Self.displayTitle(for: fileURL)
    let isScreenshot = contentType.hasPrefix("image/")

    // 1. Create a stream/collection
    progress(0.05)
    let collectionUID = try await createLegacyCollection(title: title, session: session)

    // 2. Register the file item inside the collection
    progress(0.10)
    let createdItem = try await createLegacyFileItem(
      collectionUID: collectionUID,
      fileName: fileName,
      fileSize: fileSize,
      contentType: contentType,
      title: title,
      isScreenshot: isScreenshot,
      session: session
    )

    // 3. Request a presigned S3 PUT URL
    progress(0.15)
    let signedS3URL = try await fetchLegacySignedUploadURL(
      itemUID: createdItem.uid,
      fileName: fileName,
      contentType: contentType,
      session: session
    )

    // 4. Upload file bytes directly to S3 with progress
    try await uploadFileToS3(
      fileURL: fileURL,
      signedURL: signedS3URL,
      contentType: contentType,
      progress: { fraction in
        progress(0.15 + 0.80 * fraction)
      }
    )

    // 5. Mark the item complete to trigger Cloudup thumbnailing and publishing
    progress(0.97)
    try await completeLegacyFileItem(itemUID: createdItem.uid, session: session)
    progress(1.0)

    let shareURL = webBaseURL.appendingPathComponent(createdItem.uid)
    let streamURL = webBaseURL.appendingPathComponent(collectionUID)
    let directURL = Self.buildDirectURL(remote: createdItem.remote, directBaseURL: directBaseURL)

    let publicURL = Self.resolvePublicURL(
      linkStyle: linkStyle,
      shareURL: shareURL,
      streamURL: streamURL,
      directURL: directURL
    )

    return CloudUploadResult(
      publicURL: publicURL,
      key: createdItem.uid,
      fileSize: fileSize,
      uploadedAt: Date(),
      deleteURL: shareURL
    )
  }

  private func createLegacyCollection(title: String, session: URLSession) async throws -> String {
    var request = makeAuthorizedRequest(path: "legacy/collections", method: "POST")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["title": title])

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)
    try Self.validateHTTPStatus(http, data: data)

    struct CollectionResponse: Decodable {
      let uid: String
    }

    guard let decoded = try? JSONDecoder().decode(CollectionResponse.self, from: data),
      !decoded.uid.isEmpty
    else {
      throw CloudError.invalidResponse
    }
    return decoded.uid
  }

  private struct LegacyItemResponse: Decodable {
    let uid: String
    let remote: String?
  }

  private func createLegacyFileItem(
    collectionUID: String,
    fileName: String,
    fileSize: Int64,
    contentType: String,
    title: String,
    isScreenshot: Bool,
    session: URLSession
  ) async throws -> LegacyItemResponse {
    var request = makeAuthorizedRequest(path: "legacy/files/data/\(collectionUID)", method: "POST")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

    let payload: [String: Any] = [
      "filename": fileName,
      "size": fileSize,
      "mime": contentType,
      "title": title,
      "bucket": "cldup",
      "input": "upload",
      "index": 0,
      "screenshot": isScreenshot,
    ]
    request.httpBody = try JSONSerialization.data(withJSONObject: payload)

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)
    try Self.validateHTTPStatus(http, data: data)

    guard let decoded = try? JSONDecoder().decode(LegacyItemResponse.self, from: data),
      !decoded.uid.isEmpty
    else {
      throw CloudError.invalidResponse
    }
    return decoded
  }

  private func fetchLegacySignedUploadURL(
    itemUID: String,
    fileName: String,
    contentType: String,
    session: URLSession
  ) async throws -> URL {
    guard var components = URLComponents(
      url: apiBaseURL.appendingPathComponent("legacy/sign/\(itemUID)"),
      resolvingAgainstBaseURL: false
    ) else {
      throw CloudError.invalidResponse
    }
    components.queryItems = [
      URLQueryItem(name: "bucket", value: "cldup"),
      URLQueryItem(name: "name", value: fileName),
      URLQueryItem(name: "mime", value: contentType),
    ]
    guard let url = components.url else {
      throw CloudError.invalidResponse
    }

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 30
    applyAuthHeaders(to: &request)
    request.setValue("text/plain", forHTTPHeaderField: "Accept")

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)
    try Self.validateHTTPStatus(http, data: data)

    guard let raw = String(data: data, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !raw.isEmpty,
      let signedURL = URL(string: raw)
    else {
      throw CloudError.invalidResponse
    }
    return signedURL
  }

  private func completeLegacyFileItem(itemUID: String, session: URLSession) async throws {
    var request = makeAuthorizedRequest(path: "legacy/files/\(itemUID)", method: "PATCH")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let payload: [String: Any] = [
      "complete": true,
      "progress": 100,
    ]
    request.httpBody = try JSONSerialization.data(withJSONObject: payload)

    let (data, response) = try await Self.performRequest(request, session: session)
    let http = try Self.requireHTTPResponse(response)
    try Self.validateHTTPStatus(http, data: data)
  }

  // MARK: - OAuth Bearer Upload Flow

  private func uploadViaOAuthBearer(
    fileURL: URL,
    fileSize: Int64,
    contentType: String,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> CloudUploadResult {
    let session = URLSession(configuration: sessionConfiguration)
    defer { session.finishTasksAndInvalidate() }

    let fileName = fileURL.lastPathComponent
    let title = Self.displayTitle(for: fileURL)
    let isScreenshot = contentType.hasPrefix("image/")

    // 1. Create item (Cloudup creates a stream automatically when stream_id is omitted)
    progress(0.10)
    var createRequest = makeAuthorizedRequest(path: "items", method: "POST")
    createRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let createPayload: [String: Any] = [
      "filename": fileName,
      "size": fileSize,
      "mime": contentType,
      "title": title,
      "screenshot": isScreenshot,
    ]
    createRequest.httpBody = try JSONSerialization.data(withJSONObject: createPayload)

    let (createData, createResponse) = try await Self.performRequest(createRequest, session: session)
    let createHTTP = try Self.requireHTTPResponse(createResponse)
    try Self.validateHTTPStatus(createHTTP, data: createData)

    struct CreateItemResponse: Decodable {
      let id: String
      let streamID: String?
      let url: String?
      let directURL: String?
      let s3URL: String

      enum CodingKeys: String, CodingKey {
        case id, url
        case streamID = "stream_id"
        case directURL = "direct_url"
        case s3URL = "s3_url"
      }
    }

    guard let created = try? JSONDecoder().decode(CreateItemResponse.self, from: createData),
      !created.id.isEmpty,
      let signedS3URL = URL(string: created.s3URL)
    else {
      throw CloudError.invalidResponse
    }

    // 2. Upload file bytes directly to S3
    try await uploadFileToS3(
      fileURL: fileURL,
      signedURL: signedS3URL,
      contentType: contentType,
      progress: { fraction in
        progress(0.10 + 0.85 * fraction)
      }
    )

    // 3. Mark item complete
    progress(0.97)
    var patchRequest = makeAuthorizedRequest(path: "items/\(created.id)", method: "PATCH")
    patchRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
    patchRequest.httpBody = try JSONSerialization.data(withJSONObject: [
      "complete": true,
      "progress": 100,
    ])
    let (patchData, patchResponse) = try await Self.performRequest(patchRequest, session: session)
    let patchHTTP = try Self.requireHTTPResponse(patchResponse)
    try Self.validateHTTPStatus(patchHTTP, data: patchData)
    progress(1.0)

    let shareURL = created.url.flatMap(URL.init(string:)) ?? webBaseURL.appendingPathComponent(created.id)
    let streamURL = created.streamID.flatMap { $0.isEmpty ? nil : webBaseURL.appendingPathComponent($0) } ?? shareURL
    let directURL = created.directURL.flatMap { $0.isEmpty ? nil : URL(string: $0) }

    let publicURL = Self.resolvePublicURL(
      linkStyle: linkStyle,
      shareURL: shareURL,
      streamURL: streamURL,
      directURL: directURL
    )

    return CloudUploadResult(
      publicURL: publicURL,
      key: created.id,
      fileSize: fileSize,
      uploadedAt: Date(),
      deleteURL: shareURL
    )
  }

  // MARK: - S3 Presigned PUT Upload

  private func uploadFileToS3(
    fileURL: URL,
    signedURL: URL,
    contentType: String,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    var request = URLRequest(url: signedURL)
    request.httpMethod = "PUT"
    request.timeoutInterval = 300
    request.setValue(contentType, forHTTPHeaderField: "Content-Type")

    let taskBox = CloudupUploadTaskBox()
    let (data, response) = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let delegate = CloudupS3UploadDelegate(progress: progress) { result in
          continuation.resume(with: result)
        }
        let session = URLSession(configuration: sessionConfiguration, delegate: delegate, delegateQueue: nil)
        let task = session.uploadTask(with: request, fromFile: fileURL)
        taskBox.set(task)
        task.resume()
      }
    } onCancel: {
      taskBox.cancel()
    }

    let http = try Self.requireHTTPResponse(response)
    guard (200..<300).contains(http.statusCode) else {
      let bodyText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let message = bodyText.isEmpty
        ? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
        : String(bodyText.prefix(240))
      throw CloudError.uploadFailed(statusCode: http.statusCode, message: message)
    }
  }

  // MARK: - Request & URL Helpers

  private func makeAuthorizedRequest(path: String, method: String) -> URLRequest {
    var request = URLRequest(url: apiBaseURL.appendingPathComponent(path))
    request.httpMethod = method
    request.timeoutInterval = 60
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    applyAuthHeaders(to: &request)
    return request
  }

  private func applyAuthHeaders(to request: inout URLRequest) {
    request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
    if usesLegacyAppToken {
      request.setValue(token, forHTTPHeaderField: "X-Cloudup-Token")
      request.setValue(fingerprint, forHTTPHeaderField: "X-Cloudup-Fingerprint")
    } else {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
  }

  private static func performRequest(
    _ request: URLRequest,
    session: URLSession
  ) async throws -> (Data, URLResponse) {
    do {
      return try await session.data(for: request)
    } catch {
      throw CloudError.networkError(error)
    }
  }

  private static func requireHTTPResponse(_ response: URLResponse) throws -> HTTPURLResponse {
    guard let http = response as? HTTPURLResponse else {
      throw CloudError.invalidResponse
    }
    return http
  }

  private static func validateHTTPStatus(_ http: HTTPURLResponse, data: Data) throws {
    if http.statusCode == 401 || http.statusCode == 403 {
      throw CloudError.invalidCredentials
    }
    guard (200..<300).contains(http.statusCode) else {
      throw CloudError.uploadFailed(
        statusCode: http.statusCode,
        message: extractErrorMessage(from: data, statusCode: http.statusCode)
      )
    }
  }

  private static func extractErrorMessage(from data: Data, statusCode: Int) -> String {
    struct ErrorPayload: Decodable {
      let error: String?
      let message: String?
      let errorDescription: String?

      enum CodingKeys: String, CodingKey {
        case error, message
        case errorDescription = "error_description"
      }
    }

    if let decoded = try? JSONDecoder().decode(ErrorPayload.self, from: data) {
      if let message = decoded.message, !message.isEmpty { return message }
      if let description = decoded.errorDescription, !description.isEmpty { return description }
      if let error = decoded.error, !error.isEmpty { return error }
    }
    if let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !raw.isEmpty
    {
      return String(raw.prefix(240))
    }
    return HTTPURLResponse.localizedString(forStatusCode: statusCode)
  }

  private static func displayTitle(for fileURL: URL) -> String {
    let base = fileURL.deletingPathExtension().lastPathComponent
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return base.isEmpty ? "CH93Shot Capture" : base
  }

  static func buildDirectURL(remote: String?, directBaseURL: URL = defaultDirectBaseURL) -> URL? {
    guard let remote else { return nil }
    let trimmed = remote.trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !trimmed.isEmpty else { return nil }
    return directBaseURL.appendingPathComponent(trimmed)
  }

  static func resolvePublicURL(
    linkStyle: CloudupLinkStyle,
    shareURL: URL,
    streamURL: URL,
    directURL: URL?
  ) -> URL {
    switch linkStyle {
    case .sharePage:
      return shareURL
    case .streamPage:
      return streamURL
    case .directLink:
      return directURL ?? shareURL
    }
  }
}

// MARK: - Upload Task Cancellation & Progress Delegate

private nonisolated final class CloudupUploadTaskBox: @unchecked Sendable {
  private let lock = NSLock()
  private var task: URLSessionTask?
  private var isCancelled = false

  func set(_ task: URLSessionTask) {
    let cancelNow = lock.withLock { () -> Bool in
      self.task = task
      return isCancelled
    }
    if cancelNow { task.cancel() }
  }

  func cancel() {
    let task = lock.withLock { () -> URLSessionTask? in
      isCancelled = true
      return self.task
    }
    task?.cancel()
  }
}

private final class CloudupS3UploadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  private let progressHandler: @Sendable (Double) -> Void
  private let completion: (Result<(Data, URLResponse), Error>) -> Void
  private var responseData = Data()

  init(
    progress: @escaping @Sendable (Double) -> Void,
    completion: @escaping (Result<(Data, URLResponse), Error>) -> Void
  ) {
    self.progressHandler = progress
    self.completion = completion
    super.init()
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didSendBodyData bytesSent: Int64,
    totalBytesSent: Int64,
    totalBytesExpectedToSend: Int64
  ) {
    guard totalBytesExpectedToSend > 0 else { return }
    progressHandler(min(Double(totalBytesSent) / Double(totalBytesExpectedToSend), 1.0))
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    responseData.append(data)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let error {
      completion(.failure(CloudError.networkError(error)))
    } else if let response = task.response {
      completion(.success((responseData, response)))
    } else {
      completion(.failure(CloudError.invalidResponse))
    }
    session.finishTasksAndInvalidate()
  }
}
