//
//  TKUITripAlertToggleTest.swift
//  TripKitUITests
//
//  One tap on the trip alert switch must subscribe the trip once. Repeated
//  subscribes land on different servers, and each then sends every alert.
//

#if canImport(Testing)

import CoreData
import Foundation
import Testing
import UIKit

import RxSwift
import TGCardViewController

@testable import TripKit
@testable import TripKitUI

@MainActor
@Suite(.serialized)
struct TKUITripAlertToggleTest {

  /// Kept here, as managed objects don't retain their context
  private let context: NSManagedObjectContext

  init() throws {
    let model = try #require(TKTestCase.model)
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)
    context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
  }

  @Test func oneTapTogglesOnceAfterCardAppearsAgain() async throws {
    TKUINotificationManager.shared.subscribe(to: .tripAlerts) { _ in }

    let card = TKUITripOverviewCard(trip: try parseTrip())
    let tableView = UITableView(frame: .init(x: 0, y: 0, width: 375, height: 600))
    card.didBuild(tableView: tableView, cardView: TGCardView(frame: tableView.frame))
    try await Task.sleep(for: .milliseconds(100)) // let the view model's drivers emit

    // Appearing, and coming back to the card, e.g., from a segment, rebuild
    // its footer. (`didAppear` itself needs a card controller.)
    card.isVisible.onNext(true)
    card.isVisible.onNext(false)
    card.isVisible.onNext(true)
    #expect(tableView.tableFooterView?.subviews.contains(card.notificationFooterView) == true)

    var toggles = 0
    let disposable = card.alertsToggled.subscribe(onNext: { _ in toggles += 1 })
    defer { disposable.dispose() }

    card.notificationFooterView.notificationSwitch.simulateValueChanged()
    #expect(toggles == 1)
  }

  @Test func overlappingTogglesRunOnce() async throws {
    let trip = try parseTrip()
    trip.subscribeURL = URL(string: "https://example.com/subscribe")
    let delegate = CountingDelegate()
    TKUINotificationManager.shared.delegate = delegate
    defer { TKUINotificationManager.shared.delegate = nil }

    async let first = TKUITripOverviewViewModel.toggleNotifications(enabled: true, trip: trip, includeTimeToLeaveNotification: false)
    async let second = TKUITripOverviewViewModel.toggleNotifications(enabled: true, trip: trip, includeTimeToLeaveNotification: false)
    async let third = TKUITripOverviewViewModel.toggleNotifications(enabled: true, trip: trip, includeTimeToLeaveNotification: false)
    _ = try await (first, second, third)

    #expect(delegate.permissionChecks == 1)
  }

  /// Overlapping toggles get dropped, so the switch mustn't take a tap that'd
  /// be ignored, e.g., turning alerts back on while they're being turned off
  @Test func switchIsDisabledWhileToggling() async throws {
    TKUINotificationManager.shared.subscribe(to: .tripAlerts) { _ in }
    let trip = try parseTrip()
    trip.subscribeURL = URL(string: "https://example.com/subscribe")
    let delegate = CountingDelegate()
    TKUINotificationManager.shared.delegate = delegate
    defer { TKUINotificationManager.shared.delegate = nil }

    let card = TKUITripOverviewCard(trip: trip)
    let tableView = UITableView(frame: .init(x: 0, y: 0, width: 375, height: 600))
    card.didBuild(tableView: tableView, cardView: TGCardView(frame: tableView.frame))
    try await Task.sleep(for: .milliseconds(100)) // let the view model's drivers emit
    let toggle = try #require(card.notificationFooterView.notificationSwitch)
    #expect(toggle.isEnabled)

    let toggling = Task {
      try await TKUITripOverviewViewModel.toggleNotifications(enabled: true, trip: trip, includeTimeToLeaveNotification: false)
    }
    try await Task.sleep(for: .milliseconds(20))
    #expect(!toggle.isEnabled)

    _ = try await toggling.value
    #expect(toggle.isEnabled)
  }
}

private extension TKUITripAlertToggleTest {

  /// No public transport, as that'd fetch the services' content
  func parseTrip() throws -> Trip {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("Data/routing-motorbike.json")
    let response = try JSONDecoder().decode(TKAPI.RoutingResponse.self, from: Data(contentsOf: url))
    let request = try TKRoutingParser.addBlocking(response, into: context)
    return try #require(request.tripGroups.first?.visibleTrip)
  }
}

private extension UIControl {
  /// `sendActions(for:)` needs a running `UIApplication`, which this test bundle has no host for
  func simulateValueChanged() {
    for target in allTargets {
      for action in actions(forTarget: target, forControlEvent: .valueChanged) ?? [] {
        (target as NSObject).perform(NSSelectorFromString(action), with: self)
      }
    }
  }
}

@MainActor
private final class CountingDelegate: TKUINotificationManagerDelegate {
  var permissionChecks = 0

  /// Denies permissions after a pause, so that the toggles overlap, but nothing gets subscribed
  func notificationsPermissionsNeeded() async -> Bool {
    permissionChecks += 1
    try? await Task.sleep(for: .milliseconds(100))
    return false
  }

  func notificationRequireUserToken() async throws {}
}

#endif
