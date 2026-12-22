//
//  ArgumentConformances.swift
//  CH93ShotCLICore
//
//  Lets wire types be parsed directly from command-line values. `CLIRect` and
//  `DisplaySelector` already provide `init?(argument:)` in CH93ShotCLIProtocol.
//

import ArgumentParser
import CH93ShotCLIProtocol

extension CLIRect: ExpressibleByArgument {}

extension DisplaySelector: ExpressibleByArgument {}

extension CLIPoint: ExpressibleByArgument {}

extension CLIImageFormat: ExpressibleByArgument {
  /// Accepts `png`, `jpg`, `jpeg`, `webp`, `heic`, `heif` and `avif`.
  public init?(argument: String) {
    self.init(fileExtension: argument)
  }

  public static var allValueStrings: [String] {
    ["png", "jpg", "webp", "heic", "avif"]
  }
}

extension CLIVideoFormat: ExpressibleByArgument {}

extension CLIVideoQuality: ExpressibleByArgument {}
