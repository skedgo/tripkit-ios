//
//  TKUIServiceTextColorTest.swift
//  TripKitUITests
//
//  RM26731 — route numbers on a service colour use the text colour the backend
//  picked, as a guess from the service colour alone can be unreadable, e.g.,
//  dark text on Leicester's mid-blue buses.
//

#if canImport(Testing)

import UIKit
import Testing

import TripKit
@testable import TripKitUI

@MainActor
struct TKUIServiceTextColorTest {

  private let leicesterBlue = UIColor(red: 95/255, green: 149/255, blue: 237/255, alpha: 1)
  private let white = UIColor(red: 1, green: 1, blue: 1, alpha: 1)

  @Test func departureCellUsesServiceTextColor() throws {
    let cell = try #require(TKUIDepartureCell.nib.instantiate(withOwner: nil).first as? TKUIDepartureCell)
    cell.dataSource = TKUIDepartureCellContent(
      imageURL: nil,
      imageIsTemplate: false,
      imageTintColor: nil,
      modeName: "Bus",
      serviceShortName: "21",
      serviceColor: leicesterBlue,
      serviceTextColor: white,
      serviceIsCanceled: false,
      serviceOperatorName: nil,
      timeText: NSAttributedString(string: "On time"),
      lineText: nil,
      approximateTimeToDepart: nil,
      wheelchairAccessibility: .unknown,
      bicycleAccessibility: .unknown,
      alerts: []
    )

    #expect(cell.serviceShortNameLabel.textColor == white)
  }

  @Test func tripSegmentsUseServiceTextColor() throws {
    let view = TKUITripSegmentsView(frame: .init(x: 0, y: 0, width: 375, height: 44))
    view.configure([Segment(tripSegmentModeColor: leicesterBlue, tripSegmentModeTextColor: white, tripSegmentModeTitle: "21")])
    view.setNeedsLayout()
    view.layoutIfNeeded() // configuring waits for the first layout

    let label = try #require(labels(in: view).first { $0.text == "21" })
    #expect(label.textColor == white)
  }

}

// MARK: - Helpers

extension TKUIServiceTextColorTest {

  private struct Segment: TKUITripSegmentDisplayable {
    var tripSegmentModeColor: TKColor?
    var tripSegmentModeTextColor: TKColor?
    var tripSegmentModeImage: TKImage? = UIImage(systemName: "bus")
    var tripSegmentModeTitle: String?
    var tripSegmentAccessibilityLabel: String? { nil }
  }

  private func labels(in view: UIView) -> [UILabel] {
    ((view as? UILabel).map { [$0] } ?? []) + view.subviews.flatMap(labels(in:))
  }

}

#endif
