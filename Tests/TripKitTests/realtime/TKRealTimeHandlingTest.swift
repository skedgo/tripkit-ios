#if canImport(Testing) && canImport(CoreData)

import Foundation
import CoreData
import Testing

@testable import TripKit

struct TKRealTimeHandlingTest {
  private static let model = TKTestCase.model
  
  @Test func capableWithoutRealtimeDisplaysScheduled() throws {
    let context = try makeContext()
    let visit = makeVisit(
      in: context,
      stopCode: "STOP-1",
      serviceCode: "SERVICE-1",
      departure: Date().addingTimeInterval(300)
    )
    visit.service.isRealTimeCapable = true
    visit.service.isRealTime = false
    visit.service.isCanceled = false
    
    #expect(visit.realTimeStatus == .notAvailable)
    #expect(visit.realTimeInformation(withOriginalTime: false) == Loc.Scheduled)
    #expect(visit.realTimeInformation(withOriginalTime: false) != Loc.NoRealTimeAvailable)
  }
  
  @Test func latestParametersIncludeRealtimeCapableVisitOutsideLocalWindow() throws {
    let context = try makeContext()
    let departure = Date().addingTimeInterval(2 * 60 * 60)
    let visit = makeVisit(
      in: context,
      stopCode: "STOP-2",
      serviceCode: "SERVICE-2",
      departure: departure
    )
    visit.service.isRealTimeCapable = true
    visit.service.isRealTime = false
    
    // This visit is more than 45 minutes away, so old filtering excluded it.
    #expect(visit.service.wantsRealTimeUpdates == false)
    
    let latest = TKRealTimeFetcher.latestParameters(for: visit)
    #expect(latest != nil)
    #expect(latest?.parameters["serviceTripID"] as? String == "SERVICE-2")
    #expect(latest?.parameters["startStopCode"] as? String == "STOP-2")
    #expect(latest?.parameters["startTime"] as? TimeInterval == departure.timeIntervalSince1970)
  }
  

