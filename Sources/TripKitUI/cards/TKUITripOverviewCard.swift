//
//  TKUITripOverviewCard.swift
//  TripKit
//
//  Created by Adrian Schoenig on 11/4/17.
//  Copyright © 2017 SkedGo Pty Ltd. All rights reserved.
//

import Foundation
import UIKit
import Combine

import RxSwift
import RxCocoa
import TGCardViewController

import TripKit

class TKUITripsPageCard: TGPageCard {
  
  /// Constructs a page card configured for displaying the alternative trips
  /// of a request.
  ///
  /// - Parameter trip: Trip to focus on first
  init(highlighting trip: Trip) {
    // make sure this is the visible trip in our group
    trip.setAsPreferredTrip()
    
    let trips = trip.request.sortedVisibleTrips()
    guard let index = trips.firstIndex(of: trip) else { preconditionFailure() }
    
    let cards = trips.enumerated().map { TKUITripOverviewCard(trip: $1, index: $0) }
    
    super.init(cards: cards, initialPage: index, includeHeader: false)
  }
  
}

public class TKUITripOverviewCard: TKUITableCard {
  
  public enum DefaultActionPriority: Int {
    case book = 20
    case go = 15
    case notify = 10
    case alternatives = 5
  }
  
  public static var config = Configuration.empty
  
  public let initialTrip: Trip
  private let index: Int? // for restoring
  private var zoomToTrip: Bool = false // for restoring

  /// Set this callback to include a "Show routes" button, which then presents the ``TKUIRoutingResultsCard``
  /// and selecting a different trip will trigger this callback.
  ///
  /// Returning `true` will lead to that trip being displayed as usual in *another* ``TKUITripOverviewCard``
  /// that gets pushed, and returning `false` will do nothing, i.e., the callback handles displaying it.
  public var selectedAlternativeTripCallback: ((Trip) -> Bool)? = nil
  
  /// Controls the "Get ready to leave" notifications when monitoring a trip that starts in the future.
  ///
  /// Defaults to `true`, but can be turned off via this setting.
  public var includeTimeToLeaveNotification: Bool = true
  
  fileprivate var viewModel: TKUITripOverviewViewModel!
  private let disposeBag = DisposeBag()
  private var cancellables = Set<AnyCancellable>()
  
  private let alternativesTapped = PublishSubject<IndexPath>()
  let alertsToggled = PublishSubject<Bool>()
  let isVisible = BehaviorSubject<Bool>(value: false)
  
  // The trip being presented may be changing as a result of user actions
  // in the MxM card, e.g., selecting a different departures , therefore,
  // we model it as an observable sequence.
  private let presentedTripPublisher = PublishSubject<Trip>()
  
  private weak var tripTitle: TKUITripTitleView?
  
  lazy var notificationFooterView = TKUINotificationView.newInstance()
  
  var tripMapManager: TKUITripMapManager? { mapManager as? TKUITripMapManager }

  public init(trip: Trip, index: Int? = nil) {
    self.initialTrip = trip
    self.index = index
    
    let tripTitle = TKUITripTitleView.newInstance()
    tripTitle.configure(with: .init(trip, allowFading: false))
    self.tripTitle = tripTitle
    
    let style: UITableView.Style
    if #available(iOS 26.0, *) {
      style = .insetGrouped
    } else {
      style = .plain
    }
    
    let mapManager = TKUITripOverviewCard.config.mapManagerFactory(trip)
    super.init(
      title: .custom(tripTitle, dismissButton: tripTitle.dismissButton),
      style: style,
      mapManager: mapManager
    )

