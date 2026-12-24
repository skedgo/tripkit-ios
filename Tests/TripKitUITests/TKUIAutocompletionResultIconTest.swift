//
//  TKUIAutocompletionResultIconTest.swift
//  TripKitUITests
//

#if canImport(Testing)

import Testing
import UIKit

import TripKit
@testable import TripKitUI

@MainActor
struct TKUIAutocompletionResultIconTest {

  @Test func modeWithColorHasGlyphInBackgroundColor() throws {
    let modeInfo = try #require(TKModeInfo.modeInfo(for: [
      "alt": "Bus", "localIcon": "bus", "color": ["red": 0, "green": 100, "blue": 200],
    ]))
    let colors = TKUIAutocompletionResultView.iconColors(for: modeInfo)
    #expect(colors.glyph == .tkBackgroundNotClear)
    #expect(colors.background == modeInfo.color)
  }

  @Test func modeWithoutColorHasGlyphInLabelColor() throws {
    let modeInfo = try #require(TKModeInfo.modeInfo(for: ["alt": "Bus", "localIcon": "bus"]))
    let colors = TKUIAutocompletionResultView.iconColors(for: modeInfo)
    #expect(colors.glyph == .tkLabelPrimary)
    #expect(colors.background == .tertiarySystemFill)
  }

}

#endif
