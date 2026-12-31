import Foundation

extension WordPressClient {
  /// VideoPress uses the tus offset protocol over the WordPress.com method-override transport.
  /// A site password must never accompany the ticket to the upload service.
  func uploadVideo(_ file: URL, to login: Connection, chunkSize: Int = 8 * 1024 * 1024,
                   progress: @concurrent @Sendable (Double) async -> Void) async throws -> WordPressAttachment {
    let mime = try Self.mime(file)
    guard mime.hasPrefix("video/"), chunkSize > 0 else { throw WordPressError.unsupported }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let length = try handle.seekToEnd()
    guard length > 0 else { throw WordPressError.fileChanged }
    let ticket: [String: Any]
    do {
      ticket = try await object(login.request("wpcom/v2/videopress/upload-jwt", method: "POST"), forbidden: .noVideoPress)
    } catch WordPressError.http(404) { throw WordPressError.noVideoPress }
    guard let token = ticket["upload_token"] as? String, let address = ticket["upload_url"] as? String,
          let endpoint = try? Self.checkedURL(address) else { throw WordPressError.noVideoPress }

    func authorized(_ url: URL, key: String) throws -> URLRequest {
      guard url.host?.lowercased() == "public-api.wordpress.com", (url.port ?? 443) == 443,
            !key.isEmpty, !key.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
        throw WordPressError.insecureReply
      }
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")
      request.setValue(key, forHTTPHeaderField: "X-VideoPress-Upload-Token")
      return request
    }

    func transfer(_ request: URLRequest) async throws -> HTTPURLResponse {
      try Task.checkCancellation()
      let (_, reply) = try await send(request, nil)
      guard (200...299).contains(reply.statusCode) else { throw WordPressError.http(reply.statusCode) }
      return reply
    }

    let name = "capture-\(UUID().uuidString).\(file.pathExtension)"
    let metadata = ["filename " + Data(name.utf8).base64EncodedString(), "filetype " + Data(mime.utf8).base64EncodedString()]
    var start = try authorized(endpoint, key: token)
    start.setValue(String(length), forHTTPHeaderField: "Upload-Length")
    start.setValue(metadata.joined(separator: ","), forHTTPHeaderField: "Upload-Metadata")
    let created = try await transfer(start)
    guard let location = created.value(forHTTPHeaderField: "Location"),
          let link = URL(string: location, relativeTo: endpoint)?.absoluteURL else { throw WordPressError.insecureReply }
    let url = try Self.checkedURL(link.absoluteString)
    let sessionKey = created.value(forHTTPHeaderField: "X-VideoPress-Upload-Key-Token") ?? token
    var position: UInt64 = 0
    var failures = 0
    var checkOffset = false
    while position < length {
      var request = try authorized(url, key: sessionKey)
      let probing = checkOffset
      let expectedEnd: UInt64
      if probing {
        request.httpMethod = "GET"
        request.setValue("HEAD", forHTTPHeaderField: "X-HTTP-Method-Override")
        expectedEnd = min(length, position + UInt64(chunkSize))
      } else {
        try handle.seek(toOffset: position)
        let size = Int(min(length - position, UInt64(chunkSize)))
        guard let bytes = try handle.read(upToCount: size), bytes.count == size else { throw WordPressError.fileChanged }
        request.httpBody = bytes
        request.setValue("PATCH", forHTTPHeaderField: "X-HTTP-Method-Override")
        request.setValue("application/offset+octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(String(position), forHTTPHeaderField: "Upload-Offset")
        expectedEnd = position + UInt64(size)
      }
      let response: HTTPURLResponse
      do {
        response = try await transfer(request)
      } catch {
        try Task.checkCancellation()
        let retry: Bool
        switch error {
        case WordPressError.http(let code): retry = code == 409 || code == 429 || code >= 500
        case let error as URLError: retry = [.timedOut, .networkConnectionLost, .notConnectedToInternet].contains(error.code)
        default: retry = false
        }
        guard retry, failures < 4 else { throw error }
        try await Task.sleep(for: .milliseconds(500 << failures))
        failures += 1
        checkOffset = true
        continue
      }
      guard let raw = response.value(forHTTPHeaderField: "Upload-Offset"), let offset = UInt64(raw),
            offset >= position, offset <= expectedEnd, probing || offset == expectedEnd else { throw WordPressError.interrupted }
      if offset > position { failures = 0 }
      position = offset
      checkOffset = false
      await progress(Double(position) / Double(length))
      if position == length {
        guard let guid = response.value(forHTTPHeaderField: "X-VideoPress-Upload-Guid"),
              guid.range(of: "^[a-zA-Z0-9]{8}$", options: .regularExpression) != nil,
              let value = response.value(forHTTPHeaderField: "X-VideoPress-Upload-Media-Id"),
              let id = Int(value), id > 0 else { throw WordPressError.interrupted }
        return try WordPressAttachment(id: id, file: Self.checkedURL("https://videopress.com/v/" + guid), videoGUID: guid)
      }
    }
    throw WordPressError.interrupted
  }
}
