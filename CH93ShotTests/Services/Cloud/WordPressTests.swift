import Foundation
import XCTest
@testable import CH93Shot

/// A transport that never calls the network, reads the Keychain, or changes the clipboard.
private actor WordPressFixture {
  struct Reply: Sendable {
    let status: Int
    let text: String
    let headers: [String: String]
    init(_ status: Int, _ text: String = "", _ headers: [String: String] = [:]) {
      self.status = status
      self.text = text
      self.headers = headers
    }
  }
  var replies: [Reply]
  var requests: [URLRequest] = []
  var files: [URL] = []
  init(_ replies: [Reply]) { self.replies = replies }

  func send(_ request: URLRequest, file: URL?) throws -> (Data, HTTPURLResponse) {
    guard !replies.isEmpty else { throw URLError(.badServerResponse) }
    requests.append(request)
    if let file { files.append(file) }
    let reply = replies.removeFirst()
    let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
    return (Data(reply.text.utf8), response)
  }

  nonisolated var client: WordPressClient { WordPressClient { try await self.send($0, file: $1) } }
}

@MainActor
final class WordPressTests: XCTestCase {
  let root = URL(string: "https://team.example/wordpress")!
  var login: WordPressClient.Connection { .init(root: root, user: "test", password: "fixture") }
  let accepted = #"{"id":81,"source":"ch93-shot","shareUrl":"https://team.example/wordpress/s/valid123"}"#
  let upload = #"{"id":81,"source_url":"https://cdn.example/capture.png"}"#

