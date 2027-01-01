//
//  TKUIRoutingQueryInputCard.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 22.10.19.
//  Copyright © 2019 SkedGo Pty Ltd. All rights reserved.
//

import Foundation
import MapKit
import SwiftUI

import TGCardViewController
import RxSwift
import RxCocoa

import TripKit

public protocol TKUIRoutingQueryInputCardDelegate: AnyObject {
  func routingQueryInput(card: TKUIRoutingQueryInputCard, selectedOrigin origin: MKAnnotation, destination: MKAnnotation)
}

/// An interactive card for searching for from and to locations.
///
/// Can be used standalone and is also integrated into ``TKUIRoutingResultsCard``.
///
/// When using standalone, you can provide a ``queryDelegate`` to determine what to do
/// when the "Route" button is pressed. Otherwise, a ``TKUIRoutingResultsCard`` will
/// be pushed onto the card stack.
public class TKUIRoutingQueryInputCard: TKUITableCard {
  public weak var queryDelegate: TKUIRoutingQueryInputCardDelegate?
  
  private let origin: MKAnnotation?
  private let destination: MKAnnotation?
  private let biasMapRect: MKMapRect
  var startMode: TKUIRoutingResultsViewModel.SearchMode? = nil
  
  private var viewModel: TKUIRoutingQueryInputViewModel!
  private let didAppear = PublishSubject<Void>()
  private let willDisappear = PublishSubject<Void>()
  private let routeTriggered = PublishSubject<Void>()
  private let accessoryTapped: PublishSubject<TKUIRoutingQueryInputViewModel.Item>?
  private let accessoryCallback = PublishSubject<(MKAnnotation, TKUIRoutingResultsViewModel.SearchMode)>()
  private let disposeBag = DisposeBag()
  
  private let titleView: TKUIRoutingQueryInputTitleView

  public init(origin: MKAnnotation? = nil, destination: MKAnnotation? = nil, biasMapRect: MKMapRect) {
    self.origin = origin
    self.destination = destination
    self.biasMapRect = biasMapRect
    self.titleView = TKUIRoutingQueryInputTitleView.newInstance()
    
    if TKUICustomization.shared.locationInfoTapHandler != nil {
      accessoryTapped = .init()
    } else {
      accessoryTapped = nil
    }
    
    let tableStyle: UITableView.Style
    if #available(iOS 26, *) {
      tableStyle = .insetGrouped
    } else {
      tableStyle = .plain
    }
    
