//
//  TKUITripOverviewActionsTest.swift
//  TripKitUITests
//
//  The trip's actions sit in the card's title, so that they stay in place
//  while the segments scroll.
//

#if canImport(Testing)

import CoreData
import Foundation
import Testing
import UIKit

import TGCardViewController

@testable import TripKit
@testable import TripKitUI

@MainActor
@Suite(.serialized)
struct TKUITripOverviewActionsTest {

  /// Kept here, as managed objects don't retain their context
  private let context: NSManagedObjectContext

  init() throws {
    let model = try #require(TKTestCase.model)
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)
    context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
  }

  @Test func actionsAreInTitleOnceAfterCardAppearsAgain() async throws {
    TKUINotificationManager.shared.subscribe(to: .tripAlerts) { _ in } // adds the "Alert Me" action

    let card = TKUITripOverviewCard(trip: try parseTrip())
    guard case let .custom(titleView, _) = card.title else {
      Issue.record("Expected a custom title, not \(card.title)")
      return
    }
    let heightWithoutActions = fittingHeight(of: titleView)

    let tableView = UITableView(frame: .init(x: 0, y: 0, width: 375, height: 600))
    card.didBuild(tableView: tableView, cardView: TGCardView(frame: tableView.frame))
    try await Task.sleep(for: .milliseconds(100)) // let the view model's drivers emit

    // Coming back to the card, e.g., from a segment, rebuilds the actions.
    // (`didAppear` itself needs a card controller.)
    card.isVisible.onNext(true)
    card.isVisible.onNext(false)
    card.isVisible.onNext(true)

    #expect(actionsViews(in: titleView).count == 1)
    #expect(fittingHeight(of: titleView) >= heightWithoutActions + 40) // height of a button
  }

  /// A grouped table adds space above its first section unless it has a header
  @Test func segmentsStartRightBelowTitleWithActions() async throws {
    TKUINotificationManager.shared.subscribe(to: .tripAlerts) { _ in } // adds the "Alert Me" action

    let card = TKUITripOverviewCard(trip: try parseTrip())
    let tableView = UITableView(frame: .init(x: 0, y: 0, width: 375, height: 600), style: .insetGrouped)
    card.didBuild(tableView: tableView, cardView: TGCardView(frame: tableView.frame))
    try await Task.sleep(for: .milliseconds(100)) // let the view model's drivers emit
    card.isVisible.onNext(true)
    tableView.layoutIfNeeded()

    #expect(tableView.numberOfSections > 0)
    #expect(tableView.rectForRow(at: .init(row: 0, section: 0)).minY < 1)
  }

  /// Without actions, the title ends right below the segments
  @Test func titleKeepsHeightWithoutActions() throws {
    let titleView = TKUITripTitleView.newInstance()
    titleView.configure(with: .init(try parseTrip(), allowFading: false))
    titleView.frame.size = .init(width: 375, height: fittingHeight(of: titleView))
    titleView.layoutIfNeeded()

    let segments = titleView.convert(titleView.segmentView.bounds, from: titleView.segmentView)
    #expect(abs(titleView.bounds.maxY - segments.maxY - 8) < 0.5)
  }

}

private extension TKUITripOverviewActionsTest {

  func actionsViews(in view: UIView) -> [TKUICardActionsView] {
    view.subviews.flatMap { subview in
      (subview as? TKUICardActionsView).map { [$0] } ?? actionsViews(in: subview)
    }
  }

  func fittingHeight(of view: UIView) -> CGFloat {
    view.systemLayoutSizeFitting(
      .init(width: 375, height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
  }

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

#endif
