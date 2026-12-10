//
//  LatestAPIModel.swift
//  TripKit
//
//  Created by Adrian Schönig on 11/8/21.
//  Copyright © 2021 SkedGo Pty Ltd. All rights reserved.
//

import Foundation

extension TKAPI {
  
  public struct LatestResponse: Codable, Sendable {
    public let services: [LatestService]
  }
  
  public struct LatestService: Codable, @unchecked Sendable {
    public let code: String

    /// Set when the request supplied a `startStopCode`; identifies which stop `startTime` is for.
    public let startStopCode: String?

    @OptionalISO8601OrSecondsSince1970 public var startTime: Date?

    /// Set when the request supplied an `endStopCode` and the server has an `endTime` for it.
    public let endStopCode: String?

    @OptionalISO8601OrSecondsSince1970 public var endTime: Date?
    
    public let primaryVehicle: Vehicle?
    @DefaultEmptyArray public var alternativeVehicles: [Vehicle]
    @DefaultEmptyArray public var alerts: [Alert]
    
    @DefaultEmptyArray public var stops: [LatestStop]

    private enum CodingKeys: String, CodingKey {
      case code = "serviceTripID"
      case startStopCode
      case startTime
      case endStopCode
      case endTime
      case stops
      case primaryVehicle = "realtimeVehicle"
      case alternativeVehicles = "realtimeVehicleAlternatives"
      case alerts
    }
  }
  
  public struct LatestStop: Codable, @unchecked Sendable {
    public let stopCode: String
    /// Which visit of `stopCode` this is, see `TKAPI.ShapeStop.stopSequence`. Missing from older servers.
    public let stopSequence: String?
    @OptionalISO8601OrSecondsSince1970 public var arrival: Date?
    @OptionalISO8601OrSecondsSince1970 public var departure: Date?
  }
  
}
