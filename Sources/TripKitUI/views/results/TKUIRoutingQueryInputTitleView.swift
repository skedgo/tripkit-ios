//
//  TKUIRoutingQueryInputTitleView.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 23.10.19.
//  Copyright © 2019 SkedGo Pty Ltd. All rights reserved.
//

import UIKit

import RxSwift
import RxCocoa
import TGCardViewController

import TripKit

class TKUIRoutingQueryInputTitleView: UIView {
  
  static func newInstance() -> TKUIRoutingQueryInputTitleView {
    return Bundle.tripKitUI.loadNibNamed("TKUIRoutingQueryInputTitleView", owner: self, options: nil)?.first as! TKUIRoutingQueryInputTitleView
  }
  
  @IBOutlet weak var navigationBar: UINavigationBar!
  
  @IBOutlet weak var cardView: UIView!
  @IBOutlet weak var fromField: UITextField!
  @IBOutlet weak var toField: UITextField!
  @IBOutlet weak var fromButton: UIButton!
  @IBOutlet weak var toButton: UIButton!
  @IBOutlet weak var swapButton: UIButton!

  /// Shown in `fromButton` and `toButton`
  let fromIcon = LocationIconView()
  let toIcon = LocationIconView()

  @IBOutlet weak var buttonLine: UIView!
  @IBOutlet weak var divider: UIView!
  
  /// The card's dismiss button, which isn't shown itself, but stands in for the
  /// navigation bar's cancel button, as cards need a `UIButton` for that.
  let closeButton: UIButton
  
  let cancelItem: UIBarButtonItem
  let routeItem: UIBarButtonItem
  
  /// The location that gets set when picking a search result
  private var activeMode: TKUIRoutingResultsViewModel.SearchMode?
  
  /// The field that has the focus
  private weak var editingField: UITextField?
  
  /// Which of the locations are the user's current location
  private var currentLocation: Set<TKUIRoutingResultsViewModel.SearchMode> = []
  
  /// Whether the user got to search for a location since opening this
  fileprivate let isSearching = BehaviorRelay(value: false)
  
  /// Whether the card appeared, as the fields can't get the focus before
  private var hasAppeared = false
  
  /// Whether the results are scrolled beneath this. iOS then blurs them and
  /// lightens the background, so that the card needs a fill to stand out.
  var hasContentBeneath = false {
    didSet {
      guard #available(iOS 26.0, *), hasContentBeneath != oldValue else { return }
      UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { [self] in
        cardView.backgroundColor = hasContentBeneath ? .quaternarySystemFill : .tkBackgroundNotClear
      }
    }
  }
  
  private var isSwapButtonFlipped = false
  private var isAnimatingSwap: Bool = false
  private var onSwapCompletion: (() -> Void)? = nil
  
  fileprivate let switchMode = PublishSubject<TKUIRoutingResultsViewModel.SearchMode>()
  fileprivate let typed = PublishSubject<String>()
  fileprivate let route = PublishSubject<Void>()
  
  private let disposeBag = DisposeBag()
  
  required init?(coder: NSCoder) {
    let cancelItem = UIBarButtonItem(systemItem: .cancel)
    let closeButton = CloseButton(item: cancelItem)
    cancelItem.primaryAction = UIAction { [weak closeButton] _ in
      closeButton?.sendActions(for: .touchUpInside)
    }
    self.cancelItem = cancelItem
    self.closeButton = closeButton
    self.routeItem = UIBarButtonItem(title: Loc.Route, style: .done, target: nil, action: nil)
    self.routeItem.isHidden = true // until there are both locations
    super.init(coder: coder)
  }
  
  override func awakeFromNib() {
    super.awakeFromNib()
    
    backgroundColor = .tkBackground
    
    configureNavigationBar()
    
    // Matches the groups in the card's table view
    cardView.layer.cornerCurve = .continuous
    if #available(iOS 26.0, *) {
      cardView.backgroundColor = .tkBackgroundNotClear
      cardView.layer.cornerRadius = 26
    } else {
      cardView.backgroundColor = .tkBackgroundSecondary
      cardView.layer.cornerRadius = 10
    }
    
    func style(_ textField: UITextField, label: String) {
      textField.placeholder = label
      textField.accessibilityLabel = label
      textField.accessibilityTraits.insert(.searchField)
      textField.tintColor = .tkLabelPrimary
      textField.textColor = .tkLabelPrimary
      textField.delegate = self
      // Truncate long names, rather than shrinking them or widening the card
      textField.adjustsFontSizeToFitWidth = false
      textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      textField.addAction(UIAction { [weak self] action in
        guard let textField = action.sender as? UITextField else { return }
        // This publishes the search mode again because it's possible that
        // the text change was initiated from a field that does not match the
        // current search mode, see: https://redmine.buzzhives.com/issues/12017.
        self?.publishText(of: textField)
      }, for: .editingChanged)
    }
    
