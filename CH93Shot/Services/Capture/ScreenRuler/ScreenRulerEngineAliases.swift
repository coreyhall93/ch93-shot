//
//  ScreenRulerEngineAliases.swift
//  CH93Shot
//
//  The measurement engine lives in the CH93ShotMeasureCore package so the `ch93shot` CLI can use
//  it too. These names keep the Screen Ruler code reading as before.
//

import CH93ShotMeasureCore

typealias ScreenRulerRaster = MeasureRaster
typealias ScreenRulerEdgeScanner = MeasureEdgeScanner
typealias ScreenRulerSpan = MeasureSpan
typealias ScreenRulerPixelRect = MeasurePixelRect
typealias ScreenRulerAxis = MeasureAxis
typealias ScreenRulerUnit = MeasureUnit
typealias ScreenRulerFormatter = MeasureFormatter
typealias ScreenRulerMeasurement = PixelMeasurement
