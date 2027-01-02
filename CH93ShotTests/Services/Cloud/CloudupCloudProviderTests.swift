//
//  CloudupCloudProviderTests.swift
//  CH93ShotTests
//
//  Cloudup.com provider tests. Every network request hits an in-memory URLProtocol stub.
//

import Foundation
import XCTest
@testable import CH93Shot

final class CloudupCloudProviderTests: XCTestCase {

  private let apiBase = URL(string: "https://api.cloudup.test")!
  private let webBase = URL(string: "https://cloudup.test")!
  private let directBase = URL(string: "https://cldup.test")!
  private var tempDirectory: URL!

  override func setUpWithError() throws {
    tempDirectory = FileManager.default.temporaryDirectory
      .appendingPathComponent("CloudupCloudProviderTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    CloudupStubURLProtocol.reset()
  }

  override func tearDownWithError() throws {
    CloudupStubURLProtocol.reset()
    try? FileManager.default.removeItem(at: tempDirectory)
  }

  @MainActor
  func testSignInMethodsKeepSeparateTokens() {
    var draft = CloudupCredentialDraft(token: "account", fingerprint: "device", account: "user")
    XCTAssertTrue(draft.signedIn)
    draft.mode = .oauthToken
    XCTAssertEqual(draft.token, "")
    XCTAssertEqual(draft.displayName, "")
    draft.oauthToken = "  bearer  "
    XCTAssertEqual(draft.token, "bearer")
    draft.mode = .account
    XCTAssertEqual(draft.token, "account")
    draft.login = "other"
    XCTAssertFalse(draft.signedIn)
    XCTAssertEqual(draft.token, "")
    XCTAssertEqual(draft.displayName, "")
    draft.mode = .oauthToken
    XCTAssertEqual(draft.token, "bearer")
  }

  @MainActor
  func testEditedPasswordRequiresSignInAndImportedBearerCannotSignIn() {
    var draft = CloudupCredentialDraft(token: "account", fingerprint: "device", account: "user")
    draft.password = "replacement"
    XCTAssertEqual(draft.token, "")
    var imported = CloudupCredentialDraft(token: "bearer")
    XCTAssertEqual(imported.mode, .oauthToken)
    imported.mode = .account
    XCTAssertEqual(imported.token, "")
  }

  // MARK: - Login

  func testLogin_exchangesCredentialsForAppTokenAndFingerprint() async throws {
    CloudupStubURLProtocol.handler = { request in
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertEqual(request.url?.path, "/app/login")
      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Cloudup-Fingerprint"), "device-fp-123")
      XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
      let bodyData = CloudupStubURLProtocol.bodyData(from: request)
      let json = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
      XCTAssertEqual(json?["login"] as? String, "user@example.com")
      XCTAssertEqual(json?["pass"] as? String, "secret-pass")
      XCTAssertEqual(json?["platform"] as? String, "darwin")
      return CloudupStubURLProtocol.jsonResponse(
        url: request.url!,
        status: 200,
        body: """
          {"uid":"u123","username":"testuser","email":"user@example.com","name":"Test User","app_token":"\(String(repeating: "a", count: 100))"}
          """
      )
    }

    let result = try await CloudupCloudProvider.login(
      login: "user@example.com",
      password: "secret-pass",
      fingerprint: "device-fp-123",
      apiBaseURL: apiBase,
      sessionConfiguration: makeSessionConfig()
    )

    XCTAssertEqual(result.uid, "u123")
    XCTAssertEqual(result.username, "testuser")
    XCTAssertEqual(result.email, "user@example.com")
    XCTAssertEqual(result.accountDisplay, "user@example.com")
    XCTAssertEqual(result.appToken.count, 100)
    XCTAssertEqual(result.fingerprint, "device-fp-123")
  }

  func testLogin_maps403ToInvalidCredentials() async throws {
    CloudupStubURLProtocol.handler = { request in
      CloudupStubURLProtocol.jsonResponse(
        url: request.url!,
        status: 403,
        body: #"{"error":"Invalid credentials"}"#
      )
    }

    do {
      _ = try await CloudupCloudProvider.login(
        login: "testuser",
        password: "wrong",
        fingerprint: "fp",
        apiBaseURL: apiBase,
        sessionConfiguration: makeSessionConfig()
      )
      XCTFail("Expected invalid credentials")
    } catch CloudError.invalidCredentials {
    }
  }

  // MARK: - App Token Upload Flow

  func testUpload_legacyAppToken_fullFlowAndLinkStyles() async throws {
    var observedSteps: [String] = []

    CloudupStubURLProtocol.handler = { request in
      let method = request.httpMethod ?? ""
      let host = request.url?.host ?? ""
      let path = request.url?.path ?? ""

      if host == "s3.cloudup.test" {
        observedSteps.append("PUT_S3")
        XCTAssertEqual(method, "PUT")
        XCTAssertEqual(path, "/cldup/u1/iItem456/abcXYZ123.png")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Cloudup-Token"))
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Cloudup-Fingerprint"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "image/png")
        return CloudupStubURLProtocol.textResponse(url: request.url!, status: 200, body: "")
      }

      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Cloudup-Token"), "tok100")
      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Cloudup-Fingerprint"), "fp-1")
      XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
      XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))

      switch (method, path) {
      case ("POST", "/legacy/collections"):
        observedSteps.append("CREATE_COLLECTION")
        return CloudupStubURLProtocol.jsonResponse(
          url: request.url!,
          status: 200,
          body: #"{"uid":"cStream123","title":"shot"}"#
        )
      case ("POST", "/legacy/files/data/cStream123"):
        observedSteps.append("CREATE_ITEM")
        let body = try JSONSerialization.jsonObject(with: CloudupStubURLProtocol.bodyData(from: request)) as? [String: Any]
        XCTAssertEqual(body?["filename"] as? String, "shot.png")
        return CloudupStubURLProtocol.jsonResponse(
          url: request.url!,
          status: 200,
          body: #"{"uid":"iItem456","remote":"u1/iItem456/abcXYZ123.png"}"#
        )
      case ("GET", "/legacy/sign/iItem456"):
        observedSteps.append("SIGN_S3")
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query?.first { $0.name == "name" }?.value, "abcXYZ123.png")
        XCTAssertEqual(query?.first { $0.name == "mime" }?.value, "image/png")
        return CloudupStubURLProtocol.textResponse(
          url: request.url!,
          status: 200,
          body: "https://s3.cloudup.test/cldup/u1/iItem456/abcXYZ123.png?sig=1"
        )
      case ("PATCH", "/legacy/files/iItem456"):
        observedSteps.append("COMPLETE")
        let bodyData = CloudupStubURLProtocol.bodyData(from: request)
        let json = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        XCTAssertEqual(json?["complete"] as? Bool, true)
        XCTAssertEqual(json?["progress"] as? Int, 100)
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"ok":true}"#)
      default:
        XCTFail("Unexpected request: \(method) \(request.url?.absoluteString ?? "")")
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 500, body: "{}")
      }
    }

    let file = try makeFile(named: "shot.png", bytes: 128)
    let provider = makeProvider(token: "tok100", fingerprint: "fp-1", linkStyle: .sharePage)

    let result = try await provider.upload(
      fileURL: file,
      contentType: "image/png",
      expireTime: .permanent,
      existingKey: nil,
      progress: { _ in }
    )

    XCTAssertEqual(observedSteps, ["CREATE_COLLECTION", "CREATE_ITEM", "SIGN_S3", "PUT_S3", "COMPLETE"])
    XCTAssertEqual(result.publicURL.absoluteString, "https://cloudup.test/iItem456")
    XCTAssertEqual(result.deleteURL?.absoluteString, "https://cloudup.test/iItem456")
    XCTAssertEqual(result.key, "iItem456")
    XCTAssertEqual(result.fileSize, 128)

    // Verify direct link style produces cldup.com URL
    let directProvider = makeProvider(token: "tok100", fingerprint: "fp-1", linkStyle: .directLink)
    let directResult = try await directProvider.upload(
      fileURL: file,
      contentType: "image/png",
      expireTime: .permanent,
      existingKey: nil,
      progress: { _ in }
    )
    XCTAssertEqual(directResult.publicURL.absoluteString, "https://cldup.test/u1/iItem456/abcXYZ123.png")

    // Verify stream page style produces stream URL
    let streamProvider = makeProvider(token: "tok100", fingerprint: "fp-1", linkStyle: .streamPage)
    let streamResult = try await streamProvider.upload(
      fileURL: file,
      contentType: "image/png",
      expireTime: .permanent,
      existingKey: nil,
      progress: { _ in }
    )
    XCTAssertEqual(streamResult.publicURL.absoluteString, "https://cloudup.test/cStream123")
  }

  func testUpload_legacyMissingRemoteStopsBeforeSigning() async throws {
    CloudupStubURLProtocol.handler = { request in
      switch request.url?.path {
      case "/legacy/collections":
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"uid":"c1"}"#)
      case "/legacy/files/data/c1":
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"uid":"i1"}"#)
      default:
        XCTFail("Cannot sign a file without a remote name")
        throw URLError(.badURL)
      }
    }

    let file = try makeFile(named: "local.png", bytes: 16)
    do {
      _ = try await makeProvider(token: "tok", fingerprint: "fp").upload(
        fileURL: file, contentType: "image/png", expireTime: .permanent, existingKey: nil, progress: { _ in }
      )
      XCTFail("Expected invalid item response")
    } catch CloudError.invalidResponse {}
  }

  func testUpload_supportsVideoFiles() async throws {
    CloudupStubURLProtocol.handler = { request in
      if request.url?.host == "s3.cloudup.test" {
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "video/mp4")
        return CloudupStubURLProtocol.textResponse(url: request.url!, status: 200, body: "")
      }
      switch (request.httpMethod ?? "", request.url?.path ?? "") {
      case ("POST", "/legacy/collections"):
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"uid":"cVid1"}"#)
      case ("POST", "/legacy/files/data/cVid1"):
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"uid":"iVid2","remote":"clip.mp4"}"#)
      case ("GET", "/legacy/sign/iVid2"):
        return CloudupStubURLProtocol.textResponse(url: request.url!, status: 200, body: "https://s3.cloudup.test/cldup/clip.mp4")
      case ("PATCH", "/legacy/files/iVid2"):
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{}"#)
      default:
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 500, body: "{}")
      }
    }

    let file = try makeFile(named: "demo.mp4", bytes: 256)
    let result = try await makeProvider(token: "tok", fingerprint: "fp", linkStyle: .directLink).upload(
      fileURL: file,
      contentType: "video/mp4",
      expireTime: .permanent,
      existingKey: nil,
      progress: { _ in }
    )

    XCTAssertEqual(result.publicURL.absoluteString, "https://cldup.test/clip.mp4")
    XCTAssertEqual(result.key, "iVid2")
  }

  // MARK: - OAuth Bearer Upload Flow

  func testUpload_oauthBearer_fullFlow() async throws {
    var observedSteps: [String] = []

    CloudupStubURLProtocol.handler = { request in
      if request.url?.host == "s3.cloudup.test" {
        observedSteps.append("PUT_S3")
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "image/gif")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        return CloudupStubURLProtocol.textResponse(url: request.url!, status: 200, body: "")
      }

      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer jwt-token-xyz")
      XCTAssertNil(request.value(forHTTPHeaderField: "X-Cloudup-Token"))
      XCTAssertNil(request.value(forHTTPHeaderField: "X-Cloudup-Fingerprint"))
      XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))

      let bodyData = CloudupStubURLProtocol.bodyData(from: request)
      let body = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
      switch (request.httpMethod ?? "", request.url?.path ?? "") {
      case ("POST", "/streams"):
        observedSteps.append("CREATE_STREAM")
        XCTAssertEqual(body?["title"] as? String, "anim")
        return CloudupStubURLProtocol.jsonResponse(
          url: request.url!,
          status: 200,
          body: #"{"id":"cOAuthStream","url":"https://cloudup.test/cOAuthStream"}"#
        )
      case ("POST", "/items"):
        observedSteps.append("CREATE_ITEM")
        XCTAssertEqual(body?["stream_id"] as? String, "cOAuthStream")
        XCTAssertEqual(body?["filename"] as? String, "anim.gif")
        XCTAssertEqual(body?["mime"] as? String, "image/gif")
        XCTAssertEqual(body?["size"] as? Int, 64)
        return CloudupStubURLProtocol.jsonResponse(
          url: request.url!,
          status: 200,
          body: #"{"id":"iOAuth1","url":"https://cloudup.test/draft","direct_url":"","s3_url":"https://s3.cloudup.test/upload/direct.gif"}"#
        )
      case ("PATCH", "/items/iOAuth1"):
        observedSteps.append("COMPLETE")
        XCTAssertEqual(body?["complete"] as? Bool, true)
        XCTAssertEqual(body?["progress"] as? Int, 100)
        return CloudupStubURLProtocol.jsonResponse(
          url: request.url!,
          status: 200,
          body: #"{"id":"iOAuth1","url":"https://cloudup.test/iOAuth1","direct_url":"https://cldup.test/direct.gif"}"#
        )
      default:
        XCTFail("Unexpected request: \(request.httpMethod ?? "") \(request.url?.path ?? "")")
        return CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 500, body: "{}")
      }
    }

    let file = try makeFile(named: "anim.gif", bytes: 64)
    let styles: [(CloudupLinkStyle, String)] = [
      (.directLink, "https://cldup.test/direct.gif"),
      (.sharePage, "https://cloudup.test/iOAuth1"),
      (.streamPage, "https://cloudup.test/cOAuthStream"),
    ]
    for (style, url) in styles {
      observedSteps.removeAll()
      let provider = makeProvider(token: "jwt-token-xyz", fingerprint: "", linkStyle: style)
      let result = try await provider.upload(
        fileURL: file,
        contentType: "image/gif",
        expireTime: .permanent,
        existingKey: nil,
        progress: { _ in }
      )
      XCTAssertEqual(observedSteps, ["CREATE_STREAM", "CREATE_ITEM", "PUT_S3", "COMPLETE"])
      XCTAssertEqual(result.publicURL.absoluteString, url)
      XCTAssertEqual(result.deleteURL?.absoluteString, "https://cloudup.test/iOAuth1")
      XCTAssertEqual(result.key, "iOAuth1")
    }
  }

  func testOAuthDirectLinkWaitsForPublishedMetadataOnlyWhenNeeded() async throws {
    var reads = 0
    var failLookup = false
    CloudupStubURLProtocol.handler = { request in
      let url = try XCTUnwrap(request.url)
      let body: String
      switch (request.httpMethod, url.path) {
      case ("POST", "/streams"):
        body = #"{"id":"cTest"}"#
      case ("POST", "/items"):
        body = #"{"id":"iTest","s3_url":"https://s3.cloudup.test/file","direct_url":""}"#
      case ("PUT", "/file"):
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        body = ""
      case ("PATCH", "/items/iTest"):
        body = #"{"id":"iTest","url":"https://cloudup.test/iTest","direct_url":""}"#
      case ("GET", "/items/iTest"):
        reads += 1
        XCTAssertEqual(url.host, "api.cloudup.test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        if failLookup {
          return CloudupStubURLProtocol.jsonResponse(url: url, status: 503, body: "{}")
        }
        body = reads == 1 ? #"{"id":"iTest","direct_url":""}"# : #"{"id":"iTest","direct_url":"https://cldup.test/file.mp4"}"#
      default:
        XCTFail("Unexpected request: \(url)")
        throw URLError(.badURL)
      }
      return CloudupStubURLProtocol.jsonResponse(url: url, status: 200, body: body)
    }

    let file = try makeFile(named: "clip.mp4", bytes: 128)
    func upload(_ style: CloudupLinkStyle) async throws -> CloudUploadResult {
      try await makeProvider(token: "test", fingerprint: "", linkStyle: style).upload(
        fileURL: file, contentType: "video/mp4", expireTime: .permanent, existingKey: nil, progress: { _ in }
      )
    }
    let share = try await upload(.sharePage)
    XCTAssertEqual(share.publicURL.absoluteString, "https://cloudup.test/iTest")
    XCTAssertEqual(reads, 0)
    let direct = try await upload(.directLink)
    XCTAssertEqual(direct.publicURL.absoluteString, "https://cldup.test/file.mp4")
    XCTAssertEqual(direct.deleteURL, share.publicURL)
    XCTAssertEqual(reads, 2)
    failLookup = true
    let fallback = try await upload(.directLink)
    XCTAssertEqual(fallback.publicURL, share.publicURL)
    XCTAssertEqual(reads, 3)
  }

  // MARK: - Validation & Provider Metadata

  func testValidate_legacyAppTokenResolvesAccount() async throws {
    CloudupStubURLProtocol.handler = { request in
      XCTAssertEqual(request.url?.path, "/legacy/users/me")
      XCTAssertEqual(request.httpMethod, "GET")
      XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Cloudup-Token"), "tok100")
      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Cloudup-Fingerprint"), "fp-1")
      return CloudupStubURLProtocol.jsonResponse(
        url: request.url!,
        status: 200,
        body: #"{"username":"testuser","email":"user@example.com","name":"Test User"}"#
      )
    }

    let provider = makeProvider(token: "tok100", fingerprint: "fp-1")
    try await provider.validate()
    XCTAssertEqual(provider.resolvedAccountDisplay, "user@example.com")
  }

  func testValidate_oauthBearerUsesModernEndpoint() async throws {
    CloudupStubURLProtocol.handler = { request in
      XCTAssertEqual(request.url?.path, "/users")
      XCTAssertEqual(request.httpMethod, "GET")
      XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer jwt-123")
      return CloudupStubURLProtocol.jsonResponse(
        url: request.url!,
        status: 200,
        body: #"{"username":"testuser"}"#
      )
    }

    let provider = makeProvider(token: "jwt-123", fingerprint: "")
    try await provider.validate()
    XCTAssertEqual(provider.resolvedAccountDisplay, "testuser")
  }

  func testValidate_rejectsSuccessResponseWithoutAProfile() async throws {
    CloudupStubURLProtocol.handler = { request in
      CloudupStubURLProtocol.jsonResponse(url: request.url!, status: 200, body: #"{"error":"not a profile"}"#)
    }
    for fingerprint in ["", "fp"] {
      do {
        try await makeProvider(token: "tok", fingerprint: fingerprint).validate()
        XCTFail("Expected invalid profile response")
      } catch CloudError.invalidResponse {}
    }
  }

  func testCredentialTransfer_roundTripsCloudupBearerAndDeviceTokens() throws {
    let configuration = CloudConfiguration(
      providerType: .cloudup, bucket: "", region: "", endpoint: nil, customDomain: nil, expireTime: .permanent
    )
    let passphrase = "test archive passphrase"
    for fingerprint in ["", "device-fingerprint"] {
      let payload = CloudCredentialTransferPayload(
        configuration: configuration, accessKey: "test-token", secretKey: fingerprint
      )
      let archive = try CloudCredentialTransferService.exportArchive(payload: payload, passphrase: passphrase)
      let imported = try CloudCredentialTransferService.importArchive(from: archive, passphrase: passphrase)
      XCTAssertEqual(imported, payload)
    }
  }

  func testUpload_rejectsOversizedFileWithoutNetwork() async throws {
    let file = tempDirectory.appendingPathComponent("huge.mp4")
    FileManager.default.createFile(atPath: file.path, contents: nil)
    let handle = try FileHandle(forWritingTo: file)
    try handle.truncate(atOffset: UInt64(CloudupCloudProvider.maxFileSize + 1))
    try handle.close()

    do {
      _ = try await makeProvider(token: "tok", fingerprint: "fp").upload(
        fileURL: file,
        contentType: "video/mp4",
        expireTime: .permanent,
        existingKey: nil,
        progress: { _ in }
      )
      XCTFail("Expected oversized file error")
    } catch CloudError.fileTooLarge(_, let limit) {
      XCTAssertEqual(limit, 200 * 1024 * 1024)
    }
  }

  func testProviderMetadataAndConfigurationValidity() {
    XCTAssertEqual(CloudProviderType.cloudup.rawValue, "cloudup")
    XCTAssertEqual(CloudProviderType.cloudup.displayName, "Cloudup")
    XCTAssertFalse(CloudProviderType.cloudup.usesObjectStorage)
    XCTAssertTrue(CloudProviderType.cloudup.usesCloudCredentials)
    XCTAssertFalse(CloudProviderType.cloudup.supportsRemoteDelete)

    let config = CloudConfiguration(
      providerType: .cloudup,
      bucket: "",
      region: "",
      endpoint: nil,
      customDomain: nil,
      expireTime: .permanent
    )
    XCTAssertTrue(config.isValid)
    XCTAssertNil(config.uploadDestinationID())
  }

  // MARK: - Helpers

  private func makeProvider(
    token: String,
    fingerprint: String,
    linkStyle: CloudupLinkStyle = .sharePage
  ) -> CloudupCloudProvider {
    CloudupCloudProvider(
      token: token,
      fingerprint: fingerprint,
      linkStyle: linkStyle,
      apiBaseURL: apiBase,
      webBaseURL: webBase,
      directBaseURL: directBase,
      sessionConfiguration: makeSessionConfig()
    )
  }

  private func makeSessionConfig() -> URLSessionConfiguration {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [CloudupStubURLProtocol.self]
    // Simulate a session belonging to a different account without touching the shared cookie store.
    let cookie = HTTPCookie(properties: [
      .domain: ".cloudup.test", .path: "/", .name: "session", .value: "unrelated-account",
    ])!
    config.httpCookieStorage?.setCookie(cookie)
    return config
  }

  private func makeFile(named name: String, bytes: Int) throws -> URL {
    let url = tempDirectory.appendingPathComponent(name)
    try Data(repeating: 0x42, count: bytes).write(to: url)
    return url
  }
}

// MARK: - URLProtocol Stub

private final class CloudupStubURLProtocol: URLProtocol {
  private static let lock = NSLock()
  nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

  static func reset() {
    lock.withLock {
      handler = nil
    }
  }

  static func jsonResponse(url: URL, status: Int, body: String) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
      url: url,
      statusCode: status,
      httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]
    )!
    return (response, Data(body.utf8))
  }

  static func textResponse(url: URL, status: Int, body: String) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
      url: url,
      statusCode: status,
      httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "text/plain"]
    )!
    return (response, Data(body.utf8))
  }

  static func bodyData(from request: URLRequest) -> Data {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
      let read = stream.read(&buffer, maxLength: buffer.count)
      if read <= 0 { break }
      data.append(buffer, count: read)
    }
    return data
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    let currentHandler = Self.lock.withLock { Self.handler }
    guard let currentHandler else {
      client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
      return
    }
    do {
      let (response, data) = try currentHandler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}
