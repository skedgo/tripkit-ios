//
//  TKUIRoutingQueryInputViewModelTest.swift
//  TripKitTests
//
//  Created by Adrian Schönig on 23.10.19.
//  Copyright © 2019 SkedGo Pty Ltd. All rights reserved.
//

import XCTest
import MapKit

import RxSwift
import TGCardViewController
import RxCocoa

@testable import TripKit
@testable import TripKitUI

@MainActor
class TKUIRoutingQueryInputViewModelTest: XCTestCase {
  
  func testStartsOnDestination() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(inputs: .dummy)
    
    let mode = try viewModel.activeMode.toBlocking().first()
    XCTAssertEqual(mode, .destination)
    
    let routeEnabled = try viewModel.enableRouteButton.toBlocking().first()
    XCTAssertEqual(routeEnabled, false)
  }
  
  func testDefaultOriginIsCurrentLocation() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(inputs: .dummy)
    
    let od = try viewModel.originDestination.toBlocking().first()
    XCTAssertEqual(od?.origin, Loc.CurrentLocation)
    XCTAssertEqual(od?.destination, "")
    XCTAssertEqual(od?.currentLocation, [.origin])
    
    let routeEnabled = try viewModel.enableRouteButton.toBlocking().first()
    XCTAssertEqual(routeEnabled, false)
  }

  func testStartsOnProvidedLocations() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(
      origin: MKPointAnnotation.maroubra,
      destination: TKLocationManager.shared.currentLocation,
      inputs: .dummy
    )
    
    let od = try viewModel.originDestination.toBlocking().first()
    XCTAssertEqual(od?.origin, "Maroubra")
    XCTAssertEqual(od?.destination, Loc.CurrentLocation)
    XCTAssertEqual(od?.currentLocation, [.destination])
    
    let routeEnabled = try viewModel.enableRouteButton.toBlocking().first()
    XCTAssertEqual(routeEnabled, true)
  }
  
  func testRecognisesCurrentLocationFromResults() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(
      origin: TKUIRoutingResultsViewModel.RouteBuilder.endpoint(for: TKLocationManager.shared.currentLocation),
      destination: MKPointAnnotation.maroubra,
      inputs: .dummy
    )
    
    let od = try viewModel.originDestination.toBlocking().first()
    XCTAssertEqual(od?.origin, Loc.CurrentLocation)
    XCTAssertEqual(od?.currentLocation, [.origin])
  }
  
  func testStartsAutocompletingEmptyString() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(
      inputs: .dummy,
      providers: [FakeAutocompleter()]
    )

    let sections = try XCTUnwrap(try viewModel.sections.toBlocking().first())
    let items = try XCTUnwrap(sections.first(where: { $0.identifier == "results"})?.items)
    XCTAssertEqual(items.count, FakeAutocompleter.cities.count)
    XCTAssertEqual(items.map { $0.title }, FakeAutocompleter.cities)
    
  }

  func testOnlySuggestsCurrentLocationIfNotUsedYet() throws {
    func suggestsCurrentLocation(origin: MKAnnotation?, destination: MKAnnotation?) throws -> Bool {
      let viewModel = TKUIRoutingQueryInputViewModel(
        origin: origin,
        destination: destination,
        inputs: .dummy,
        providers: [FakeAutocompleter()]
      )
      let sections = try XCTUnwrap(try viewModel.sections.toBlocking().first())
      return sections.contains { $0.identifier == TKUIAutocompletionViewModel.Section.currentLocationIdentifier }
    }
    
    let current = TKLocationManager.shared.currentLocation
    XCTAssertFalse(try suggestsCurrentLocation(origin: current, destination: nil))
    XCTAssertFalse(try suggestsCurrentLocation(origin: MKPointAnnotation.maroubra, destination: current))
    XCTAssertEqual(
      try suggestsCurrentLocation(origin: MKPointAnnotation.maroubra, destination: nil),
      TKLocationManager.shared.featureIsAvailable
    )
  }

  func testStopAccessoryShowsLocationInfo() throws {
    let previousHandler = TKUICustomization.shared.locationInfoTapHandler
    defer { TKUICustomization.shared.locationInfoTapHandler = previousHandler }
    TKUICustomization.shared.locationInfoTapHandler = { info in
      .push(TKUILocationCard(for: TKNamedCoordinate.namedCoordinate(for: info.annotation)))
    }
    
    let json = """
      {"lat": -33.88, "lng": 151.2, "name": "Central Station", "stopCode": "200060", "modeInfo": {"alt": "train", "localIcon": "train"}}
      """
    let provider = FakeAutocompleter()
    provider.stop = try JSONDecoder().decode(TKStopCoordinate.self, from: Data(json.utf8))
    
    let accessoryTaps = PublishSubject<TKUIRoutingQueryInputViewModel.Item>()
    var inputs = TKUIRoutingQueryInputViewModel.UIInput.dummy
    inputs.accessoryTapped = accessoryTaps.asSignal(onErrorSignalWith: .empty())
    let viewModel = TKUIRoutingQueryInputViewModel(inputs: inputs, providers: [provider])
    
    var pushed: [TGCard] = []
    let bag = DisposeBag()
    viewModel.next
      .emit(onNext: { if case .push(let card) = $0 { pushed.append(card) } })
      .disposed(by: bag)
    
    for title in ["Central Station", "Sydney"] {
      var result = TKAutocompletionResult(object: title, title: title, image: .badgeHeart)
      result.provider = provider
      accessoryTaps.onNext(.autocompletion(.init(index: 0, completion: result, includeAccessory: true)))
    }
    
    XCTAssertEqual(pushed.count, 2)
    XCTAssertTrue(pushed.allSatisfy { $0 is TKUILocationCard })
    
    // ... so their icon and label are those of the info button
    let completions = try XCTUnwrap(try viewModel.sections.toBlocking().first())
      .flatMap(\.items)
      .compactMap { item -> TKUIAutocompletionViewModel.AutocompletionItem? in
        guard case .autocompletion(let completion) = item else { return nil }
        return completion
      }
    XCTAssertFalse(completions.isEmpty)
    XCTAssertTrue(completions.allSatisfy { $0.accessoryImage != nil })
    XCTAssertTrue(completions.allSatisfy { $0.completion.accessoryButtonImage == nil })
    XCTAssertTrue(completions.allSatisfy { $0.completion.accessoryAccessibilityLabel == nil })
  }

  func testDoesNotShowAutocompletionAccessories() throws {
    let viewModel = TKUIRoutingQueryInputViewModel(
      inputs: .dummy,
      providers: [FakeAutocompleter()]
    )

    let items = try XCTUnwrap(try viewModel.sections.toBlocking().first()?.first?.items)
    XCTAssertEqual(items.compactMap { $0.accessory }, [])
  }

  func testInitial() throws {
    let results = run([])
    
    XCTAssertEqual(results, [
      "\(Loc.CurrentLocation) -- ",
    ])
  }
  
  func testTypingAndSelecting() throws {
    let results = run([
        .mode(.origin),
        .type("N"),
        .select("Nuremberg", index: 0),
        .mode(.destination),
        .type("B"),
        .select("Bahia Blanca", index: 0), // => Triggers route automatically
      ])
    
    XCTAssertEqual(results, [
      "\(Loc.CurrentLocation) -- ",
      "N -- ",
      "Nuremberg -- ",
      "Nuremberg -- B",
      "Nuremberg -- Bahia Blanca",
      "✅ Nuremberg -- Bahia Blanca",
    ])
  }

  func testClearingOneFieldWhileOtherIsEmpty() throws {
    let results = run([
        .type(""), // in destination
        .mode(.origin),
        .type(""),
      ]).last
    
    XCTAssertEqual(results, " -- ")
  }

  func testSearchingForSameFieldAgain() throws {
    let results = run([
        .mode(.origin),
        .type("N"),
        .select("Nuremberg", index: 0), // => Moves on to destination
        .mode(.origin),
        .type("M"),
      ]).last
    
    XCTAssertEqual(results, "M -- ")
  }

  func testAutocompletingOne() throws {
    let results = run([
        .type("M"),
        .type("Melb"),
        .select("Melbourne", index: 0),
        .route
      ]).last
    
    XCTAssertEqual(results, "✅ \(Loc.CurrentLocation) -- Melbourne")
  }

  func testAutocompletingBothWithExplicitModeSelection() throws {
    let results = run([
        .mode(.origin),
        .type("N"),
        .select("Nuremberg", index: 0),
        .mode(.destination),
        .type("B"),
        .select("Bahia Blanca", index: 0),
        .route
      ]).last
    
    XCTAssertEqual(results, "✅ Nuremberg -- Bahia Blanca")
  }
  
  func testAutocompletingBothWithImplicitModeSelection() throws {
    let results = run([
        .type("B"),
        .select("Bahia Blanca", index: 0),
        .route
      ]).last
    
    XCTAssertEqual(results, "✅ Current Location -- Bahia Blanca")
  }
  
  func testSwapping() throws {
    let results = run([
        .type("N"),
        .select("Nuremberg", index: 0), // => Trigger route automatically
        
        // Come back then swap
        .swap,
        .mode(.destination),
        .type("B"),
        .select("Bahia Blanca", index: 0), // => Triggger route automatically
      ])
    
    XCTAssertEqual(results, [
      "\(Loc.CurrentLocation) -- ",
      "\(Loc.CurrentLocation) -- N",
      "\(Loc.CurrentLocation) -- Nuremberg",
      "✅ \(Loc.CurrentLocation) -- Nuremberg",
      
      "Nuremberg -- \(Loc.CurrentLocation)",
      "Nuremberg -- B",
      "Nuremberg -- Bahia Blanca",
      "✅ Nuremberg -- Bahia Blanca"
    ])
  }
  
}