  /// Captured from api.tripgo.com on 2026-09-10: `latest.json` for one L3 light-rail service at
  /// Town Hall. Because the request carried a `startStopCode`, the server answers with a top-level
  /// `startTime` and *no* `stops` — `LatestLocationServlet` populates one or the other, never both.
  @MainActor @Test func visitRefreshAppliesRealTimeDeparture() throws {
    let context = try makeContext()
    let scheduled = Date(timeIntervalSince1970: 1_789_018_870)
    let visit = makeVisit(
      in: context,
      stopCode: "2000459",
      serviceCode: "47197-10470:1000",
      departure: scheduled
    )
    visit.service.isRealTimeCapable = true
    visit.service.isRealTime = false

    let response = try latestResponse(named: "latest-startStopCode")
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: [visit]), from: response)

    #expect(visit.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(visit.service.isRealTime == true)
  }

  /// One service can be visible at several stops in the same refresh. The server then returns one
  /// entry per stop, all sharing a `serviceTripID` but each with its own `startStopCode` and
  /// `startTime`, so entries have to be matched on the stop and not just the service.
  @MainActor @Test func visitRefreshMatchesEachStopOfTheSameService() throws {
    let context = try makeContext()
    let first = makeVisit(in: context, stopCode: "2000459", serviceCode: "47197-10470:1000",
                          departure: Date(timeIntervalSince1970: 1_789_018_870))
    let second = makeVisit(in: context, stopCode: "2000457", serviceCode: "47197-10470:1000",
                           departure: Date(timeIntervalSince1970: 1_789_018_990))
    second.service = first.service
    first.service.isRealTimeCapable = true

    let response = try latestResponse(named: "latest-startStopCode-sharedService")
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: [first, second]), from: response)

    #expect(first.departure == Date(timeIntervalSince1970: 1_789_019_107))
    #expect(second.departure == Date(timeIntervalSince1970: 1_789_019_222))
  }

  /// Captured from beta on 2026-12-09 (RM26709): Darwin route 11 runs as the same trip ID at 16:23 every
  /// day, so departures for stop 164 list today's and tomorrow's run under one `Service`. Both are
  /// requested, but the server only answers today's, which is within its real-time window. Applying
  /// that to tomorrow's run too showed it as 1436 minutes early.
  @MainActor @Test func visitRefreshLeavesTheSameTripOnOtherDaysAlone() throws {
    let context = try makeContext()
    let today = makeVisit(in: context, stopCode: "164", serviceCode: "863881122_B050",
                          departure: Date(timeIntervalSince1970: 1_796_799_180))
    let tomorrow = makeVisit(in: context, stopCode: "164", serviceCode: "863881122_B050",
                             departure: Date(timeIntervalSince1970: 1_796_885_580))
    tomorrow.stop = today.stop
    tomorrow.service = today.service
    today.service.isRealTimeCapable = true

    let response = try latestResponse(named: "latest-startStopCode-dailyTrip")
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: [today, tomorrow]), from: response)

    #expect(today.departure == Date(timeIntervalSince1970: 1_796_799_456))
    #expect(tomorrow.departure == Date(timeIntervalSince1970: 1_796_885_580))
  }

  /// Different destination pairs can represent the same departure. Match each reply to its
  /// destination before choosing the run.
  @MainActor @Test func dlsRefreshMatchesEachDestinationOfTheSameRun() throws {
    let context = try makeContext()
    let scheduled = Date(timeIntervalSince1970: 1_789_018_870)
    let (first, second, tomorrowFirst, tomorrowSecond) = makeTwoDestinationsOverTwoDays(in: context, scheduled: scheduled)

    let response = try latestResponse(json: """
      {
        "services": [
          {
            "serviceTripID": "47197-10470:1000",
            "startStopCode": "2000459",
            "startTime": 1789019118,
            "endStopCode": "2000450",
            "endTime": 1789019657
          },
          {
            "serviceTripID": "47197-10470:1000",
            "startStopCode": "2000459",
            "startTime": 1789019118,
            "endStopCode": "2000460",
            "endTime": 1789019957
          }
        ]
      }
      """)
    let entries: Set<DLSEntry> = [first, second, tomorrowFirst, tomorrowSecond]
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: entries), from: response)

    #expect(first.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(first.arrival == Date(timeIntervalSince1970: 1_789_019_657))
    #expect(second.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(second.arrival == Date(timeIntervalSince1970: 1_789_019_957))
    #expect(tomorrowFirst.departure == scheduled.addingTimeInterval(86400))
    #expect(tomorrowFirst.arrival == scheduled.addingTimeInterval(87000))
    #expect(tomorrowSecond.departure == scheduled.addingTimeInterval(86400))
    #expect(tomorrowSecond.arrival == scheduled.addingTimeInterval(87300))
  }

  /// Without an arrival, the server leaves out `endStopCode` too, so the reply can't be matched to a
  /// destination. It then applies to every entry of the run it answers, keeping each one's duration.
  @MainActor @Test func dlsRefreshWithoutDestinationUpdatesEveryEntryOfTheRun() throws {
    let context = try makeContext()
    let scheduled = Date(timeIntervalSince1970: 1_789_018_870)
    let (first, second, tomorrowFirst, tomorrowSecond) = makeTwoDestinationsOverTwoDays(in: context, scheduled: scheduled)

    let response = try latestResponse(json: """
      {
        "services": [
          {
            "serviceTripID": "47197-10470:1000",
            "startStopCode": "2000459",
            "startTime": 1789019118
          }
        ]
      }
      """)
    let entries: Set<DLSEntry> = [first, second, tomorrowFirst, tomorrowSecond]
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: entries), from: response)

    #expect(first.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(first.arrival == Date(timeIntervalSince1970: 1_789_019_118 + 600))
    #expect(second.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(second.arrival == Date(timeIntervalSince1970: 1_789_019_118 + 900))
    #expect(tomorrowFirst.departure == scheduled.addingTimeInterval(86400))
    #expect(tomorrowSecond.departure == scheduled.addingTimeInterval(86400))
  }

  /// The timetable for a stop pair is fed by an `NSFetchedResultsController` over `DLSEntry`
  /// (`NSManagedObjectContext.rx.fetchObjects`), which re-emits whenever a fetched entry's attributes
  /// change. Uses the captured Town Hall → terminus response: a DLS refresh has to reach that consumer.
  @MainActor @Test func dlsRefreshReachesFetchedResultsConsumers() throws {
    let context = try makeContext()
    let entry = makeDLSEntry(
      in: context,
      stopCode: "2000459",
      endStopCode: "2000450",
      serviceCode: "47197-10470:1000",
      departure: Date(timeIntervalSince1970: 1_789_018_870),
      arrival: Date(timeIntervalSince1970: 1_789_019_400)
    )
    entry.service.isRealTimeCapable = true
    try context.save()

    let request: NSFetchRequest<DLSEntry> = DLSEntry.fetchRequest()
    request.sortDescriptors = StopVisits.defaultSortDescriptors
    let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context, sectionNameKeyPath: nil, cacheName: nil)
    let spy = ContentChangeSpy()
    controller.delegate = spy
    try controller.performFetch()

    let entries: Set<DLSEntry> = [entry]
    TKRealTimeFetcher.update(updateables: TKRealTimeFetcher.updateables(for: entries), from: try latestResponse(named: "latest-startStopCode"))
    context.processPendingChanges()

    #expect(entry.departure == Date(timeIntervalSince1970: 1_789_019_118))
    #expect(entry.arrival == Date(timeIntervalSince1970: 1_789_019_657))
    #expect(entry.service.isRealTime == true)
    #expect(spy.changes == 1)
  }

  /// RM26214: Darwin route 24 leaves "Trower Rd after Linton St" (046) and 9 Scaturchio St (047) at
  /// the start of its run and stops at both again near its end. Captured from the beta server on
  /// 2026-12-09, while bus 175 was on the loop back: `service.json` for the run, then a whole-service
  /// `latest.json` with predictions for its last four stops. Matching those by stop code moved the
  /// first visits to the second visits' times.
  @MainActor @Test func serviceRefreshMatchesRepeatedStopsBySequence() throws {
    let context = try makeContext()
    let service = NSEntityDescription.insertNewObject(forEntityName: "Service", into: context) as! Service
    service.code = "863918122_B033"
    service.isRealTimeCapable = true

    let serviceResponse = try decode(TKAPI.ServiceResponse.self, named: "service-darwin-loop-stopSequence")
    #expect(TKBuzzInfoProvider.addContent(from: serviceResponse, to: service))
    #expect(service.sortedVisits.count == 19)

    // Built by hand, as `updateables(for:)` skips services that ended a while ago, like this fixture's
    var updateables = TKRealTimeFetcher.Updateables()
    updateables.add(["serviceTripID": service.code], for: service, updating: .service(service))
    let response = try latestResponse(named: "latest-darwin-loop-stopSequence")
    TKRealTimeFetcher.update(updateables: updateables, from: response)

    let visits = service.sortedVisits
    #expect(visits.map(\.stop.stopCode) == ["046", "047", "023", "024", "025", "643", "644", "841", "844", "655", "980", "979", "843", "421", "143", "144", "046", "047", "900"])

    // The start of the run keeps its timetable, as the bus is long past it
    #expect(visits[0].departure == Date(timeIntervalSince1970: 1_796_795_220))
    #expect(visits[1].departure == Date(timeIntervalSince1970: 1_796_795_280))
    #expect(visits[6].departure == Date(timeIntervalSince1970: 1_796_795_940))

    // The loop back gets the predictions
    #expect(visits[16].arrival == Date(timeIntervalSince1970: 1_796_796_751))
    #expect(visits[16].departure == Date(timeIntervalSince1970: 1_796_796_769))
    #expect(visits[17].departure == Date(timeIntervalSince1970: 1_796_796_817))
    #expect(visits[18].arrival == Date(timeIntervalSince1970: 1_796_796_857))
  }

  /// The server projects delays onto stops it has no prediction for, so stops it leaves out keep what they had.
  @MainActor @Test func serviceRefreshOnlyMovesPredictedStops() throws {
    let context = try makeContext()
    let service = NSEntityDescription.insertNewObject(forEntityName: "Service", into: context) as! Service
    service.code = "47197-10388:1000"

    let serviceResponse = try decode(TKAPI.ServiceResponse.self, named: "service-sydney-lightrail-realTimeStops")
    #expect(TKBuzzInfoProvider.addContent(from: serviceResponse, to: service))

    var updateables = TKRealTimeFetcher.Updateables()
    updateables.add(["serviceTripID": service.code], for: service, updating: .service(service))
    let response = try latestResponse(json: """
      {
        "services": [
          {
            "serviceTripID": "47197-10388:1000",
            "stops": [
              { "stopCode": "2021102", "stopSequence": "5", "arrival": 1796870568, "departure": 1796870613 }
            ]
          }
        ]
      }
      """)
    TKRealTimeFetcher.update(updateables: updateables, from: response)

    let visits = service.sortedVisits
    #expect(visits[4].stop.stopCode == "2021102")
    #expect(visits[4].arrival == Date(timeIntervalSince1970: 1_796_870_568))
    #expect(visits[4].departure == Date(timeIntervalSince1970: 1_796_870_613))

    // Before and after it, the real-time from `service.json` stays
    #expect(visits[3].departure == Date(timeIntervalSince1970: 1_796_870_236))
    #expect(visits[5].arrival == Date(timeIntervalSince1970: 1_796_870_775))
    #expect(visits[5].departure == Date(timeIntervalSince1970: 1_796_870_785))
    #expect(visits[13].arrival == Date(timeIntervalSince1970: 1_796_872_042))
  }

  /// 2026-12-10, light rail L2 running about four minutes late: `service.json` has each stop's real-time
  /// next to its timetabled `arrival` and `departure` (RM26721). Without those, every stop of a real-time
  /// service read as on time until the first `latest.json` came back.
  @MainActor @Test func serviceDetailsApplyRealTimeStopTimes() throws {
    let context = try makeContext()
    let service = NSEntityDescription.insertNewObject(forEntityName: "Service", into: context) as! Service
    service.code = "47197-10388:1000"

    let serviceResponse = try decode(TKAPI.ServiceResponse.self, named: "service-sydney-lightrail-realTimeStops")
    #expect(TKBuzzInfoProvider.addContent(from: serviceResponse, to: service))

    let visits = service.sortedVisits
    #expect(visits.count == 14)

    // Central Chalmers Street: timetabled to leave at 13:25:55, expected at 13:30:05
    let central = visits[6]
    let timetabled = Date(timeIntervalSince1970: 1_796_870_755)
    #expect(central.stop.stopCode == "2000448")
    #expect(central.arrival == Date(timeIntervalSince1970: 1_796_870_960))
    #expect(central.departure == Date(timeIntervalSince1970: 1_796_871_005))
    #expect(central.originalTime == timetabled)
    #expect(central.realTimeStatus == .late(minutes: 5, after: timetabled))

    // The last stop only has an arrival
    #expect(visits[13].arrival == Date(timeIntervalSince1970: 1_796_872_042))
    #expect(visits[13].originalTime == Date(timeIntervalSince1970: 1_796_871_660))
  }

  @Test func latestParametersSkipRealtimeIncapableVisit() throws {
    let context = try makeContext()
    let visit = makeVisit(
      in: context,
      stopCode: "STOP-3",
      serviceCode: "SERVICE-3",
      departure: Date().addingTimeInterval(60)
    )
    visit.service.isRealTimeCapable = false
    
    #expect(TKRealTimeFetcher.latestParameters(for: visit) == nil)
  }
  
}

