//
//  TKUITripRealTimeUpdateTest.swift
//  TripKitUITests
//
//  A real-time update can come back with new template hash codes, which makes
//  the parser delete the trip's old segment references and rebuild its
//  segments. Views that are still showing the old segments must cope with that.
//

#if canImport(Testing)

import CoreData
import Foundation
import Testing
import UIKit

import RxSwift

@testable import TripKit
@testable import TripKitUI

@MainActor
struct TKUITripRealTimeUpdateTest {

  /// Kept here, as managed objects don't retain their context
  private let context: NSManagedObjectContext

  init() throws {
    let model = try #require(TKTestCase.model)
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)
    context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
  }

  @Test func segmentsViewKeepsWhatItShowedWhenResizedAfterUpdate() async throws {
    let trip = try parseTrip()

    let view = TKUITripSegmentsView(frame: .init(x: 0, y: 0, width: 1000, height: 44))
    view.configure(trip.segments(with: .inSummary))
    view.layoutIfNeeded()
    let before = view.texts
    #expect(before.contains("U1"))

    try await update(trip, shiftingHashCodesBy: 1)

    // Like rotating, which re-applies the configuration at the new size
    view.frame.size.width = 1100
    view.layoutIfNeeded()
    #expect(view.texts == before)
  }

  @Test func overviewReloadsRowsInPlaceAfterUpdate() async throws {
    let trip = try parseTrip()
    let before = TKUITripOverviewViewModel.buildSections(for: trip)

    try await update(trip, shiftingHashCodesBy: 1)

    let after = TKUITripOverviewViewModel.buildSections(for: trip)
    let changes = try Diff.differencesForSectionedView(initialSections: before, finalSections: after)
    #expect(changes.allSatisfy { $0.insertedItems.isEmpty && $0.deletedItems.isEmpty && $0.movedItems.isEmpty })
    #expect(changes.contains { !$0.updatedItems.isEmpty })
  }

  @Test func overviewRefreshesMapAfterUpdate() throws {
    // No public transport, as that'd fetch the services' content
    let trip = try parseTrip(fixture: "routing-motorbike")
    let updates = PublishSubject<Trip>()
    let viewModel = TKUITripOverviewViewModel(
      presentedTrip: .just(trip),
      includeTimeToLeaveNotification: false,
      realTimeUpdates: { _, _ in updates }
    )

    var refreshes = 0
    let disposable = viewModel.refreshMap.emit(onNext: { _ in refreshes += 1 })
    defer { disposable.dispose() }
    let before = refreshes

    updates.onNext(trip)
    #expect(refreshes == before + 1)
  }

}

// MARK: - Helpers

extension TKUITripRealTimeUpdateTest {

  nonisolated private static let fixture = "routing-pt-realtime"

  private func fixtureJSON(_ fixture: String = Self.fixture) throws -> [String: Any] {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("Data", isDirectory: true)
      .appendingPathComponent(fixture).appendingPathExtension("json")
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
  }

  private func response(from json: [String: Any]) throws -> TKAPI.RoutingResponse {
    try JSONDecoder().decode(TKAPI.RoutingResponse.self, from: JSONSerialization.data(withJSONObject: json))
  }

  private func parseTrip(fixture: String = Self.fixture) throws -> Trip {
    let request = try TKRoutingParser.addBlocking(response(from: fixtureJSON(fixture)), into: context)
    return try #require(request.tripGroups.first?.visibleTrip)
  }

  /// Updates the trip from the same response, but with every template hash
  /// code changed, like the server does when a template's content changes
  private func update(_ trip: Trip, shiftingHashCodesBy offset: Int) async throws {
    var json = try fixtureJSON()
    let shift = { (value: Any?) in ((value as? Int) ?? 0) + offset }
    json["segmentTemplates"] = (json["segmentTemplates"] as? [[String: Any]])?.map { template in
      var template = template
      template["hashCode"] = shift(template["hashCode"])
      return template
    }
    json["groups"] = (json["groups"] as? [[String: Any]])?.map { group in
      var group = group
      group["trips"] = (group["trips"] as? [[String: Any]])?.map { trip in
        var trip = trip
        trip["mainSegmentHashCode"] = shift(trip["mainSegmentHashCode"])
        trip["segments"] = (trip["segments"] as? [[String: Any]])?.map { segment in
          var segment = segment
          segment["segmentTemplateHashCode"] = shift(segment["segmentTemplateHashCode"])
          return segment
        }
        return trip
      }
      return group
    }
    let updated = try response(from: json)

    _ = try await withCheckedThrowingContinuation { continuation in
      TKRoutingParser.update(trip, from: updated) { continuation.resume(with: $0) }
    }
  }

}

extension UIView {
  /// Texts of all labels in this view and its subviews, from the front
  var texts: [String] {
    subviews.flatMap { subview in
      ((subview as? UILabel)?.text.map { [$0] } ?? []) + subview.texts
    }
  }
}

#endif