    super.init(
      title: .custom(titleView, dismissButton: titleView.closeButton),
      style: tableStyle
    )
  }
  
  override public func didBuild(tableView: UITableView) {
    super.didBuild(tableView: tableView)
    
    let dataSource = RxTableViewSectionedAnimatedDataSource<TKUIAutocompletionViewModel.Section>(
      // Same as in `TKUIHomeCard`; by default, new sections slide in from the side
      animationConfiguration: AnimationConfiguration(insertAnimation: .fade, reloadAnimation: .fade, deleteAnimation: .fade),
      decideViewTransition: { _, _, _ in
        // Thanks to https://stackoverflow.com/a/59716978
        return UIAccessibility.isReduceMotionEnabled ? .reload : .animated
      },
      configureCell: { [weak accessoryTapped] _, tv, ip, item in
        let cell = tv.dequeueReusableCell(withIdentifier: "plain", for: ip)
        cell.contentConfiguration = UIHostingConfiguration {
          TKUIAutocompletionResultView(item: item) { [weak accessoryTapped] in
            accessoryTapped?.onNext($0)
          }
        }
        .margins(.all, 0) // the view uses the margins of iOS's subtitle cell
        if #available(iOS 26, *) {
          // Contrast from clear background in inset-grouped style
          cell.backgroundColor = .tkBackgroundNotClear
        }
        return cell
      },
      titleForHeaderInSection: { ds, index in
        return ds.sectionModels[index].title
      }
    )
    
    // Reset to `nil` as we'll overwrite these
    tableView.delegate = nil
    tableView.dataSource = nil

    tableView.register(UITableViewCell.self, forCellReuseIdentifier: "plain")
    
    if tableView.style == .insetGrouped {
      // Without a header, the table adds space at the top
      tableView.tableHeaderView = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: CGFloat.leastNonzeroMagnitude))
    }
    titleView.alignCard(with: tableView)
    
    let route = Signal.merge(
      titleView.rx.route,
      routeTriggered.asAssertingSignal()
    )
    
    viewModel = TKUIRoutingQueryInputViewModel(
      origin: origin,
      destination: destination,
      biasMapRect: biasMapRect,
      startMode: startMode,
      inputs: TKUIRoutingQueryInputViewModel.UIInput(
        searchText: titleView.rx.searchText.map { ($0, forced: false) },
        tappedRoute: route,
        selected: selectedItem(in: tableView, dataSource: dataSource),
        selectedSearchMode: titleView.rx.selectedSearchMode,
        tappedSwap: titleView.swapButton.rx.tap.asSignal(),
        accessoryTapped: accessoryTapped?.asAssertingSignal(),
        accessoryCallback: accessoryCallback.asAssertingSignal()
      )
    )
    
    viewModel.activeMode
      .asObservable()
      .observe(on: MainScheduler.asyncInstance) // Avoid reentrancy
      .bind(to: titleView.rx.searchMode)
      .disposed(by: disposeBag)
    
    viewModel.originDestination
      .drive(titleView.rx.originDestination)
      .disposed(by: disposeBag)
    
    viewModel.enableRouteButton
      .drive(titleView.rx.enableRoute)
      .disposed(by: disposeBag)

    // Set this before we get sections, to make sure we size all the footers
    // and headers correctly
    tableView.rx.setDelegate(self)
      .disposed(by: disposeBag)
    
    // Show new results from the top
    titleView.rx.searchText
      .distinctUntilChanged()
      .subscribe(onNext: { [weak tableView] _ in
        guard let tableView, tableView.offsetFromTop > 0 else { return }
        tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: false)
      })
      .disposed(by: disposeBag)
    
    // No results when opening this with both locations until editing one
    Driver.combineLatest(viewModel.sections, titleView.rx.isSearching) { $1 ? $0 : [] }
      .drive(tableView.rx.items(dataSource: dataSource))
      .disposed(by: disposeBag)
    
    // Only become first responder once we appeared and after a brief delay,
    // as immediately on `didAppear` doesn't work in testing on iOS 13-15.
    didAppear
      .flatMapLatest { [willDisappear] in
        Observable.just(())
          .delay(.milliseconds(100), scheduler: MainScheduler.instance)
          .take(until: willDisappear)
      }
      .subscribe(onNext: { [weak self] in self?.titleView.didAppear() })
      .disposed(by: disposeBag)

    viewModel.triggerAction
      .asObservable()
      .flatMapLatest { [weak self] action -> Observable<Bool> in
        guard let controller = self?.controller else { return .empty() }
        return action.triggerAdditional(presenter: controller).asObservable()
      }
      .subscribe()
      .disposed(by: disposeBag)
    
    viewModel.next
      .emit(onNext: { [weak self] in self?.handle($0) })
      .disposed(by: disposeBag)
  }
  
  public override func didAppear(animated: Bool) {
    super.didAppear(animated: animated)
    
    TKUIEventCallback.handler(.cardAppeared(self))

    self.didAppear.onNext(())
  }
  
  public override func willDisappear(animated: Bool) {
    super.willDisappear(animated: animated)
    
    self.willDisappear.onNext(())
    titleView.willDisappear()
  }
  
  public override func didMove(to position: TGCardPosition, animated: Bool) {
    super.didMove(to: position, animated: animated)
    
    // The navigation bar positions its buttons while the card is still moving,
    // and can then keep those, which leaves the route button at the very edge
    titleView.navigationBar.setNeedsLayout()
  }
  
  public override var preferredView: UIView? {
    nil // We'll manage this manually, by letting the text fields become first responder
  }
  
  public override var keyCommands: [UIKeyCommand]? {
    var commands = super.keyCommands ?? []
    
    // ⌘+⏎: Route
    commands.append(UIKeyCommand(title: Loc.Route, image: nil, action: #selector(triggerRoute), input: "\r", modifierFlags: [.command]))
    
    return commands
  }
  
  @objc func triggerRoute() {
    routeTriggered.onNext(())
  }
  
  private func handle(_ next: TKUIRoutingQueryInputViewModel.Next) {
    switch next {
    case let .route(origin, destination):
      if let delegate = self.queryDelegate {
        delegate.routingQueryInput(card: self, selectedOrigin: origin, destination: destination)
      } else {
        let routingResultsCard = TKUIRoutingResultsCard(destination: destination, origin: origin)
        controller?.push(routingResultsCard)
      }
    case let .push(card):
      controller?.push(card, animated: true)
    case let .popBack(select, mode, route):
      controller?.pop(animated: !route) {
        self.accessoryCallback.onNext((select, mode))
      }
    }
  }
}

extension TKUIRoutingQueryInputCard: UITableViewDelegate {
  
  public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
  }
  
  // Less space around the sections than by default in the inset-grouped style,
  // as there's little room above the keyboard. The table only uses custom
  // heights if there are also views.
  
  private func usesCompactHeader(in tableView: UITableView, section: Int) -> Bool {
    tableView.style == .insetGrouped
      && tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: section) == nil
  }
  
  public func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
    usesCompactHeader(in: tableView, section: section) ? UIView() : nil
  }
  
  public func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
    guard usesCompactHeader(in: tableView, section: section) else { return UITableView.automaticDimension }
    return section == 0 ? .leastNonzeroMagnitude : 16
  }
  
  public func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
    tableView.style == .insetGrouped ? UIView() : nil
  }
  
  public func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
    tableView.style == .insetGrouped ? .leastNonzeroMagnitude : UITableView.automaticDimension
  }
  
  public func scrollViewDidScroll(_ scrollView: UIScrollView) {
    // Same condition as for when the card shows the scroll edge effect
    titleView.hasContentBeneath = scrollView.offsetFromTop > 0.5
    
    if scrollView.offsetFromTop > 40, !scrollView.isDecelerating {
      // we are actively scrolling a fair bit => disable the keyboard
      _ = titleView.resignFirstResponder()
    }
  }
  
}