    if let knownMapManager = mapManager as? TKUIMapManager {
      knownMapManager.attributionDisplayer = { [weak self] sources, sender in
        let displayer = TKUIAttributionTableViewController(attributions: sources)
        self?.controller?.present(displayer, inNavigator: true, preferredStyle: .popover, sender: sender)
      }
    }
  }
  
  override public func didBuild(tableView: UITableView, cardView: TGCardView) {
    super.didBuild(tableView: tableView, cardView: cardView)
    
    tableView.register(TKUISegmentStationaryCell.nib, forCellReuseIdentifier: TKUISegmentStationaryCell.reuseIdentifier)
    tableView.register(TKUISegmentStationaryDoubleCell.nib, forCellReuseIdentifier: TKUISegmentStationaryDoubleCell.reuseIdentifier)
    tableView.register(TKUISegmentMovingCell.nib, forCellReuseIdentifier: TKUISegmentMovingCell.reuseIdentifier)
    tableView.register(TKUISegmentAlertCell.nib, forCellReuseIdentifier: TKUISegmentAlertCell.reuseIdentifier)
    tableView.register(TKUISegmentImpossibleCell.nib, forCellReuseIdentifier: TKUISegmentImpossibleCell.reuseIdentifier)

    tableView.dataSource = nil
    let dataSource = RxTableViewSectionedAnimatedDataSource<TKUITripOverviewViewModel.Section>(
      configureCell: { [unowned self] ds, tv, ip, item in
        switch item {
        case .terminal(let item):
          return self.terminalCell(for: item, tableView: tv, indexPath: ip)
        case .stationary(let item):
          if item.endSubtitle != nil {
            return TKUITripOverviewCard.stationaryDoubleCell(for: item, tableView: tv, indexPath: ip)
          } else {
            return stationaryCell(for: item, tableView: tv, indexPath: ip)
          }
        case .moving(let item):
          return self.movingCell(for: item, tableView: tv, indexPath: ip)
        case .alert(let item):
          return self.alertCell(for: item, tableView: tv, indexPath: ip)
        case .impossible(_, let title):
          return self.impossibleCell(text: title, tableView: tv, indexPath: ip)
        }
    })
    
    let presentedTrip = presentedTripPublisher
        .asInfallible(onErrorFallbackTo: .just(initialTrip))
        .startWith(initialTrip)
    
    let mergedSelection = Observable.merge(
        selectedItem(in: tableView, dataSource: dataSource).asObservable(),
        alternativesTapped.map { dataSource[$0] }
      ).asAssertingSignal()
    
    viewModel = TKUITripOverviewViewModel(
      presentedTrip: presentedTrip,
      inputs: TKUITripOverviewViewModel.UIInput(
        selected: mergedSelection,
        alertsEnabled: alertsToggled.asAssertingSignal(),
        isVisible: isVisible.asDriver(onErrorJustReturn: true)
      ),
      includeTimeToLeaveNotification: includeTimeToLeaveNotification
    )

    viewModel.sections
      .drive(tableView.rx.items(dataSource: dataSource))
      .disposed(by: disposeBag)

    bindNotificationSwitch()

    viewModel.refreshMap
      .emit(onNext: { [weak tripMapManager] trip in
        // Important to update the map, too, as template hash codes can change
        // an the map uses those for selection handling
        tripMapManager?.refresh(with: trip)
      })
      .disposed(by: disposeBag)

    viewModel.next
      .emit(onNext: { [weak self] in self?.handle($0) })
      .disposed(by: disposeBag)
    
    viewModel.error
      .emit(onNext: { [weak self] in self?.controller?.show($0) })
      .disposed(by: disposeBag)
    
    // Real-time updates change the times, and can replace the segments
    viewModel.titleModel
      .drive(onNext: { [weak self] in self?.tripTitle?.configure(with: $0) })
      .disposed(by: disposeBag)

    // We wait for the table view to have a width before showing attribution
    // and card actions view, otherwise we'd get AL warnings due to the table
    // view not having the correct size when the card's
    // `didBuild(tableView:cardView)` is called. We don't wait for the card to
    // appear, as trips in a page card are visible while scrolling to them,
    // before they appear. We also rebuild them whenever the card appears.
    
    let hasWidth = tableView.rx.observe(CGRect.self, #keyPath(UIView.bounds))
      .filter { ($0?.width ?? 0) > 0 }
      .take(1)
      .map { _ in true }
    let canShowActionsAndFooter = Observable.merge(hasWidth, isVisible.filter { $0 })
      .asDriver(onErrorJustReturn: true)
    
    canShowActionsAndFooter
      .withLatestFrom(viewModel.actions)
      .drive(onNext: { [weak self] actions in
        self?.showActions(actions.0, trip: actions.1, in: tableView)
      })
      .disposed(by: disposeBag)

    let footerContent = Driver.combineLatest(viewModel.dataSources, viewModel.notificationKinds)
    canShowActionsAndFooter
      .withLatestFrom(footerContent)
      .drive(onNext: { [weak self] dataSources, notificationKinds in
        self?.showFooter(notifications: notificationKinds, dataSources: dataSources, in: tableView)
      })
      .disposed(by: disposeBag)
    
    isVisible
      .filter { $0 }
      .withLatestFrom(viewModel.refreshMap.startWith(initialTrip))
      .withUnretained(self)
      .subscribe(onNext: { owner, trip in
        TKUICustomization.shared.feedbackActiveItemHandler?(trip)
        if let controller = owner.controller {
          TKUIEventCallback.handler(.tripSelected(trip, controller: controller, owner.disposeBag))
        }
      })
      .disposed(by: disposeBag)
  }
  
  public override func didAppear(animated: Bool) {
    super.didAppear(animated: animated)
   
    isVisible.onNext(true)
    
    if zoomToTrip {
      tripMapManager?.showTrip(animated: animated)
      zoomToTrip = false
    } else {
      tripMapManager?.deselectSegment(animated: animated)
    }
    
    // Annotation selection on the trip map manager is used by the mode-by-mode
    // card, but not the overview card; as it doesn't do anything useful, and
    // you can't undo it.
    tripMapManager?.annotationSelectionEnabled = false
    
    TKUIEventCallback.handler(.cardAppeared(self))
  }

  public override func willDisappear(animated: Bool) {
    super.willDisappear(animated: animated)
    isVisible.onNext(false)
  }
  
  public func shows(tripURL: URL, tripID: String?) -> Bool {
    // The trip map manager keeps a reference to the latest trip, so we can show this
    return initialTrip.matches(tripURL: tripURL, tripID: tripID) || tripMapManager?.trip.matches(tripURL: tripURL, tripID: tripID) == true
  }
  
}