  func testConnectDiscoversCapabilitiesAndScopesApproval() async throws {
    let index = #"{"routes":{"/wp/v2/media":{},"/wpcom/v2/videopress/upload-jwt":{}},"namespaces":["pressshot/v1"],"authentication":{"application-passwords":{"endpoints":{"authorization":"https://team.example/wp-admin/authorize-application.php"}}}}"#
    let fake = WordPressFixture([.init(200, index), .init(200, #"{"id":7,"capabilities":{"upload_files":true}}"#), .init(200,index)])
    let page = try await fake.client.approvalPage(site: root)
    XCTAssertEqual(page.host, "team.example")
    let site = try await fake.client.verify(login)
    XCTAssertEqual(WordPressTarget.choices(for: site, movie: true).count, 4)
    XCTAssertEqual(WordPressTarget.choices(for: site, movie: false).count, 2)
    let requests = await fake.requests
    XCTAssertNil(requests[0].value(forHTTPHeaderField: "Authorization"))
    XCTAssertEqual(requests[1].url?.path, "/wordpress/wp-json/wp/v2/users/me")
    XCTAssertNotNil(requests[1].value(forHTTPHeaderField: "Authorization"))
    let callback = "ch93shot://wordpress/attempt?site_url=https%3A%2F%2Fteam.example%2Fwordpress&user_login=test&password=fixture"
    let login = try WordPressApproval.parse(URL(string: callback)!, site: root, nonce: "attempt")
    XCTAssertEqual(login.user, "test")
    XCTAssertThrowsError(try WordPressApproval.parse(URL(string: callback)!, site: root, nonce: "other"))
    XCTAssertThrowsError(try WordPressApproval.parse(URL(string: callback + "&password=other")!, site: root, nonce: "attempt"))
    XCTAssertThrowsError(try WordPressApproval.parse(URL(string: callback)!, site: URL(string:"https://different.example")!, nonce:"attempt"))
  }

  func testMediaCanSucceedBeforeRegistrationAndOnlyRegistrationIsRetried() async throws {
    let fake = WordPressFixture([.init(201, upload), .init(400,#"{"code":"pressshot_unknown_source"}"#), .init(200, accepted)])
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let path = dir.appendingPathComponent("test.json")
    let site = WordPressSite(id: UUID(), root: root, userID: 7, username: "test", library: true, videoPress: false)
    try JSONEncoder().encode(WordPressSharing.Shelf(sites: [site])).write(to: path)
    let store = WordPressSharing(client: fake.client, storage: path)
    let target = WordPressTarget(site: site, register: true, useVideoPress: false)
    let file = dir.appendingPathComponent("never-share-this-name.png")
    do {
      _ = try await store.deliver(file: file, target: target, login: login)
      XCTFail("Expected registration failure")
    } catch { XCTAssertTrue(error.localizedDescription.contains("pressshot_shot_sources")) }
    let reopened = WordPressSharing(client: fake.client, storage: path)
    let pending = try XCTUnwrap(reopened.shelf.receipts.first)
    XCTAssertEqual(pending.media.id, 81)
    XCTAssertNil(pending.copyURL)
    let receipt = try await reopened.register(pending, login: login)
    XCTAssertEqual(receipt.copyURL?.path, "/wordpress/s/valid123")
    XCTAssertEqual(reopened.shelf.receipts.count, 1)
    let requests = await fake.requests
    let files = await fake.files
    XCTAssertEqual(files, [file])
    XCTAssertEqual(requests.compactMap { $0.url?.path }, [
      "/wordpress/wp-json/wp/v2/media",
      "/wordpress/wp-json/pressshot/v1/captures/81/register",
      "/wordpress/wp-json/pressshot/v1/captures/81/register"
    ])
    XCTAssertFalse(requests[0].value(forHTTPHeaderField:"Content-Disposition")!.contains("never-share"))
    let fields = try JSONDecoder().decode([String:String].self, from: XCTUnwrap(requests[1].httpBody))
    XCTAssertEqual(fields, ["source":"ch93-shot"])
    XCTAssertFalse(try String(contentsOf: path, encoding: .utf8).contains("fixture"))
  }

  func testRejectUntrustedApprovalAndShareLinks() async throws {
    for raw in ["http://example.com", "https://u:p@host.example", "https://test.example/?pass=a", ""] {
      XCTAssertThrowsError(try WordPressClient.siteURL(raw))
    }
    let fake = WordPressFixture([
      .init(200, #"{"authentication":{"application-passwords":{"endpoints":{"authorization":"https://other.example/approve"}}}}"#),
      .init(200, accepted.replacingOccurrences(of: "team.example", with: "wrong.example")),
      .init(200, accepted.replacingOccurrences(of: "81", with: "82")),
      .init(200, accepted.replacingOccurrences(of: "https:", with: "http:"))
    ])
    do { _ = try await fake.client.approvalPage(site: root); XCTFail() } catch {}
    for _ in 0..<3 {
      do { _ = try await fake.client.register(.init(id: 81, file: root, videoGUID: nil), on: login); XCTFail() }
      catch WordPressError.insecureReply {}
    }
  }

  func testVideoPressForbiddenTicketDoesNotMisreportBadCredentials() async throws {
    let forbidden = #"{"code":"rest_forbidden","data":{"status":403}}"#
    let fake = WordPressFixture([
      .init(403, forbidden), .init(401, #"{"code":"incorrect_password"}"#), .init(403, forbidden)
    ])
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    try Data([1]).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }

    do {
      _ = try await fake.client.uploadVideo(file, to: login) { _ in }
      XCTFail("A disconnected site cannot issue a VideoPress ticket")
    } catch WordPressError.noVideoPress {}
    do {
      _ = try await fake.client.uploadVideo(file, to: login) { _ in }
      XCTFail("Invalid credentials must still fail authentication")
    } catch WordPressError.credentials {}
    do {
      _ = try await fake.client.upload(file, to: login)
      XCTFail("Ordinary media permissions are independent of VideoPress")
    } catch WordPressError.credentials {}
    let requests = await fake.requests
    XCTAssertEqual(requests.count, 3)
    XCTAssertTrue(requests.allSatisfy { $0.url?.host == root.host })
  }

  func testVideoPressResumesAtServerOffsetWithoutForwardingPassword() async throws {
    let endpoint = "https://public-api.wordpress.com/upload"
    let fake = WordPressFixture([
      .init(200, #"{"upload_url":"https://public-api.wordpress.com/upload","upload_token":"ticket"}"#),
      .init(201,"",["Location": endpoint + "/session", "X-VideoPress-Upload-Key-Token":"chunk-key"]),
      .init(503), .init(200,"",["Upload-Offset":"2"]),
      .init(204,"",["Upload-Offset":"6"]),
      .init(204,"",["Upload-Offset":"8","X-VideoPress-Upload-Media-Id":"81","X-VideoPress-Upload-Guid":"abcd1234"]),
      .init(200, accepted)
    ])
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    try Data(0..<8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let result = try await fake.client.uploadVideo(file, to: login, chunkSize: 4) { _ in }
    XCTAssertEqual(result.videoGUID, "abcd1234")
    _ = try await fake.client.register(result, on: login)
    let requests = await fake.requests
    XCTAssertEqual(requests.count,7)
    for r in requests[1...5] {
      XCTAssertNil(r.value(forHTTPHeaderField:"Authorization"))
      XCTAssertEqual(r.url?.host, "public-api.wordpress.com")
    }
    XCTAssertEqual(requests[3].value(forHTTPHeaderField:"X-HTTP-Method-Override"), "HEAD")
    XCTAssertEqual(requests[4].httpBody, Data(2..<6))
    XCTAssertEqual(requests[5].httpBody, Data(6..<8))
    XCTAssertEqual(requests[4].value(forHTTPHeaderField:"X-VideoPress-Upload-Token"), "chunk-key")
    let payload = try JSONDecoder().decode([String:String].self, from: XCTUnwrap(requests.last?.httpBody))
    XCTAssertEqual(payload["videopressGuid"], "abcd1234")
  }

  func testNormalizesSiteAndPreservesCallbackValues() throws {
    let canonical = try WordPressClient.siteURL("EXAMPLE.com:443/")
    XCTAssertEqual(canonical.absoluteString, "https://example.com")
    XCTAssertEqual(try WordPressClient.siteURL("https://team.example/wordpress/"), root)
    let answer = URL(string: "ch93shot://wordpress/a?site_url=https%3A%2F%2Fexample.com%2F&user_login=user%252F&password=abc")!
    let connection = try WordPressApproval.parse(answer, site: canonical, nonce: "a")
    XCTAssertEqual(connection.user, "user%2F")
    XCTAssertEqual(try connection.request("").url?.absoluteString, "https://example.com/wp-json/")
    XCTAssertThrowsError(try WordPressApproval.parse(answer, site: root, nonce: "a"))
  }

  func testWordPressOnlyAndUnreadableHistory() async throws {
    let fixture = WordPressFixture([.init(201, upload)])
    let site = WordPressSite(id: UUID(), root: root, userID: 7, username: "test", library: false, videoPress: false)
    let choices = WordPressTarget.choices(for: site, movie: true)
    XCTAssertEqual(choices.count, 1)
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: path) }
    try Data("unreadable".utf8).write(to: path)
    let broken = WordPressSharing(client: fixture.client, storage: path)
    do { try await broken.connect(login); XCTFail() } catch WordPressError.history {}
    XCTAssertEqual(try Data(contentsOf: path), Data("unreadable".utf8))
    try JSONEncoder().encode(WordPressSharing.Shelf(sites: [site])).write(to: path)
    let store = WordPressSharing(client: fixture.client, storage: path)
    let receipt = try await store.deliver(file: path.appendingPathExtension("png"), target: choices[0], login: login)
    XCTAssertEqual(receipt.copyURL, receipt.media.file)
    XCTAssertFalse(receipt.pending)
    let sent = await fixture.requests
    XCTAssertEqual(sent.count, 1)
  }

  func testLibraryUsesTagDeltasAndOnlyChangesExistingLinks() async throws {
    let url = URL(string: "https://team.example/wordpress/s/valid123")!
    let link = #"{"kind":"shot","target":81,"url":"https://team.example/wordpress/s/valid123","expiresAt":null}"#
    let fixture = WordPressFixture([
      .init(200, #"{"id":81,"folderId":0,"tagIds":[1,2],"trashed":false,"folderLinked":false,"link":\#(link)}"#),
      .init(200, #"[{"id":7,"name":"Team","parent":0}]"#, ["X-WP-TotalPages":"2"]),
      .init(200, #"[{"id":9,"name":"Bugs","parent":7}]"#, ["X-WP-TotalPages":"2"]),
      .init(200, #"[{"id":1,"name":"Done"},{"id":2,"name":"Design"},{"id":3,"name":"Open"}]"#),
      .init(200, #"{"items":[{"id":81,"folderId":9,"tagIds":[2,3,4]}]}"#),
      .init(200, #"{"link":\#(link)}"#),
      .init(200, link.replacingOccurrences(of: "null", with: #""2099-01-01T00:00:00Z""#)),
      .init(200, #"{"link":null}"#)
    ])
    let client = fixture.client
    let shot = try await client.library(81, on: login)
    XCTAssertEqual(shot.currentLink, url)
    XCTAssertEqual(shot.folderName(try XCTUnwrap(shot.folders.last)), "Team / Bugs")
    try await client.organize(shot, selection: shot.selection, on: login)
    try await client.organize(shot, selection: .init(folder: 9, tags: [2,3], expiresAt: nil), on: login)
    let expiry = try XCTUnwrap(ISO8601DateFormatter().date(from: "2099-01-01T00:00:00Z"))
    try await client.changeExpiry(id: 81, url: url, expiry: expiry, on: login)
    do { try await client.changeExpiry(id: 81, url: url, expiry: nil, on: login); XCTFail() }
    catch WordPressError.staleLink {}
    let sent = await fixture.requests
    XCTAssertEqual(sent.count, 8)
    XCTAssertEqual(sent.last?.httpMethod, "GET")
    let changes = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(sent[4].httpBody)) as? [String: Any])
    XCTAssertEqual(changes["addTags"] as? [Int], [3])
    XCTAssertEqual(changes["removeTags"] as? [Int], [1])
    XCTAssertEqual(changes["folder"] as? Int, 9)
    let body = try JSONDecoder().decode([String:String].self, from: XCTUnwrap(sent[6].httpBody))
    XCTAssertEqual(body["expiresAt"], "2099-01-01T00:00:00Z")
  }

  func testVideoPressRejectsForeignUploadLocation() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    try Data(0..<8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let fake = WordPressFixture([
      .init(200, #"{"upload_url":"https://public-api.wordpress.com/upload","upload_token":"ticket"}"#),
      .init(201, "", ["Location":"https://other.example/session"])
    ])
    do { _ = try await fake.client.uploadVideo(file, to: login) { _ in }; XCTFail() }
    catch WordPressError.insecureReply {}
    let requests = await fake.requests
    XCTAssertEqual(requests.count, 2)
    XCTAssertTrue(requests.allSatisfy { $0.httpBody == nil })
  }
}
