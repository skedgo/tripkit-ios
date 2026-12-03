//
//  TKUIDepartureCellTest.swift
//  TripKitUITests
//
//  RM26266 — a service can be both wheelchair and bike accessible, and the
//  departures list should then show both icons, wheelchair first.
//

#if canImport(Testing)

import UIKit
import Testing

import TripKit
@testable import TripKitUI

@MainActor
struct TKUIDepartureCellTest {

  @Test func showsWheelchairAndBicycleIconsTogether() throws {
    // Bike icons only show while bikes and micromobility aren't hidden
    let previouslyHidden = ["cy_bic", "me_mic"].filter(TKSettings.modeIdentifierIsHidden)
    previouslyHidden.forEach { TKSettings.setModeIdentifier($0, toHidden: false) }
    defer { previouslyHidden.forEach { TKSettings.setModeIdentifier($0, toHidden: true) } }

    let cell = try #require(TKUIDepartureCell.nib.instantiate(withOwner: nil).first as? TKUIDepartureCell)
    cell.dataSource = content(
      wheelchair: .notAccessible, // shown regardless of the wheelchair setting
      bicycle: .accessible
    )

    let labels = visibleImageViews(in: cell.contentView).compactMap(\.accessibilityLabel)
    let bicycleTitle = try #require(TKBicycleAccessibility.accessible.title)
    let wheelchair = try #require(labels.firstIndex(of: TKWheelchairAccessibility.notAccessible.title))
    let bicycle = try #require(labels.firstIndex(of: bicycleTitle))
    #expect(wheelchair < bicycle)
  }

  private func content(wheelchair: TKWheelchairAccessibility, bicycle: TKBicycleAccessibility) -> TKUIDepartureCellContent {
    TKUIDepartureCellContent(
      imageURL: nil,
      imageIsTemplate: false,
      imageTintColor: nil,
      modeName: "Train",
      serviceShortName: "T8",
      serviceColor: nil,
      serviceIsCanceled: false,
      serviceOperatorName: nil,
      timeText: NSAttributedString(string: "On time"),
      lineText: nil,
      approximateTimeToDepart: nil,
      wheelchairAccessibility: wheelchair,
      bicycleAccessibility: bicycle,
      alerts: []
    )
  }

  /// Image views that aren't hidden themselves or through an ancestor, in layout order
  private func visibleImageViews(in view: UIView) -> [UIImageView] {
    guard !view.isHidden else { return [] }
    let own = (view as? UIImageView).map { [$0] } ?? []
    let children = (view as? UIStackView)?.arrangedSubviews ?? view.subviews
    return own + children.flatMap(visibleImageViews(in:))
  }

}

#endif