    style(fromField, label: Loc.StartLocation)
    style(toField, label: Loc.EndLocation)
    updateFonts()
    
    for (button, icon) in [(fromButton, fromIcon), (toButton, toIcon)] {
      guard let button else { continue }
      button.backgroundColor = .clear
      icon.frame = button.bounds
      icon.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      button.addSubview(icon)
    }
    updateLocationStyles()
    // Using `.separator` directly gets a lot darker on the card's fill, see
    // `hasContentBeneath`
    let separatorColor = UIColor { UIColor.separator.resolvedColor(with: $0) }
    buttonLine.backgroundColor = separatorColor
    divider.backgroundColor = separatorColor
    var swapConfiguration = UIButton.Configuration.plain()
    swapConfiguration.image = UIImage(systemName: "arrow.up.arrow.down")
    swapConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .body, scale: .small)
      .applying(UIImage.SymbolConfiguration(weight: .bold))
    swapConfiguration.baseForegroundColor = .tkLabelPrimary
    swapConfiguration.contentInsets = .zero
    // A circle that the divider runs up to, and that's smaller than the tappable area
    swapConfiguration.cornerStyle = .capsule
    swapConfiguration.background.backgroundInsets = .init(top: 4, leading: 4, bottom: 4, trailing: 4)
    swapConfiguration.background.strokeColor = separatorColor
    swapConfiguration.background.strokeWidth = 1
    swapButton.configuration = swapConfiguration
    swapButton.maximumContentSizeCategory = .extraExtraExtraLarge // to fit the circle
    
    swapButton.addTarget(self, action: #selector(animateSwap), for: .touchUpInside)
    
    fromButton.rx.tap
      .subscribe(onNext: { [weak self] _ in self?.fromField.becomeFirstResponder() })
      .disposed(by: disposeBag)

    toButton.rx.tap
      .subscribe(onNext: { [weak self] _ in self?.toField.becomeFirstResponder() })
      .disposed(by: disposeBag)
    
    accessibilityElements = [
      navigationBar, fromField, swapButton, toField
    ].compactMap { $0 }
  }
  
  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    
    if traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory {
      updateFonts()
    }
  }
  
  /// Our custom fonts don't adjust to the content size category by themselves
  private func updateFonts() {
    for textField in [fromField, toField] {
      textField?.font = TKStyleManager.mediumCustomFont(forTextStyle: .body)
    }
  }
  
  private func configureNavigationBar() {
    // The card provides the background
    let appearance = UINavigationBarAppearance()
    appearance.configureWithTransparentBackground()
    navigationBar.standardAppearance = appearance
    navigationBar.scrollEdgeAppearance = appearance
    
    if #available(iOS 26.0, *) {
#if compiler(>=6.2) // Xcode 26 proxy
      routeItem.style = .prominent
#endif
      routeItem.tintColor = .tkAppTintColor
    } else {
      navigationBar.tintColor = .tkAppTintColor
    }
    
    let item = UINavigationItem(title: Loc.ChangeRoute)
    item.leftBarButtonItem = cancelItem
    item.rightBarButtonItem = routeItem
    navigationBar.setItems([item], animated: false)
  }
  
  func setRouteEnabled(_ enabled: Bool) {
    let update = { [self] in
      routeItem.isEnabled = enabled
      routeItem.isHidden = !enabled // only needed when there are both locations
      navigationBar.layoutIfNeeded()
    }
    
    if hasAppeared {
      update()
    } else {
      UIView.performWithoutAnimation(update) // as the card is still moving
    }
  }
  
  /// Lines up the location fields with the groups in the provided table view
  func alignCard(with tableView: UITableView) {
    // The card keeps its title and table view in separate containers
    guard sequence(first: tableView as UIView, next: \.superview).contains(where: isDescendant(of:)) else { return }
    NSLayoutConstraint.activate([
      cardView.leadingAnchor.constraint(equalTo: tableView.layoutMarginsGuide.leadingAnchor),
      cardView.trailingAnchor.constraint(equalTo: tableView.layoutMarginsGuide.trailingAnchor),
    ])
  }
  
  /// - Parameter currentLocation: Which of the locations are the user's current
  ///     location, which are then highlighted
  func setText(origin: String, destination: String, currentLocation: Set<TKUIRoutingResultsViewModel.SearchMode> = []) {
    let update = { [unowned self] in
      self.fromField.text = origin
      self.toField.text = destination
      self.currentLocation = currentLocation
      self.updateLocationStyles()
    }
    
    if isAnimatingSwap {
      onSwapCompletion = update
    } else {
      update()
    }
  }
  
  private func updateLocationStyles() {
    func style(_ icon: LocationIconView, _ textField: UITextField, mode: TKUIRoutingResultsViewModel.SearchMode) {
      let isCurrent = currentLocation.contains(mode)
      icon.content = .init(
        symbol: editingField == textField ? "magnifyingglass" : isCurrent ? "location.fill" : "circle",
        color: isCurrent || activeMode == mode ? .tkAppTintColor : .tkLabelSecondary
      )
      textField.textColor = isCurrent ? .tkAppTintColor : .tkLabelPrimary
    }
    
    style(fromIcon, fromField, mode: .origin)
    style(toIcon, toField, mode: .destination)
  }
  
  // MARK: Searching
  
  /// Call this when the card appears, which is also when coming back from the
  /// details of a search result
  func didAppear() {
    hasAppeared = true
    fromIcon.animatesReplacement = true
    toIcon.animatesReplacement = true
    focusOnActiveField()
  }
  
  /// Call this before the card moves away, as that also ends editing
  func willDisappear() {
    hasAppeared = false
    fromIcon.animatesReplacement = false
    toIcon.animatesReplacement = false
  }
  
  func setActiveMode(_ mode: TKUIRoutingResultsViewModel.SearchMode?) {
    activeMode = mode
    updateLocationStyles()
    
    guard hasAppeared else { return }
    if mode != nil {
      focusOnActiveField()
    } else {
      UIAccessibility.post(notification: .layoutChanged, argument: routeButtonInBar ?? navigationBar)
    }
  }
  
  /// The field to start editing automatically. None, if there are already both
  /// locations when opening this, as the user might want to change either.
  var fieldToFocusOn: UITextField? {
    let isMissingLocation = [fromField, toField].contains { $0?.text?.isEmpty != false }
    guard isMissingLocation || isSearching.value else { return nil }
    switch activeMode {
    case .origin: return fromField
    case .destination: return toField
    case nil: return nil
    }
  }
  
  private func focusOnActiveField() {
    guard let textField = fieldToFocusOn, !textField.isFirstResponder else { return }
    
    textField.becomeFirstResponder()
    textField.selectedTextRange = textField.textRange(from: textField.beginningOfDocument, to: textField.endOfDocument)
    
    // A bit of a hacky way to make sure that VoiceOver follows the first
    // responder, which is preferred behaviour as otherwise it might stay
    // on the owner's list of locations (which likely just changed, too).
    // See https://redmine.buzzhives.com/issues/16010
    UIAccessibility.post(notification: .layoutChanged, argument: textField)
  }
  
  /// The view that the navigation bar uses for `routeItem`, for VoiceOver
  private var routeButtonInBar: UIView? {
    func find(in view: UIView) -> UIView? {
      if view is UIControl, view.accessibilityLabel == routeItem.title { return view }
      return view.subviews.lazy.compactMap(find).first
    }
    return find(in: navigationBar)
  }

  override func resignFirstResponder() -> Bool {
    if fromField.isFirstResponder {
      return fromField.resignFirstResponder()
    } else if toField.isFirstResponder {
      return toField.resignFirstResponder()
    } else {
      return super.resignFirstResponder()
    }
  }
  
}

