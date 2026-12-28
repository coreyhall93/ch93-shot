import AppKit
import AuthenticationServices

/// WordPress sends the newly issued application password through an ephemeral browser
/// callback. Accept one response, for this connection attempt and this site only.
@MainActor
final class WordPressApproval: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let anchor: NSWindow
  private var session: ASWebAuthenticationSession?
  private var continuation: CheckedContinuation<URL, Error>?

  init(window: NSWindow) { anchor = window }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { anchor }

  func authorize(site: URL) async throws -> WordPressClient.Connection {
    let page = try await WordPressClient().approvalPage(site: site)
    let nonce = UUID().uuidString
    let callback = "ch93shot://wordpress/\(nonce)"
    let url = page.appending(queryItems: [
      URLQueryItem(name: "app_name", value: "CH93 Shot"),
      URLQueryItem(name: "app_id", value: "e48e2144-f1f9-44cf-893c-dc85a226fbb8"),
      URLQueryItem(name: "success_url", value: callback),
      URLQueryItem(name: "reject_url", value: callback + "?success=false")
    ])
    try Task.checkCancellation()
    let expires = Date().addingTimeInterval(600)
    let result = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
        self.continuation = continuation
        let browser = ASWebAuthenticationSession(url: url, callbackURLScheme: "ch93shot") { [weak self] answer, _ in
          Task { @MainActor in self?.finish(answer) }
        }
        browser.prefersEphemeralWebBrowserSession = true
        browser.presentationContextProvider = self
        session = browser
        if !browser.start() { finish(nil) }
      }
    } onCancel: {
      Task { @MainActor [weak self] in
        self?.session?.cancel()
        self?.finish(nil)
      }
    }
    try Task.checkCancellation()
    guard Date() < expires else { throw WordPressError.credentials }
    return try Self.parse(result, site: site, nonce: nonce)
  }

  private func finish(_ answer: URL?) {
    let pending = continuation
    continuation = nil
    session = nil
    if let answer { pending?.resume(returning: answer) }
    else { pending?.resume(throwing: CancellationError()) }
  }

  static func parse(_ url: URL, site: URL, nonce: String) throws -> WordPressClient.Connection {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.scheme == "ch93shot", parts.host == "wordpress", parts.path == "/" + nonce,
          parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil else {
      throw WordPressError.insecureReply
    }
    var fields: [String: String] = [:]
    for item in parts.queryItems ?? [] {
      guard let value = item.value, fields[item.name] == nil else { throw WordPressError.insecureReply }
      fields[item.name] = value
    }
    if fields["success"] == "false" { throw CancellationError() }
    guard let raw = fields["site_url"], let returned = try? WordPressClient.siteURL(raw),
      let expected = try? WordPressClient.siteURL(site.absoluteString), expected == returned,
      let username = fields["user_login"], !username.isEmpty, !username.contains(":"),
      let password = fields["password"], !password.isEmpty else { throw WordPressError.credentials }
    return .init(root: site, user: username, password: password)
  }
}
