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
  
  public static func image(for type: Icon) -> TKImage {
    // SF Symbols, which take the colour and follow the text size where
    // they're shown; the image assets are for where symbols aren't available
    let (symbol, asset): (String, String) = switch type {
    case .calendar:         ("calendar", "icon-search-calendar")
    case .city:             ("building.2", "icon-search-city")
    case .contact:          ("person", "icon-search-contact")
    case .currentLocation:  ("location.fill", "icon-search-currentlocation")
    case .favorite:         ("star", "icon-search-favourite")
    case .history:          ("clock", "icon-search-history")
    case .pin:              ("mappin", "icon-search-pin")
    }
    return TKStyleManager.image(systemName: symbol) ?? TKStyleManager.image(named: asset)
  }
  
  /// The image for an accessory button that shows a stop's timetable. An SF
  /// Symbol on iOS and macOS 26+, and the image asset before.
  public static var timetableImage: TKImage {
    TKStyleManager.image(systemName: "clock.arrow.trianglehead.clockwise.rotate.90.path.dotted")
      ?? TKStyleManager.image(named: "icon-search-timetable")
  }
  
}
