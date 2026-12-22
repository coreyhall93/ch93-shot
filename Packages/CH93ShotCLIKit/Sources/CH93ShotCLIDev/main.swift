//
//  main.swift
//  ch93shot-dev
//
//  Development-only entry point: `swift run ch93shot-dev <command>`. Point it at
//  a Debug build with CH93SHOT_APP_PATH=/path/to/CH93Shot.app.
//

import CH93ShotCLICore

await CH93ShotCommand.execute()
