//
//  CommandName.swift
//  CH93ShotCLIProtocol
//
//  The name each build's helper is linked under on PATH. Keyed by the app's
//  bundle ID, like SocketLocation, so a Debug build never takes the release
//  build's `ch93shot` link.
//

public enum CommandName {
  public static let release = "ch93shot"
  public static let debug = "ch93shot-debug"

  public static func forAppBundleID(_ bundleID: String?) -> String {
    isDebugBundleID(bundleID) ? debug : release
  }

  public static func isDebugBundleID(_ bundleID: String?) -> Bool {
    bundleID?.hasSuffix(".debug") == true
  }
}
