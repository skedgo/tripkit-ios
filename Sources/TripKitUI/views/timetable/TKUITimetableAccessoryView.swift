//
//  TKUITimetableAccessoryView.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 06.06.18.
//  Copyright © 2018 SkedGo Pty Ltd. All rights reserved.
//

import UIKit

import TripKit

class TKUITimetableAccessoryView: UIView {

  struct Line: Hashable {
    let text: String
    var color: UIColor? = nil
    var textColor: UIColor? = nil
    var faded: Bool = false
  }
  

  @IBOutlet weak var serviceCollectionView: UICollectionView!
  @IBOutlet weak var serviceCollectionLayout: TKUICollectionViewBubbleLayout!
  @IBOutlet weak var serviceCollectionHeightConstraint: NSLayoutConstraint!
  
  /// Constraint between collection view and bottom bar. Should be activated when `customActionStack` is hidden.
  @IBOutlet weak var serviceCollectionToBottomBarConstraint: NSLayoutConstraint!
  
  @IBOutlet weak var customActionView: UIView!
  @IBOutlet weak var customActionViewToBottomBarConstraint: NSLayoutConstraint!
  @IBOutlet weak var serviceCollectionToCustomActionViewConstraint: NSLayoutConstraint!
  
  @IBOutlet weak var bottomBar: UIView!
  @IBOutlet weak var searchBar: UISearchBar!
  @IBOutlet weak var timeButton: UIButton!
    
  var lines: [Line] = [] {
    didSet {
      serviceCollectionView.reloadData()
      
      serviceCollectionView.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: 200) // .infinity or .max lead to crashes or infinite loops in iOS 13 :(
      serviceCollectionView.layoutIfNeeded()
      serviceCollectionHeightConstraint.constant = serviceCollectionLayout.collectionViewContentSize.height
    }
  }
  
  private var sizingCell: TKUIServiceNumberCell!
  
  static func newInstance() -> TKUITimetableAccessoryView {
    guard
      let view = Bundle.tripKitUI.loadNibNamed("TKUITimetableAccessoryView", owner: nil, options: nil)!.first as? TKUITimetableAccessoryView
      else { preconditionFailure() }
    return view
  }
  
  override func awakeFromNib() {
    super.awakeFromNib()
    
    sizingCell = TKUIServiceNumberCell.newInstance()
    serviceCollectionView.register(TKUIServiceNumberCell.nib, forCellWithReuseIdentifier: TKUIServiceNumberCell.reuseIdentifier)
    serviceCollectionView.dataSource = self
    serviceCollectionLayout.delegate = self
    
    // Keep these alive, as the outlets are weak and they get toggled
    customActionConstraints = [customActionViewToBottomBarConstraint, serviceCollectionToCustomActionViewConstraint, serviceCollectionToBottomBarConstraint]
    showCustomActionView(false)

    
    if #available(iOS 26.0, *) {
      searchBar.searchBarStyle = .minimal // No background *around* the search bar
      searchBar.searchTextField.backgroundColor = .tkBackgroundNotClear
#if compiler(>=6.2) // Xcode 26 proxy
      searchBar.searchTextField.cornerConfiguration = .corners(radius: .containerConcentric(minimum: 22))
#endif
      
      // Clear preferred for these
      bottomBar.backgroundColor = .tkBackground
      customActionView.backgroundColor = .tkBackground
      
    } else {
      // Apply default style, removing the search bar's background
      TKStyleManager.style(searchBar, includingBackground: false) { textField in
        textField.backgroundColor = .tkBackground
      }
      
      bottomBar.backgroundColor = .tkBackgroundSecondary
    }
    searchBar.placeholder = Loc.Search

    timeButton.setTitle(nil, for: .normal)
    timeButton.setImage(.iconChevronTimetable, for: .normal)
    timeButton.tintColor = .tkAppTintColor
  }
  
  func setCustomActions(_ actions: [TKUITimetableCard.Action], for model: [TKUIStopAnnotation], card: TKUITimetableCard) {
    customActionView.subviews.forEach { $0.removeFromSuperview() }
    
    guard !actions.isEmpty else {
      showCustomActionView(false)
      return
    }
    
    let actionsView = TKUICardActionsViewFactory.build(actions: actions, card: card, model: model, container: customActionView)
    actionsView.backgroundColor = .tkBackground
    customActionView.addSubview(actionsView)
    
    actionsView.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      actionsView.leadingAnchor.constraint(equalTo: customActionView.leadingAnchor),
      actionsView.topAnchor.constraint(equalTo: customActionView.topAnchor),
      actionsView.trailingAnchor.constraint(equalTo: customActionView.trailingAnchor),
      actionsView.bottomAnchor.constraint(equalTo: customActionView.bottomAnchor)
    ])
    
    // The row collapses if all its actions move to a vertical bar
    let barAware = actionsView as? TKUICardActionsView
    showCustomActionView(!(barAware?.isCollapsed ?? false))
    barAware?.onCollapsedChange = { [weak self] collapsed in
      self?.showCustomActionView(!collapsed)
    }
  }
  
  private var customActionConstraints: [NSLayoutConstraint] = []
  
  private func showCustomActionView(_ show: Bool) {
    customActionView.isHidden = !show
    
    // Deactivate constraints first before activating. Otherwise, AL will
    // complain about unable to satisfy simultaneously.
    if show {
      serviceCollectionToBottomBarConstraint.isActive = false
      serviceCollectionToCustomActionViewConstraint.isActive = true
      customActionViewToBottomBarConstraint.isActive = true
    } else {
      serviceCollectionToCustomActionViewConstraint.isActive = false
      customActionViewToBottomBarConstraint.isActive = false
      serviceCollectionToBottomBarConstraint.isActive = true
    }
  }
  
}

extension TKUITimetableAccessoryView: UICollectionViewDataSource {
  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
    return lines.count
  }
  
  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
    
    let cell = collectionView.dequeueReusableCell(withReuseIdentifier: TKUIServiceNumberCell.reuseIdentifier, for: indexPath) as! TKUIServiceNumberCell
    cell.configure(lines[indexPath.item])
    return cell
  }
}

extension TKUITimetableAccessoryView: TKUICollectionViewBubbleLayoutDelegate {
  
  func collectionView(_ collectionView: UICollectionView, itemSizeAt indexPath: IndexPath) -> CGSize {
    sizingCell.configure(lines[indexPath.item])
    sizingCell.layoutIfNeeded()
    sizingCell.sizeToFit()
    return sizingCell.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
  }
  
}

extension TKUIServiceNumberCell {
  func configure(_ line: TKUITimetableAccessoryView.Line) {
    wrapperView.alpha = line.faded ? 0.2 : 1
    
    numberLabel.text = line.text
    
    if let serviceColor = line.color {
      numberLabel.textColor = serviceColor.badgeTextColor(preferred: line.textColor)
      wrapperView.backgroundColor = serviceColor
    } else {
      numberLabel.textColor = .tkBackgroundNotClear
      wrapperView.backgroundColor = .tkLabelPrimary
    }
  }
}
