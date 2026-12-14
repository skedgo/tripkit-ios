//
//  TKServiceTextColorParsingTest.swift
//  TripKitTests
//
//  RM26731 — the backend picks a readable text colour for each service colour,
//  which the apps need to keep to draw the service number on top of it.
//

#if canImport(Testing) && canImport(CoreData)

import Foundation
import CoreData
import Testing

@testable import TripKit

@MainActor
struct TKServiceTextColorParsingTest {
  private static let model = TKTestCase.model

  @Test func departuresKeepServiceTextColor() throws {
    let context = try makeContext()
    let departures = try JSONDecoder().decode(TKAPI.Departures.self, from: dataFromJSON(named: "departures-sorell"))
    let stop = StopLocation.fetchOrInsertStop(stopCode: "AU_TAS_Tasmania-P7172001", inRegion: "AU_TAS_Tasmania", in: context)

    _ = TKDeparturesProvider.addDepartures(departures, to: [stop])

    // Kinetic's 731 has a white badge, which needs dark text
    let service = try #require(Service.fetchExistingService(code: "628265-KI2026-KI_S_Su-Sunday-011", in: context))
    #expect(service.color == TKColor(red: 1, green: 1, blue: 1, alpha: 1))
    #expect(service.textColor == TKColor(red: 0, green: 0, blue: 0, alpha: 1))
  }

  @Test func tripSegmentsKeepServiceTextColor() async throws {
    let context = try makeContext()
    let response = try JSONDecoder().decode(TKAPI.RoutingResponse.self, from: dataFromJSON(named: "routing-pt-darwin"))
    let request = TripRequest.insert(
      from: TKNamedCoordinate(coordinate: .init(latitude: -12.4789, longitude: 130.98686)),
      to: TKNamedCoordinate(coordinate: .init(latitude: -12.5474, longitude: 131.122982)),
      for: nil, timeType: .leaveASAP, into: context
    )
    _ = try await withCheckedThrowingContinuation { continuation in
      TKRoutingParser.add(response, to: request, merge: false) { continuation.resume(with: $0) }
    }

    let service = try #require(Service.fetchExistingService(code: "863966122_H011", in: context))
    #expect(service.textColor == TKColor(red: 1, green: 1, blue: 1, alpha: 1))
  }

}

private extension TKServiceTextColorParsingTest {

  enum SetupError: Error {
    case missingModel
    case missingFixture(String)
  }

  func makeContext() throws -> NSManagedObjectContext {
    guard let model = Self.model else { throw SetupError.missingModel }

    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)

    let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
    return context
  }

  func dataFromJSON(named name: String) throws -> Data {
    let jsonPath = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("Data", isDirectory: true)
      .appendingPathComponent(name)
      .appendingPathExtension("json")

    guard FileManager.default.fileExists(atPath: jsonPath.path) else {
      throw SetupError.missingFixture(jsonPath.path)
    }
    return try Data(contentsOf: jsonPath)
  }

}

#endif
