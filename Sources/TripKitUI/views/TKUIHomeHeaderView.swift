//
//  TKUIHomeHeaderView.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 17/2/21.
//  Copyright © 2021 SkedGo Pty Ltd. All rights reserved.
//

import UIKit

import TripKit

class TKUIHomeHeaderView: UIView {
  
  var searchBar: TKUISearchBar!
  var directionsButton: UIButton?
  
  private var directionsWrapper: UIView?
  
  /// Between the header's trailing edge and the search bar's
  private var trailingConstraint: NSLayoutConstraint?
  private var trailingPadding: CGFloat = 0
  
  private let hasGrabHandle: Bool
  private let prompt: String?

  init(hasGrabHandle: Bool, prompt: String? = nil) {
    self.hasGrabHandle = hasGrabHandle
    self.prompt = prompt
    super.init(frame: .zero)
    didInit()
  }
  
  required init?(coder: NSCoder) {
    self.hasGrabHandle = true
    self.prompt = nil
    super.init(coder: coder)
    didInit()
  }
  
  func hideDirectionButton(_ hide: Bool) {
    directionsWrapper?.isHidden = hide
    
    if #available(iOS 26.0, *), hide, searchBar.showsCancelButton {
      // The search bar insets its cancel button from its trailing edge. Make
      // up for that, so the cancel button lines up with the directions button
      // it replaces.
      trailingConstraint?.constant = trailingPadding - Self.searchBarTrailingInset
    } else {
      trailingConstraint?.constant = trailingPadding
    }
  }
  
  /// How far `UISearchBar` insets its content, including its cancel button,
  /// from its trailing edge
  private static let searchBarTrailingInset: CGFloat = 8
  
  /// A round button filled with the app's colour, for before Liquid Glass
  private static func makeFilledButton(image: UIImage?, size: CGFloat) -> UIButton {
    let button = UIButton(type: .custom)
    button.setImage(image, for: .normal)
    button.tintColor = .white
    button.backgroundColor = .tkAppTintColor
    button.layer.cornerRadius = size / 2
    return button
  }

  private func didInit() {
    // The hierarchy
    let searchBar = TKUISearchBar()
    searchBar.translatesAutoresizingMaskIntoConstraints = false
    searchBar.tintColor = .tkAppTintColor
    searchBar.searchBarStyle = .minimal // No background *around* the search bar
    if #available(iOS 26.0, *) {
#if compiler(>=6.2) // Xcode 26 proxy
      searchBar.searchTextField.cornerConfiguration = .corners(radius: .containerConcentric(minimum: 22))
      searchBar.searchTextField.backgroundColor = .tkBackgroundNotClear
#endif
    } else {
      searchBar.barTintColor = .tkBackground
    }
    
    let directionButtonSize: CGFloat
    if #available(iOS 26.0, *) {
      directionButtonSize = 44
    } else {
      directionButtonSize = 32
    }
    let directionsImage = UIImage(systemName: "arrow.triangle.turn.up.right.diamond.fill")
    let directionsButton: UIButton
#if compiler(>=6.2) // Xcode 26 proxy
    if #available(iOS 26.0, *) {
      // Liquid Glass, tinted with the app's colour
      var configuration = UIButton.Configuration.prominentGlass()
      configuration.image = directionsImage
      configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(weight: .semibold)
      directionsButton = UIButton(configuration: configuration)
      directionsButton.tintColor = .tkAppTintColor
    } else {
      directionsButton = Self.makeFilledButton(image: directionsImage, size: directionButtonSize)
    }
#else
    directionsButton = Self.makeFilledButton(image: directionsImage, size: directionButtonSize)
#endif
    directionsButton.translatesAutoresizingMaskIntoConstraints = false
    
    let directionsWrapper = UIView()
    directionsWrapper.backgroundColor = .clear
    directionsWrapper.translatesAutoresizingMaskIntoConstraints = false
    self.directionsWrapper = directionsWrapper
    
    directionsWrapper.addSubview(directionsButton)
    NSLayoutConstraint.activate([
      directionsWrapper.widthAnchor.constraint(equalToConstant: 44),
      directionsButton.widthAnchor.constraint(equalToConstant: directionButtonSize),
      directionsButton.heightAnchor.constraint(equalTo: directionsButton.widthAnchor),
      directionsWrapper.centerYAnchor.constraint(equalTo: directionsButton.centerYAnchor),
      directionsWrapper.centerXAnchor.constraint(equalTo: directionsButton.centerXAnchor),
    ])
    
    let hStack = UIStackView(arrangedSubviews: [searchBar, directionsWrapper])
    hStack.translatesAutoresizingMaskIntoConstraints = false
    hStack.axis = .horizontal
    hStack.spacing = 0

    addSubview(hStack)

    let padding: UIEdgeInsets  // negative spacer on top to minimise gap to grab handle
    if #available(iOS 26.0, *) {
      padding = UIEdgeInsets(top: hasGrabHandle ? -6 : 8, left: 14, bottom: 0, right: 20)
    } else {
      padding = UIEdgeInsets(top: hasGrabHandle ? -10 : 0, left: 6, bottom: 0, right: 10)
    }
    
    let trailing = trailingAnchor.constraint(equalTo: hStack.trailingAnchor, constant: padding.right)
    trailingConstraint = trailing
    trailingPadding = padding.right
    
    if let prompt {
      let label = UILabel()
      label.translatesAutoresizingMaskIntoConstraints = false
      label.font = TKStyleManager.boldCustomFont(forTextStyle: .title2)
      label.text = prompt
      addSubview(label)

      NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding.left + 6),
        trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: padding.left + 6),
        hStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding.left),
        trailing,

        label.topAnchor.constraint(equalTo: topAnchor, constant: 0),
        hStack.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 0),
        bottomAnchor.constraint(equalTo: hStack.bottomAnchor, constant: padding.bottom),
      ])

    } else {
      NSLayoutConstraint.activate([
        hStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding.left),
        hStack.topAnchor.constraint(equalTo: topAnchor, constant: padding.top),
        trailing,
        bottomAnchor.constraint(equalTo: hStack.bottomAnchor, constant: padding.bottom),
      ])
    }
    
    self.searchBar = searchBar
    self.directionsButton = directionsButton
    
    searchBar.tintColor = .tkAppTintColor
    searchBar.barTintColor = .tkBackground
  }
  
}