// MARK: - Test helpers

extension TKUIRoutingQueryInputViewModelTest {
  enum Input {
    case type(String)
    case mode(TKUIRoutingResultsViewModel.SearchMode)
    case select(String, index: Int)
    case swap
    case route
  }
  
  func run(_ actions: [Input]) -> [String] {
    let faker = FakeAutocompleter()
    
    let bag = DisposeBag()
    let scheduler = TestScheduler(initialClock: 0)
    let observer = scheduler.createObserver(String.self)
    
    // set-up inputs
    var searches = [Recorded<Event<(String, forced: Bool)>>]()
    var selections = [Recorded<Event<TKUIRoutingQueryInputViewModel.Item>>]()
    var modes = [Recorded<Event<TKUIRoutingResultsViewModel.SearchMode>>]()
    var swaps = [Recorded<Event<Void>>]()
    var routes = [Recorded<Event<Void>>]()
    for (index, action) in actions.enumerated() {
      let time: TestTime = (index + 1) * 100
      switch action {
      case .type(let text):
        searches.append(.next(time, (text, forced: false)))
      case .mode(let mode):
        modes.append(.next(time, mode))
      case .swap:
        swaps.append(.next(time, ()))
      case .route:
        routes.append(.next(time, ()))
      
      case .select(let text, let index):
        var result = TKAutocompletionResult(
          object: text,
          title: text,
          image: .badgeHeart
        )
        result.provider = faker
        let autocompletion = TKUIAutocompletionViewModel.AutocompletionItem(
          index: index, completion: result, includeAccessory: false
        )
        let item = TKUIRoutingQueryInputViewModel.Item.autocompletion(autocompletion)
        selections.append(.next(time, item))
      }
    }

    let viewModel = TKUIRoutingQueryInputViewModel(inputs: TKUIRoutingQueryInputViewModel.UIInput(
      searchText: scheduler.createHotObservable(searches).asObservable(),
      tappedRoute: scheduler.createHotObservable(routes).asSignal(onErrorSignalWith: .empty()),
      selected: scheduler.createHotObservable(selections).asSignal(onErrorSignalWith: .empty()),
      selectedSearchMode: scheduler.createHotObservable(modes).asSignal(onErrorSignalWith: .empty()),
      tappedSwap: scheduler.createHotObservable(swaps).asSignal(onErrorSignalWith: .empty())
    ), providers: [faker])
    
    // recording
    
    viewModel.originDestination
      .asObservable()
      .map { "\($0.origin) -- \($0.destination)" }
      .bind(to: observer)
      .disposed(by: bag)
    
    viewModel.next
      .asObservable()
      .map(\.title)
      .bind(to: observer)
      .disposed(by: bag)
    
    // get the results
    
    scheduler.start()
    
    return observer.events
      .compactMap { event in
        switch event.value {
        case .next(let item): return item
        default: return nil
        }
      }
  }
}