// MARK: - Configuring cells

extension TKUITripOverviewCard {
  
  private func terminalCell(for terminal: TKUITripOverviewViewModel.TerminalItem, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentStationaryCell.reuseIdentifier, for: indexPath) as? TKUISegmentStationaryCell else { preconditionFailure() }
    cell.configure(with: terminal, for: self)
    cell.accessibilityTraits = .none // No action on terminals
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }

  private func stationaryCell(for stationary: TKUITripOverviewViewModel.StationaryItem, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentStationaryCell.reuseIdentifier, for: indexPath) as? TKUISegmentStationaryCell else { preconditionFailure() }
    cell.configure(with: stationary, for: self)
    cell.accessibilityTraits = TKUITripOverviewCard.config.presentSegmentHandler != nil ? .button : .none
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }

  private static func stationaryDoubleCell(for stationary: TKUITripOverviewViewModel.StationaryItem, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentStationaryDoubleCell.reuseIdentifier, for: indexPath) as? TKUISegmentStationaryDoubleCell else { preconditionFailure() }
    cell.configure(with: stationary)
    cell.accessibilityTraits = TKUITripOverviewCard.config.presentSegmentHandler != nil ? .button : .none
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }

  private func alertCell(for alertItem: TKUITripOverviewViewModel.AlertItem, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentAlertCell.reuseIdentifier, for: indexPath) as? TKUISegmentAlertCell else { preconditionFailure() }
    cell.configure(with: alertItem)    
    cell.accessibilityTraits = .button // Will show alerts
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }

  private func movingCell(for moving: TKUITripOverviewViewModel.MovingItem, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentMovingCell.reuseIdentifier, for: indexPath) as? TKUISegmentMovingCell else { preconditionFailure() }
    cell.configure(with: moving, for: self)
    cell.accessibilityTraits = TKUITripOverviewCard.config.presentSegmentHandler != nil ? .button : .none
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }

  private func impossibleCell(text: String, tableView: UITableView, indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(withIdentifier: TKUISegmentImpossibleCell.reuseIdentifier, for: indexPath) as? TKUISegmentImpossibleCell else { preconditionFailure() }
    
    cell.titleLabel.text = text
    
    cell.button.rx.tap
      .subscribe(onNext: { [unowned self] _ in self.alternativesTapped.onNext(indexPath) })
      .disposed(by: cell.disposeBag)
    
    if #available(iOS 26.0, *) {
      cell.backgroundColor = .tkBackgroundNotClear
    }
    return cell
  }
  
}

// MARK: - Table Footer: Notifications & Attributions

extension TKUITripOverviewCard {
  
