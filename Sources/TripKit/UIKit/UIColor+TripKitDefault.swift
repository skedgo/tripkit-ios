//
//  UIColor+TripGoDefault.swift
//  TripKitUI-iOS
//
//  Created by Kuan Lun Huang on 19/9/19.
//  Copyright © 2019 SkedGo Pty Ltd. All rights reserved.
//

#if canImport(UIKit)

import Foundation
import UIKit

extension UIColor {
  
  static let tripgoTintColor: UIColor = {
#if targetEnvironment(macCatalyst)
    // Catalyst prefers the system accent color, which we can get like this
    let dummyButton = UIButton()
    return dummyButton.tintColor
#else
    return UIColor { traits in
      switch traits.userInterfaceStyle {
      case .dark: return #colorLiteral(red: 0, green: 0.8, blue: 0.4, alpha: 1)
      case _: return #colorLiteral(red: 0.003921568627, green: 0.5215686275, blue: 0.2588235294, alpha: 1)
      }
    }
#endif
  }()
  
  
  // MARK: - Buttons
  
  static let tripgoFilledButtonBackground: UIColor = .tkAppTintColor
  static let tripgoFilledButtonTextColor: UIColor  = .white
  static let tripgoEmptyButtonBackground: UIColor  = .tkBackground
  static let tripgoEmptyButtonTextColor: UIColor   = .tkLabelPrimary
  
  // MARK: - Background
  
  // iOS's grouped pair, as content in `.tkBackground` sits on `.tkBackgroundSecondary`,
  // e.g., cells on a card, and is the lighter of the two in dark mode.
  static let tripgoBackground          = UIColor.plain(.secondarySystemGroupedBackground)
  static let tripgoBackgroundSecondary = UIColor.plain(.systemGroupedBackground)
  
  /// The same colour, for every appearance, but as a plain colour. iOS draws
  /// its own background colours differently on the glass of a sheet that's
  /// partly raised, e.g., making them lighter, so cards would look different
  /// at half height than when fully raised.
  private static func plain(_ color: UIColor) -> UIColor {
    UIColor { traits in color.resolvedColor(with: traits) }
  }
  static let tripgoBackgroundTile      = UIColor.tkBackground
  static let tripgoBackgroundBelowTile = UIColor.tkBackgroundSecondary
  static let tripgoBackgroundGrouped   = UIColor.tkBackgroundSecondary
  static let tripgoBarSecondary = UIColor(named: "TKBarSecondary", in: .tripKit, compatibleWith: nil)!
  
  static let tripgoBackgroundSelected = UIColor.systemGray4
  
  // MARK: - Labels
  
  static let tripgoLabelPrimary     = UIColor.label
  static let tripgoLabelSecondary   = UIColor.secondaryLabel
  static let tripgoLabelTertiary    = UIColor.tertiaryLabel
  static let tripgoLabelQuarternary = UIColor.quaternaryLabel
  
  // MARK: - States
    
  static let tripgoStateError   = UIColor(named: "TKStateError", in: .tripKit, compatibleWith: nil)!
  static let tripgoStateWarning = UIColor(named: "TKStateWarning", in: .tripKit, compatibleWith: nil)!
  static let tripgoStateSuccess = UIColor(named: "TKStateSuccess", in: .tripKit, compatibleWith: nil)!
  
  // MARK: - Accessories
  
  static let tripgoSeparator: UIColor = {
    return .separator
  }()
  
  static let tripgoSeparatorSubtle: UIColor = {
    return UIColor { traits in
      switch traits.userInterfaceStyle {
      case .dark:
        return #colorLiteral(red: 0.1000000015, green: 0.1000000015, blue: 0.1000000015, alpha: 1)
      case _:
        return #colorLiteral(red: 0.9053974748, green: 0.9053974748, blue: 0.9053974748, alpha: 1)
      }
    }
  }()
  
  static let tripgoMapOverlay: UIColor = {
    return UIColor { traits in
      switch (traits.userInterfaceStyle, traits.accessibilityContrast) {
      case (.dark, _):
        return #colorLiteral(red: 0, green: 0, blue: 0, alpha: 0.9)
      case (_, _):
        return #colorLiteral(red: 0.2039215686, green: 0.3058823529, blue: 0.4274509804, alpha: 0.5)
      }
    }
  }()
  
  static let tripgoSheetOverlay: UIColor = {
    return UIColor { traits in
      switch (traits.userInterfaceStyle, traits.accessibilityContrast) {
      case (.dark, _):
        return #colorLiteral(red: 0, green: 0, blue: 0, alpha: 0.8)
      case (_, _):
        return #colorLiteral(red: 0.2039215686, green: 0.3058823529, blue: 0.4274509804, alpha: 0.8)
      }
    }
  }()
  
  static let tripgoStatusBarOverlay: UIColor = {
    return UIColor { traits in
      switch (traits.userInterfaceStyle, traits.accessibilityContrast) {
      case (.dark, _):
        return #colorLiteral(red: 0, green: 0, blue: 0, alpha: 0.8)
      case (_, _):
        return #colorLiteral(red: 0.2039215686, green: 0.3058823529, blue: 0.4274509804, alpha: 0.7)
      }
    }
  }()
  
  // MARK: - Neutral
  
  private static let tripgoBlack = UIColor(red: 33/255, green: 42/255, blue: 51/255, alpha: 1)
  
  static let tripgoNeutral  = UIColor(named: "TKNeutral", in: .tripKit, compatibleWith: nil)!
  static let tripgoNeutral1 = UIColor(named: "TKNeutral1", in: .tripKit, compatibleWith: nil)!
  static let tripgoNeutral2 = UIColor(named: "TKNeutral2", in: .tripKit, compatibleWith: nil)!
  static let tripgoNeutral3 = UIColor(named: "TKNeutral3", in: .tripKit, compatibleWith: nil)!
  static let tripgoNeutral4 = UIColor(named: "TKNeutral4", in: .tripKit, compatibleWith: nil)!
  static let tripgoNeutral5 = UIColor(named: "TKNeutral5", in: .tripKit, compatibleWith: nil)!
  
}

#endif