// MARK: - Location icon

extension TKUIRoutingQueryInputTitleView {
  
  /// An SF Symbol that animates when it's replaced by another one
  class LocationIconView: UIImageView {
    struct Content: Equatable {
      var symbol: String
      var color: UIColor
    }
    
    /// Only set this while the card is in place. While the card is moving, iOS
    /// can draw the animated symbol outside of it.
    var animatesReplacement = false {
      didSet {
        guard oldValue, !animatesReplacement else { return }
        image = UIImage(systemName: content.symbol) // ends any ongoing animation
      }
    }
    
    var content = Content(symbol: "circle", color: .tkLabelSecondary) {
      didSet { update(from: oldValue) }
    }
    
    init() {
      super.init(image: UIImage(systemName: content.symbol))
      tintColor = content.color
      contentMode = .center
      preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body, scale: .small)
        .applying(UIImage.SymbolConfiguration(weight: .bold))
      maximumContentSizeCategory = .extraExtraExtraLarge // to fit next to the line
    }
    
    required init?(coder: NSCoder) {
      fatalError("init(coder:) has not been implemented")
    }
    
    private func update(from previous: Content) {
      tintColor = content.color
      
      guard content.symbol != previous.symbol, let symbol = UIImage(systemName: content.symbol) else { return }
      if #available(iOS 17.0, *), animatesReplacement, !UIAccessibility.isReduceMotionEnabled {
        setSymbolImage(symbol, contentTransition: .replace, options: .speed(2))
      } else {
        image = symbol
      }
    }
  }
  
}

