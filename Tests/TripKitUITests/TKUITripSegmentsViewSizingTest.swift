//
//  TKUITripSegmentsViewSizingTest.swift
//  TripKitUITests
//
//  The trip overview's title gets the segments view's width from its intrinsic
//  content size, so that has to cover everything, also after configuring it
//  again with wider content, e.g., after a real-time update.
//

#if canImport(Testing)

import Foundation
import Testing
import UIKit

import TripKit
@testable import TripKitUI

@MainActor
struct TKUITripSegmentsViewSizingTest {

  @Test func showsEverythingWhenSizedByContent() {
    let (container, view) = makeTitleLikeLayout()

    let scheduled = segments(isRealTime: false)
    view.configure(scheduled)
    layout(container)
    #expect(view.texts == unconstrainedTexts(for: scheduled))

    let realTime = segments(isRealTime: true)
    view.configure(realTime)
    layout(container)
    #expect(view.texts == unconstrainedTexts(for: realTime))
  }

  @Test func departureTimesAndRoutesTakeTheSameWidth() throws {
    let sydney = try #require(TimeZone(identifier: "Australia/Sydney"))
    func width(route: String = "8", departingAt hour: Int = 14, _ minute: Int = 10) throws -> CGFloat {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = sydney
      let departure = try #require(calendar.date(from: .init(year: 2026, month: 12, day: 4, hour: hour, minute: minute)))
      var segments = segments(isRealTime: false)
      segments[1] = Segment(tripSegmentModeColor: .systemBlue, tripSegmentModeImage: UIImage(systemName: "bus"), tripSegmentModeTitle: route, tripSegmentFixedDepartureTime: departure, tripSegmentTimeZone: sydney)
      let view = TKUITripSegmentsView()
      view.configure(segments)
      return view.intrinsicContentSize.width
    }

    // Otherwise a narrow "1" can be what makes one trip fit its details,
    // but not the next one
    #expect(try width(departingAt: 14, 10) == width(departingAt: 15, 00))
    #expect(try width(route: "11") == width(route: "88"))
  }

}

// MARK: - Helpers

extension TKUITripSegmentsViewSizingTest {

  private struct Segment: TKUITripSegmentDisplayable {
    var tripSegmentModeColor: TKColor? = nil
    var tripSegmentModeImage: TKImage?
    var tripSegmentModeTitle: String? = nil
    var tripSegmentFixedDepartureTime: Date? = nil
    var tripSegmentTimeZone: TimeZone? = nil
    var tripSegmentTimesAreRealTime: Bool = false
    var tripSegmentDistanceInMetres: Double? = nil
    var tripSegmentDuration: TimeInterval? = nil
    var tripSegmentIsWalking: Bool = false
    var tripSegmentAccessibilityLabel: String? { nil }
  }

  private func segments(isRealTime: Bool) -> [TKUITripSegmentDisplayable] {
    let walk = UIImage(systemName: "figure.walk")
    let bus = UIImage(systemName: "bus")
    return [
      Segment(tripSegmentModeImage: walk, tripSegmentDistanceInMetres: 300, tripSegmentDuration: 180, tripSegmentIsWalking: true),
      Segment(tripSegmentModeColor: .systemBlue, tripSegmentModeImage: bus, tripSegmentModeTitle: "199", tripSegmentFixedDepartureTime: Date(timeIntervalSince1970: 1_796_272_740), tripSegmentTimeZone: TimeZone(identifier: "Australia/Sydney"), tripSegmentTimesAreRealTime: isRealTime),
      Segment(tripSegmentModeImage: walk, tripSegmentDistanceInMetres: 950, tripSegmentDuration: 720, tripSegmentIsWalking: true),
    ]
  }

  /// Like `TKUITripTitleView`, which has it in a top-aligned vertical stack,
  /// with plenty of space, starting with the nib's width
  private func makeTitleLikeLayout() -> (UIView, TKUITripSegmentsView) {
    let container = UIView(frame: .init(x: 0, y: 0, width: 600, height: 100))
    let stack = UIStackView()
    stack.axis = .vertical
    stack.alignment = .leading
    stack.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      stack.topAnchor.constraint(equalTo: container.topAnchor),
    ])

    let view = TKUITripSegmentsView(frame: .init(x: 0, y: 0, width: 240, height: 40))
    view.translatesAutoresizingMaskIntoConstraints = false
    view.heightAnchor.constraint(equalToConstant: 40).isActive = true
    stack.addArrangedSubview(view)
    return (container, view)
  }

  /// Like the run loop, which lays out again after a size invalidation
  private func layout(_ view: UIView) {
    for _ in 0..<3 {
      view.setNeedsLayout()
      view.layoutIfNeeded()
    }
  }

  /// What the view shows with no size limit, i.e., everything
  private func unconstrainedTexts(for segments: [TKUITripSegmentDisplayable]) -> [String] {
    let view = TKUITripSegmentsView()
    view.configure(segments)
    _ = view.intrinsicContentSize
    return view.texts
  }

}

#endif
