//
//  AppDelegate.swift
//  TripKitUIExample
//
//  Created by Adrian Schönig on 29.05.19.
//  Copyright © 2019 SkedGo Pty Ltd. All rights reserved.
//

import UIKit

import TripKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

  func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    TripKit.apiKey = Self.apiKey
    TripKit.prepareForNewSession()
    
    return true
  }

  private static var apiKey: String {
    if let key = ProcessInfo.processInfo.environment["TRIPGO_API_KEY"], !key.isEmpty {
      return key
    }
#if DEBUG
    // Lets UI work run without a key. Calls to the TripGo API fail, but
    // Apple's geocoder still fills the home card's search results.
    print("TRIPGO_API_KEY isn't set, so TripGo API requests will fail.")
    return "dummy"
#else
    preconditionFailure("Either add your TripGo API Key as an environment variable named `TRIPGO_API_KEY` or add it here, replacing this line.")
#endif
  }

  }
