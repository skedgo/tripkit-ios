//
//  TKUIRoutingQueryInputTitleViewTest.swift
//  TripKitUITests
//
//  The title uses a navigation bar, whose cancel button needs to stay in sync
//  with the `UIButton` that the card controller uses for dismissing cards.
//

#if canImport(Testing)

import Testing
import UIKit

import RxSwift
import RxCocoa

@testable import TripKit
@testable import TripKitUI

@MainActor
struct TKUIRoutingQueryInputTitleViewTest {

  @Test func showsItemsInNavigationBar() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    let item = view.navigationBar.topItem

    #expect(item?.title == Loc.ChangeRoute)
    #expect(item?.leftBarButtonItem === view.cancelItem)
    #expect(item?.rightBarButtonItem === view.routeItem)
  }

  @Test func cancelTriggersCardsDismissButton() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    var dismissals = 0
    view.closeButton.addAction(UIAction { _ in dismissals += 1 }, for: .touchUpInside)

    view.cancelItem.primaryAction?.performWithSender(nil, target: nil)

    #expect(dismissals == 1)
  }

  @Test func cancelHidesWithCardsDismissButton() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    #expect(!view.cancelItem.isHidden)

    view.closeButton.isHidden = true
    #expect(view.cancelItem.isHidden)

    view.closeButton.isHidden = false
    #expect(!view.cancelItem.isHidden)

    view.closeButton.alpha = 0 // when there's a vertical bar
    #expect(view.cancelItem.isHidden)
  }

  @Test func onlyShowsRouteButtonWhenItCanBeUsed() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()

    view.rx.enableRoute.onNext(false)
    #expect(view.routeItem.isHidden)

    view.rx.enableRoute.onNext(true)
    #expect(!view.routeItem.isHidden)
    #expect(view.routeItem.isEnabled)
  }

  @Test func onlyAnimatesWhileCardIsInPlace() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    #expect(view.routeItem.isHidden)
    #expect(!view.fromIcon.animatesReplacement)
    #expect(!view.toIcon.animatesReplacement)

    view.didAppear()
    #expect(view.fromIcon.animatesReplacement)
    #expect(view.toIcon.animatesReplacement)

    view.willDisappear()
    #expect(!view.fromIcon.animatesReplacement)
    #expect(!view.toIcon.animatesReplacement)
  }

  @available(iOS 26.0, *)
  @Test func fillsCardWhenResultsAreBeneath() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    #expect(view.cardView.backgroundColor == .tkBackgroundNotClear)

    view.hasContentBeneath = true
    #expect(view.cardView.backgroundColor == .quaternarySystemFill)

    view.hasContentBeneath = false
    #expect(view.cardView.backgroundColor == .tkBackgroundNotClear)
  }

  @Test func showsSearchIconForFocusedField() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    view.setText(origin: Loc.CurrentLocation, destination: "", currentLocation: [.origin])
    let arrow = view.fromIcon.content.symbol
    let circle = view.toIcon.content.symbol

    view.textFieldDidBeginEditing(view.fromField)
    let search = view.fromIcon.content.symbol
    #expect(search != arrow)
    #expect(view.toIcon.content.symbol == circle)

    view.textFieldDidEndEditing(view.fromField)
    view.textFieldDidBeginEditing(view.toField)
    #expect(view.fromIcon.content.symbol == arrow)
    #expect(view.toIcon.content.symbol == search)

    view.textFieldDidEndEditing(view.toField)
    #expect(view.toIcon.content.symbol == circle)
  }

  @Test func editingFieldSearchesForIt() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    let disposeBag = DisposeBag()
    var events: [String] = []
    view.rx.selectedSearchMode.emit(onNext: { events.append($0.rawValue) }).disposed(by: disposeBag)
    view.rx.searchText.subscribe(onNext: { events.append($0) }).disposed(by: disposeBag)
    view.setText(origin: "Central", destination: "")

    view.textFieldDidBeginEditing(view.fromField)
    #expect(events == ["origin", "Central"])

    view.toField.text = "Red"
    view.toField.sendActions(for: .editingChanged)
    #expect(events == ["origin", "Central", "destination", "Red"])
  }

  @Test func focusesOnMissingLocationWhenOpening() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    view.setText(origin: Loc.CurrentLocation, destination: "")

    view.rx.searchMode.onNext(.destination)

    #expect(view.fieldToFocusOn === view.toField)
  }

  @Test func doesNotFocusWhenOpeningWithBothLocations() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    view.setText(origin: "Central", destination: "Redfern")

    view.rx.searchMode.onNext(.destination)
    #expect(view.fieldToFocusOn == nil)

    // ... but does when coming back from the details of a search result
    view.textFieldDidBeginEditing(view.toField)
    #expect(view.fieldToFocusOn === view.toField)
  }

  @Test func movesOnToMissingLocation() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    view.setText(origin: "Cent", destination: "")
    view.rx.searchMode.onNext(.origin)
    #expect(view.fieldToFocusOn === view.fromField)

    view.setText(origin: "Central", destination: "")
    view.rx.searchMode.onNext(.destination)
    #expect(view.fieldToFocusOn === view.toField)

    view.setText(origin: "Central", destination: "Redfern")
    view.rx.searchMode.onNext(nil)
    #expect(view.fieldToFocusOn == nil)
  }

  @Test func longNamesDoNotWidenCard() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    let container = UIView(frame: .init(x: 0, y: 0, width: 375, height: 400))
    view.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(view)
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: container.topAnchor),
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ])

    let long = String(repeating: "Circular Quay Station ", count: 10)
    view.setText(origin: long, destination: long)
    container.layoutIfNeeded()

    #expect(view.cardView.frame.minX == 20)
    #expect(view.cardView.frame.maxX == 355)
    #expect(view.swapButton.frame.maxX == view.cardView.bounds.maxX - 10)
  }

  @Test func linesUpWithResults() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    let card = UIView(frame: .init(x: 0, y: 0, width: 400, height: 400))
    let titleContainer = UIView(frame: .init(x: 0, y: 0, width: 400, height: 180))
    let tableContainer = UIView(frame: card.bounds)
    let tableView = UITableView(frame: card.bounds, style: .insetGrouped)
    tableView.layoutMargins = .init(top: 0, left: 16, bottom: 0, right: 16)
    view.frame = titleContainer.bounds
    card.addSubview(tableContainer)
    tableContainer.addSubview(tableView)
    card.addSubview(titleContainer)
    titleContainer.addSubview(view)

    view.alignCard(with: tableView)
    card.layoutIfNeeded()

    #expect(view.cardView.frame.minX == 16)
    #expect(view.cardView.frame.maxX == 384)
  }

  @Test func settingTextDoesNotCountAsTyping() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()
    let disposeBag = DisposeBag()
    var texts: [String] = []
    view.rx.searchText.subscribe(onNext: { texts.append($0) }).disposed(by: disposeBag)

    view.setText(origin: "Central", destination: "Redfern")

    #expect(view.fromField.text == "Central")
    #expect(view.toField.text == "Redfern")
    #expect(texts.isEmpty)
  }

  @Test func highlightsCurrentLocation() {
    let view = TKUIRoutingQueryInputTitleView.newInstance()

    view.setText(origin: Loc.CurrentLocation, destination: "Redfern", currentLocation: [.origin])
    #expect(view.fromField.textColor == .tkAppTintColor)
    #expect(view.toField.textColor == .tkLabelPrimary)
    #expect(view.fromIcon.content.symbol != view.toIcon.content.symbol)

    view.setText(origin: "Central", destination: "Redfern")
    #expect(view.fromField.textColor == .tkLabelPrimary)
    #expect(view.fromIcon.content.symbol == view.toIcon.content.symbol)
  }

}

#endif
