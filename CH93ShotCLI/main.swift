//
//  main.swift
//  ch93shot
//
//  The `ch93shot` command line tool, embedded at CH93Shot.app/Contents/Helpers.
//  All commands live in Packages/CH93ShotCLIKit (CH93ShotCLICore).
//

import Foundation
import CH93ShotCLICore

// CH93Shot.app's private OCR mode; handled before ArgumentParser so it stays out of
// `ch93shot help` and never touches the socket or launches the app.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == FastTextRecognitionHelper.argument {
  exit(FastTextRecognitionHelper.run(settingsJSON: CommandLine.arguments[2]))
}

await CH93ShotCommand.execute()