private extension TKRealTimeHandlingTest {
  
  enum SetupError: Error {
    case missingModel
  }
  
  func makeContext() throws -> NSManagedObjectContext {
    guard let model = Self.model else { throw SetupError.missingModel }
    
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil, options: nil)
    
    let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    context.persistentStoreCoordinator = coordinator
    return context
  }
  

  func latestResponse(named name: String) throws -> TKAPI.LatestResponse {
    try decode(TKAPI.LatestResponse.self, named: name)
  }

  func decode<T: Decodable>(_ type: T.Type, named name: String) throws -> T {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()      // realtime/
      .deletingLastPathComponent()      // TripKitTests/
      .appendingPathComponent("Data", isDirectory: true)
      .appendingPathComponent(name).appendingPathExtension("json")
    return try JSONDecoder().decode(type, from: Data(contentsOf: url))
  }

  func latestResponse(json: String) throws -> TKAPI.LatestResponse {
    try JSONDecoder().decode(TKAPI.LatestResponse.self, from: Data(json.utf8))
  }

  /// One run from the same stop to two destinations, today and the same time tomorrow, all on one service.
  func makeTwoDestinationsOverTwoDays(
    in context: NSManagedObjectContext,
    scheduled: Date
  ) -> (DLSEntry, DLSEntry, DLSEntry, DLSEntry) {
    let first = makeDLSEntry(in: context, stopCode: "2000459", endStopCode: "2000450",
                             serviceCode: "47197-10470:1000", departure: scheduled,
                             arrival: scheduled.addingTimeInterval(600))
    let second = makeDLSEntry(in: context, stopCode: "2000459", endStopCode: "2000460",
                              serviceCode: "47197-10470:1000", departure: scheduled,
                              arrival: scheduled.addingTimeInterval(900))
    let tomorrowFirst = makeDLSEntry(in: context, stopCode: "2000459", endStopCode: "2000450",
                                     serviceCode: "47197-10470:1000", departure: scheduled.addingTimeInterval(86400),
                                     arrival: scheduled.addingTimeInterval(87000))
    let tomorrowSecond = makeDLSEntry(in: context, stopCode: "2000459", endStopCode: "2000460",
                                      serviceCode: "47197-10470:1000", departure: scheduled.addingTimeInterval(86400),
                                      arrival: scheduled.addingTimeInterval(87300))
    for entry in [second, tomorrowFirst, tomorrowSecond] {
      entry.stop = first.stop
      entry.service = first.service
    }
    first.service.isRealTimeCapable = true
    return (first, second, tomorrowFirst, tomorrowSecond)
  }

  func makeDLSEntry(
    in context: NSManagedObjectContext,
    stopCode: String,
    endStopCode: String,
    serviceCode: String,
    departure: Date,
    arrival: Date
  ) -> DLSEntry {
    let stop = NSEntityDescription.insertNewObject(forEntityName: "StopLocation", into: context) as! StopLocation
    stop.stopCode = stopCode
    let endStop = NSEntityDescription.insertNewObject(forEntityName: "StopLocation", into: context) as! StopLocation
    endStop.stopCode = endStopCode

    let service = NSEntityDescription.insertNewObject(forEntityName: "Service", into: context) as! Service
    service.code = serviceCode
    service.setValue(0, forKey: "flags")

    let entry = NSEntityDescription.insertNewObject(forEntityName: "DLSEntry", into: context) as! DLSEntry
    entry.stop = stop
    entry.endStop = endStop
    entry.service = service
    entry.pairIdentifier = "\(stopCode)-\(endStopCode)"
    entry.departure = departure
    entry.originalTime = departure
    entry.arrival = arrival
    entry.setValue(0, forKey: "flags")
    entry.setValue(0, forKey: "index")
    entry.setValue(true, forKey: "isActive")
    return entry
  }

  func makeVisit(
    in context: NSManagedObjectContext,
    stopCode: String,
    serviceCode: String,
    departure: Date
  ) -> StopVisits {
    let stop = NSEntityDescription.insertNewObject(forEntityName: "StopLocation", into: context) as! StopLocation
    stop.stopCode = stopCode
    
    let service = NSEntityDescription.insertNewObject(forEntityName: "Service", into: context) as! Service
    service.code = serviceCode
    
    let visit = NSEntityDescription.insertNewObject(forEntityName: "StopVisits", into: context) as! StopVisits
    visit.stop = stop
    visit.service = service
    visit.departure = departure
    visit.originalTime = departure
    visit.arrival = departure.addingTimeInterval(600)
    return visit
  }
  
}

private final class ContentChangeSpy: NSObject, NSFetchedResultsControllerDelegate {
  private(set) var changes = 0

  func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
    changes += 1
  }
}

#endif
