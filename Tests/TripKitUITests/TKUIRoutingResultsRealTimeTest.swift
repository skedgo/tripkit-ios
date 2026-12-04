//
//  TKUIRoutingResultsRealTimeTest.swift
//  TripKitUITests
//
//  Real-time updates change a trip's times in place, which can change the
//  order of a group's trips, so the results need to be rebuilt then.
//

#if canImport(Testing)

import CoreData
import Foundation
import Testing

import RxSwift

@testable import TripKit
@testable import TripKitUI

@MainActor
struct TKUIRoutingResultsRealTimeTest {

  /// Kept here, as managed objects don't retain their context
  private let context: NSManagedObjectContext

  init() throws {
    let model = try #require(TKTestCase.model)
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)
    context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
  }

  @Test func tripGroupsReEmitWhenATripsTimesChange() async throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("Data/routing-cycle-train-cycle.json")
    let response = try JSONDecoder().decode(TKAPI.RoutingResponse.self, from: Data(contentsOf: url))
    let request = try TKRoutingParser.addBlocking(response, into: context)
    let trip = try #require(request.tripGroups.first?.trips.first)

    var emissions = 0
    let disposable = TKUIRoutingResultsViewModel
      .observeTripGroups(.just((request, mutable: true)))
      .subscribe(onNext: { _ in emissions += 1 })
    defer { disposable.dispose() }
    try await Task.sleep(for: .seconds(1)) // past the throttling
    let before = emissions
    #expect(before > 0)

    // Like a real-time update, which changes the trip in place
    trip.departureTime = trip.departureTime.addingTimeInterval(5 * 60)
    context.processPendingChanges()
    try await Task.sleep(for: .seconds(1))

    #expect(emissions > before)
  }

}

#endif