  private func showFooter(notifications: Set<TKAPI.TripNotification.MessageKind>, dataSources: [TKAPI.DataAttribution], in tableView: UITableView) {
    
    let stackView = TKUITableFooterStackView()
    stackView.axis = .vertical
    stackView.isUserInteractionEnabled = true
    stackView.distribution = .equalSpacing

    if TKUINotificationManager.shared.isSubscribed(to: .tripAlerts) {
      let notificationView = self.notificationFooterView
      notificationView.frame.size.width = tableView.frame.width      
      notificationView.updateAvailableKinds(notifications, includeTimeToLeaveNotification: includeTimeToLeaveNotification)
      notificationView.backgroundColor = tableView.backgroundColor
      stackView.addArrangedSubview(notificationView)
    }
    
    if let attributionText = TKUIAttributionView.attribution(for: dataSources, wording: .dataProvidedBy) {
      let label = UILabel()
      label.numberOfLines = 0
      label.attributedText = attributionText
      label.translatesAutoresizingMaskIntoConstraints = false

      let tapper = UITapGestureRecognizer(target: nil, action: nil)
      tapper.rx.event
        .filter { $0.state == .ended }
        .subscribe(onNext: { [weak self] _ in
          self?.presentAttributions(for: dataSources, sender: label)
        })
        .disposed(by: disposeBag)
      label.addGestureRecognizer(tapper)
      label.accessibilityTraits = .button
      label.isUserInteractionEnabled = true
      
      let wrapper = UIView()
      wrapper.addSubview(label)
      NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: wrapper.safeAreaLayoutGuide.leadingAnchor, constant: 16),
        label.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 4),
        wrapper.safeAreaLayoutGuide.trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: 16),
        wrapper.bottomAnchor.constraint(equalTo: label.bottomAnchor, constant: 4)
      ])

      stackView.addArrangedSubview(wrapper)
    }
    
    stackView.frame.size = CGSize(width: tableView.frame.width, height: stackView.fittingHeight(forWidth: tableView.frame.width))
    tableView.tableFooterView = stackView
  }
  
  /// Bound once, as `showFooter` runs whenever the card appears and reuses the
  /// same switch; binding there made one tap toggle alerts several times.
  private func bindNotificationSwitch() {
    let notificationSwitch = notificationFooterView.notificationSwitch!

    // Footer => View Model
    // It's important here to use `controlEvent(.valueChanged)` and not
    // `value` as `value` will fire just from initialisation, and this
    // shouldn't be treated as a user action.
    notificationSwitch.rx.controlEvent(.valueChanged)
      .subscribe(onNext: { [weak self, weak notificationSwitch] in
        guard let self, let notificationSwitch else { return }
        self.alertsToggled.onNext(notificationSwitch.isOn)
      })
      .disposed(by: disposeBag)

    // View Model => Toggle button
    // Update button state to reflect external changes, e.g., when toggled
    // via some other means or when another trip gets monitored instead.
    viewModel.notificationsEnabled
      .drive(onNext: { [weak notificationSwitch] isOn in
        notificationSwitch?.isOn = isOn
      })
      .disposed(by: disposeBag)
    
    // Like the "Alert Me" action, show that a toggle is in progress, and
    // don't take another tap that'd get dropped
    TKUITripMonitorManager.shared.isTogglingAlertPublisher
      .sink { [weak notificationFooterView] in notificationFooterView?.isToggling = $0 }
      .store(in: &cancellables)
  }

  private func presentAttributions(for sources: [TKAPI.DataAttribution], sender: Any?) {
    let attributor = TKUIAttributionTableViewController(attributions: sources)    
    let navigator = UINavigationController(rootViewController: attributor)
    present(navigator, sender: sender)
  }
  
  private func present(_ viewController: UIViewController, sender: Any? = nil) {
    guard let controller = controller else { return }
    if controller.traitCollection.horizontalSizeClass == .regular {
      viewController.modalPresentationStyle = .popover
      let presentation = viewController.popoverPresentationController
      presentation?.sourceView = controller.view
      if let view = sender as? UIView {
        presentation?.sourceView = view
        presentation?.sourceRect = view.bounds
      } else if let barButton = sender as? UIBarButtonItem {
        presentation?.barButtonItem = barButton
      }
    } else {
      viewController.modalPresentationStyle = .currentContext
    }
    controller.present(viewController, animated: true)
  }
  
}

// MARK: - Navigation

extension TKUITripOverviewCard {
  
  private func handle(_ next: TKUITripOverviewViewModel.Next) {
    switch next {
    case .handleSelection(let segment):
      guard let segmentHandler = TKUITripOverviewCard.config.presentSegmentHandler else { return }
      segmentHandler(self, segment)
      
    case .showAlerts(let alerts):
      let alertController = TKUIAlertViewController()
      alertController.alerts = alerts
      controller?.present(alertController, inNavigator: true)

    case .showAlternativeRoutes(let request):
      let card = TKUIRoutingResultsCard(request: request)
      card.onSelection = selectedAlternativeTripCallback
      controller?.push(card)

    case .showAlternative(let trip):
      let card = TKUITripOverviewCard(trip: trip)
      controller?.push(card)
    }
  }
  
}

