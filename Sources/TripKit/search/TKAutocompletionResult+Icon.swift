//
//  TKAutocompletionResult+Icon.swift
//  TripKit
//
//  Created by Adrian Schönig on 17/8/21.
//

import Foundation

extension TKAutocompletionResult {
  
  public enum Icon: Int {
    case calendar
    case city
    case contact
    case currentLocation
    case favorite
    case history
    case pin
  }
  
  /// The image for places, shared, so that views can tell it apart from
  /// other icons, e.g., to show it in red
  public static let pinImage: TKImage = TKStyleManager.image(systemName: "mappin") ?? TKStyleManager.image(named: "icon-search-pin")
  
  public static func image(for type: Icon) -> TKImage {
    if type == .pin {
      return pinImage
    }
    
    // SF Symbols, which take the colour and follow the text size where
    // they're shown; the image assets are for where symbols aren't available
    let (symbol, asset): (String, String) = switch type {
    case .calendar:         ("calendar", "icon-search-calendar")
    case .city:             ("building.2", "icon-search-city")
    case .contact:          ("person", "icon-search-contact")
    case .currentLocation:  ("location.fill", "icon-search-currentlocation")
    case .favorite:         ("star", "icon-search-favourite")
    case .history:          ("clock", "icon-search-history")
    case .pin:              preconditionFailure("Handled above")
    }
    return TKStyleManager.image(systemName: symbol) ?? TKStyleManager.image(named: asset)
  }
  
  /// The image for an accessory button that shows a stop's timetable, the
  /// same clock as on the timetable's time button. An SF Symbol, under its
  /// iOS 18 name or its older one, and the image asset where there are none.
  public static var timetableImage: TKImage {
    TKStyleManager.image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
      ?? TKStyleManager.image(systemName: "clock.arrow.circlepath")
      ?? TKStyleManager.image(named: "icon-search-timetable")
  }
  
}