// MARK: - Close button

extension TKUIRoutingQueryInputTitleView {
  
  /// Passes on to the bar button item how the card shows its dismiss button. It
  /// hides it if there's no card to go back to, and makes it transparent when
  /// showing its own close button in a vertical bar.
  private class CloseButton: UIButton {
    private let item: UIBarButtonItem
    
    init(item: UIBarButtonItem) {
      self.item = item
      super.init(frame: .zero)
    }
    
    required init?(coder: NSCoder) {
      fatalError("init(coder:) has not been implemented")
    }
    
    override var isHidden: Bool {
      didSet { updateItem() }
    }
    
    override var alpha: CGFloat {
      didSet { updateItem() }
    }
    
    override var isSpringLoaded: Bool {
      didSet { item.isSpringLoaded = isSpringLoaded }
    }
    
    private func updateItem() {
      item.isHidden = isHidden || alpha == 0
    }
  }
  
}

// MARK: - UITextFieldDelegate

extension TKUIRoutingQueryInputTitleView: UITextFieldDelegate {
  
  func textFieldDidBeginEditing(_ textField: UITextField) {
    editingField = textField
    updateLocationStyles()
    
    // Before editing begins, we publish the current search text so that
    // the autocompletion shows immediate results if available.
    publishText(of: textField)
    isSearching.accept(true)
  }
  
  func textFieldDidEndEditing(_ textField: UITextField) {
    guard editingField == textField else { return }
    editingField = nil
    updateLocationStyles()
  }
  
  private func publishText(of textField: UITextField) {
    switchMode.onNext(textField == fromField ? .origin : .destination)
    typed.onNext(textField.text ?? "")
  }
  
  func textFieldShouldReturn(_ textField: UITextField) -> Bool {
    route.onNext(())
    textField.resignFirstResponder()
    return false
  }
  
}

// MARK: - Animations

extension TKUIRoutingQueryInputTitleView {
  
  @objc
  func animateSwap() {
    flipSwapButton()
    swapFields()
  }
  
  /// Flips the button over in 3D, by half a turn each time, so that the arrows
  /// end up the other way around
  private func flipSwapButton() {
    guard !UIAccessibility.isReduceMotionEnabled else { return }
    
    isSwapButtonFlipped.toggle()
    var transform = CATransform3DIdentity
    transform.m34 = -1 / 200 // perspective
    swapButton.layer.transform = CATransform3DRotate(transform, isSwapButtonFlipped ? .pi : 0, 1, 0, 0)
    
    // Additive, so that it stays smooth when tapping again while it's moving
    let flip = CASpringAnimation(keyPath: "transform.rotation.x")
    flip.isAdditive = true
    flip.fromValue = -CGFloat.pi
    flip.toValue = 0
    flip.stiffness = 250
    flip.damping = 26
    flip.duration = flip.settlingDuration
    swapButton.layer.add(flip, forKey: nil)
  }
  
  func swapFields() {
    let fromFrame = fromField.frame
    let toFrame = toField.frame
    
    isAnimatingSwap = true
    
    UIView.animate(
      withDuration: 0.25, delay: 0, options: [.curveEaseInOut],
      animations: {
        self.fromField.frame = toFrame
        self.toField.frame = fromFrame

      }, completion: { _ in
        self.fromField.frame = fromFrame
        self.toField.frame = toFrame
        
        self.isAnimatingSwap = false
        self.onSwapCompletion?()
      }
    )
  }
}

// MARK: - Rx interface

extension Reactive where Base == TKUIRoutingQueryInputTitleView {
  var originDestination: Binder<(origin: String, destination: String, currentLocation: Set<TKUIRoutingResultsViewModel.SearchMode>)> {
    return Binder(self.base) { view, od in
      view.setText(origin: od.origin, destination: od.destination, currentLocation: od.currentLocation)
    }
  }

  var searchMode: Binder<TKUIRoutingResultsViewModel.SearchMode?> {
    return Binder(self.base) { view, mode in
      view.setActiveMode(mode)
    }
  }
  
  var isSearching: Driver<Bool> {
    base.isSearching.asDriver().distinctUntilChanged()
  }
  
  var enableRoute: Binder<Bool> {
    return Binder(self.base) { view, enabled in
      view.setRouteEnabled(enabled)
    }
  }
  
  var searchText: Observable<String> {
    base.typed.asObservable()
  }
  
  var selectedSearchMode: Signal<TKUIRoutingResultsViewModel.SearchMode> {
    base.switchMode.asAssertingSignal()
  }
  
  var route: Signal<Void> {
    return Signal.merge(
      base.routeItem.rx.tap.asSignal(),
      base.route.asAssertingSignal()
    )
  }
}
