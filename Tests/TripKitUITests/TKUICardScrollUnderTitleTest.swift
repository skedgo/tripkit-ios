//
//  TKUICardScrollUnderTitleTest.swift
//  TripKitUITests
//
//  On iOS 26 and later, a card's content scrolls under its title, so the
//  content starts at an inset rather than at the top of its scroll view.
//

#if canImport(Testing)

import Foundation
import MapKit
import Testing
import UIKit

import TGCardViewController

@testable import TripKit
@testable import TripKitUI

@MainActor
@Suite(.serialized)
struct TKUICardScrollUnderTitleTest {

  private static let titleHeight: CGFloat = 80

  // MARK: - Home card

  @Test func homeCardKeepsSoftEdgeUnderPlainTitle() {
    let card = TKUIHomeCard()

    guard case .custom = card.title else {
      Issue.record("Home card should use a plain custom title, not \(card.title)")
      return
    }
    #expect(card.titleScrollEdgeStyle == .soft)
  }

  // MARK: - Scrolling

  @Test(arguments: [
    (-80, 0),
    (-30, 50),
    (20, 100),
  ] as [(CGFloat, CGFloat)])
  func offsetFromTopStartsBelowTitle(offset: CGFloat, expected: CGFloat) {
    let scrollView = makeScrollView()
    scrollView.contentOffset.y = offset

    #expect(scrollView.offsetFromTop == expected)
  }

  @Test func embarkationScrollsToBelowTitle() {
    let scrollView = makeScrollView()
    let infoFrame = CGRect(x: 0, y: 300, width: 320, height: 60)

    let offset = TKUIServiceCard.embarkationOffset(for: infoFrame, in: scrollView)

    #expect(offset.y == 300 - Self.titleHeight)
  }

  // MARK: - Routing errors

  @Test func routingErrorStartsBelowTitleAndModePicker() {
    let card = TKUIRoutingResultsCard(destination: MKPointAnnotation())
    let cardView = TGCardView(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
    let tableView = UITableView(frame: cardView.bounds)
    tableView.contentInset.top = Self.titleHeight
    tableView.tableHeaderView = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
    cardView.addSubview(tableView)

    let error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "No trips"])
    let errorView = card.show(error, for: nil, cardView: cardView, tableView: tableView)
    cardView.layoutIfNeeded()

    #expect(errorView.frame.minY == Self.titleHeight + 40)
  }

  // MARK: - Helpers

  /// A scroll view whose content scrolls under a title
  private func makeScrollView() -> UIScrollView {
    let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
    scrollView.contentSize = CGSize(width: 320, height: 2000)
    scrollView.contentInset.top = Self.titleHeight
    return scrollView
  }

}

#endif