fileprivate extension MKPointAnnotation {
  static let maroubra: MKPointAnnotation = {
    let annotation = MKPointAnnotation()
    annotation.title = "Maroubra"
    annotation.coordinate = CLLocationCoordinate2D(latitude: -33.870748, longitude: 151.205968)
    return annotation
  }()
}

fileprivate extension TKUIRoutingQueryInputViewModel.UIInput {
  static let dummy = TKUIRoutingQueryInputViewModel.UIInput(
    searchText: .empty(),
    tappedRoute: .empty()
  )
}

fileprivate extension TKUIRoutingQueryInputViewModel.Item {
  var title: String {
    switch self {
    case .action(let action): return action.title
    case .autocompletion(let item): return item.title
    case .currentLocation: return "Current Location"
    }
  }
  
  var accessory: UIImage? {
    switch self {
    case .action, .currentLocation: return nil
    case .autocompletion(let item): return item.accessoryImage
    }
  }
}

fileprivate extension TKUIRoutingQueryInputViewModel.Next {
  var title: String {
    switch self {
    case let .route(origin, destination):
      return "✅ \((origin.title ?? nil) ?? "") -- \((destination.title ?? nil) ?? "")"
    case .push:
      return "✅ Push card"
    case .popBack:
      return "✅ Pop back"
    }
  }
}