// MARK: - Mode-by-mode updates

extension TKUITripOverviewCard: TKUITripModeByModeCardDelegate {
  
  public func modeByModeCard(_ card: TKUITripModeByModeCard, updatedTrip trip: Trip) {
    presentedTripPublisher.onNext(trip)
  }
  
}

// MARK: - Trip actions

extension TKUITripOverviewCard {
  
  /// Shows the actions in the title, so that they don't scroll away
  private func showActions(_ actions: [TKUITripOverviewCard.TripAction], trip: Trip, in tableView: UITableView) {
    guard let accessoryStack = tripTitle?.accessoryStack else { return }
    
    accessoryStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    
    if let actionsView = buildActionsView(from: actions, trip: trip, container: accessoryStack) {
      accessoryStack.addArrangedSubview(actionsView)
      // Without a header, a grouped table adds its own space below the actions
      tableView.tableHeaderView = UIView(frame: .init(x: 0, y: 0, width: 100, height: CGFloat.leastNonzeroMagnitude))
    } else {
      tableView.tableHeaderView = nil
    }
  }
  
  private func buildActionsView(from actions: [TKUITripOverviewCard.TripAction], trip: Trip, container: UIView) -> UIView? {
    var mutable = actions
    
    if TKUINotificationManager.shared.isSubscribed(to: .tripAlerts) {
      let publisher = viewModel.notificationsEnabled
        .publisher
        .catch { _ in Just(false) }
        .combineLatest(TKUITripMonitorManager.shared.isTogglingAlertPublisher)
        .map { isOn, isToggling in
          if isOn {
            return TKUICardActionContent(title: Loc.Mute, icon: UIImage(systemName: "bell.slash.fill")?.withRenderingMode(.alwaysTemplate) ?? .iconAlert, style: .destructive, isInProgress: isToggling)
          } else {
            return TKUICardActionContent(title: Loc.AlertMe, icon: UIImage(systemName: "bell.fill")?.withRenderingMode(.alwaysTemplate) ?? .iconAlert, style: .bold, isInProgress: isToggling)
          }
        }
        .eraseToAnyPublisher()
      
      
      mutable.append(TripAction(content: publisher, priority: TKUITripOverviewCard.DefaultActionPriority.notify.rawValue) { (action, card, _, _) in
        let isOn = action.title != Loc.Mute
        (card as? TKUITripOverviewCard)?.alertsToggled.onNext(isOn)
      })
    }
    
    if selectedAlternativeTripCallback != nil {
      mutable.append(TripAction(title: Loc.Alternatives, icon: .iconAlternative, priority: TKUITripOverviewCard.DefaultActionPriority.alternatives.rawValue) { [weak self] (_, _, trip, _) -> Bool in
        trip.request.expandForFavorite = true
        self?.handle(.showAlternativeRoutes(trip.request))
        return false
      })
    }
    
    guard !mutable.isEmpty else { return nil }
    
    let actionsView = TKUICardActionsViewFactory.build(
      actions: mutable,
      card: self, model: trip, container: container,
      padding: .bottom
    )
    actionsView.backgroundColor = .clear
    return actionsView
  }

}

// MARK: -

/// A table footer that keeps its height fitting its content, e.g., when its
/// width or safe area changes and its labels wrap differently
private final class TKUITableFooterStackView: UIStackView {
  
  private var widthConstraint: NSLayoutConstraint?
  
  func fittingHeight(forWidth width: CGFloat) -> CGFloat {
    if let widthConstraint {
      widthConstraint.constant = width
    } else {
      let constraint = widthAnchor.constraint(lessThanOrEqualToConstant: width)
      constraint.isActive = true
      widthConstraint = constraint
    }
    return systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
  }
  
  override func layoutSubviews() {
    super.layoutSubviews()
    
    guard let tableView = superview as? UITableView, tableView.tableFooterView === self else { return }
    let height = fittingHeight(forWidth: bounds.width)
    guard abs(height - bounds.height) > 0.5 else { return }
    frame.size.height = height
    tableView.tableFooterView = self // makes the table pick up the new height
  }
  
}
