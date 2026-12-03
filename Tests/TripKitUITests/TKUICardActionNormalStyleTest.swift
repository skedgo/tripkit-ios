//
//  TKUICardActionNormalStyleTest.swift
//  TripKitUITests
//
//  Created by Adrian Schönig on 30/11/2026.
//  Copyright © 2026 SkedGo Pty Ltd. All rights reserved.
//

import SwiftUI
import Testing

@testable import TripKit
@testable import TripKitUI

@MainActor
@Suite("Card action normal styles")
struct TKUICardActionNormalStyleTest {

  @Test("Faded tint uses the accent colour")
  func fadedTint() {
    #expect(TKUICardActionNormalStyle.fadedTint.foregroundColor == .accentColor)
    #expect(TKUICardActionNormalStyle.fadedTint.backgroundColor == Color.accentColor.opacity(0.15))
  }

  @Test("Monochrome uses the label colour on a fill")
  func monochrome() {
    #expect(TKUICardActionNormalStyle.monochrome.foregroundColor == Color(uiColor: .tkLabelPrimary))
    #expect(TKUICardActionNormalStyle.monochrome.backgroundColor == Color(uiColor: .tertiarySystemFill))
  }

  @Test("Outline uses the label colour without a fill")
  func outline() {
    #expect(TKUICardActionNormalStyle.outline.foregroundColor == Color(uiColor: .tkLabelPrimary))
    #expect(TKUICardActionNormalStyle.outline.backgroundColor == .clear)
  }

}