fileprivate class FakeAutocompleter: TKAutocompleting {
  static let cities = [
    "Sydney", "Melbourne",
    "Bahia Blanca",
    "Nuremberg", "Munich", "Madrid", "London", "Helsinki",
    "Ho Chi Minh City"
  ]
  
  /// The annotation for a result with this name, if any
  var stop: TKStopCoordinate?
  
  func autocomplete(_ input: String, near mapRect: MKMapRect, completion: @escaping (Result<[TKAutocompletionResult], Error>) -> Void) {
    let results = Self.cities
      .filter { $0.starts(with: input) || input.isEmpty }
      .map { name -> TKAutocompletionResult in
        return TKAutocompletionResult(
          object: name,
          title: name,
          image: TKAutocompletionResult.image(for: .city),
          accessoryButtonImage: TKAutocompletionResult.image(for: .history),
          score: 100 - (Self.cities.firstIndex(of: name) ?? 100)
        )
      }
    completion(.success(results))
  }
  
  func annotation(for result: TKAutocompletionResult, completion: @escaping (Result<MKAnnotation?, Error>) -> Void) {
    if let stop, stop.name == result.title {
      return completion(.success(stop))
    }
    
    let annotation = MKPointAnnotation()
    annotation.title = result.title
    annotation.coordinate = kCLLocationCoordinate2DInvalid
    completion(.success(annotation))
  }

}
