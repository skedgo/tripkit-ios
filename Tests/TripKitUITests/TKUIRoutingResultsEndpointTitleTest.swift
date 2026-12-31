//
//  TKUIRoutingResultsEndpointTitleTest.swift
//  TripKitUITests
//
//  Regression tests for RM26188 — the results card title (and the query
//  input's field text after "Change Route") showed "…"/"Location" instead of
//  "Current Location" (and then the resolved address) for either endpoint of
//  a trip planned from/to the user's current location.
//

#if canImport(Testing)

import Foundation
import CoreData
import CoreLocation
import MapKit
import Testing

import RxSwift
import RxCocoa

@testable import TripKitAPI
@testable import TripKit
@testable import TripKitUI

extension TKUIRoutingResultsConfigTests {

  @MainActor
  struct TKUIRoutingResultsEndpointTitleTest {

    private let sydneyCBD = CLLocationCoordinate2D(latitude: -33.8688, longitude: 151.2093)

    // Instance, not static: Swift Testing creates a fresh struct per `@Test`, so
    // this - and everything disposed into it - is torn down between tests
    // rather than accumulating subscriptions across the whole suite.
    private let disposeBag = DisposeBag()

    init() {
      TKUIRoutingResultsCard.config = .empty
    }

    @Test func destinationOnlyStartsWithCurrentLocationOrigin() {
      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let recorder = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { recorder.append($0) }).disposed(by: disposeBag)

      #expect(recorder.values.first?.origin == Loc.CurrentLocation)
      #expect(recorder.values.first?.destination == "Central Station")
    }

    @Test func explicitPlaceholderOriginShowsCurrentLocation() {
      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let placeholder = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, origin: placeholder, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let recorder = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { recorder.append($0) }).disposed(by: disposeBag)

      #expect(recorder.values.first?.origin == Loc.CurrentLocation)
    }

    @Test func locationsResolvedUpdatesPlaceholderOriginTitle() async throws {
      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      let resolvedOrigin = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Home")
      request.fromLocation = resolvedOrigin

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(updated.last?.origin == "Home")
    }

    @Test func validNamedOriginIsUnaffectedByLocationsResolved() async throws {
      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Explicit Origin")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, origin: origin, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      #expect(titles.values.first?.origin == "Explicit Origin")

      viewModel.locationsResolved()
      try await Task.sleep(for: .milliseconds(400)) // give any (unexpected) async pipeline a chance to fire

      #expect(titles.values.last?.origin == "Explicit Origin", "A resolved, valid explicit origin must not be overridden")
    }

    @Test func geocodingFailureKeepsCurrentLocationTitle() async throws {
      TKNamedCoordinate.reverseGeocodeOverride = { _ in throw StubGeocodeError() }
      defer { TKNamedCoordinate.reverseGeocodeOverride = nil }

      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      // No name, mimicking TKUIResultsFetcher's default replacementHandler.
      request.fromLocation = TKNamedCoordinate(coordinate: sydneyCBD)

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(updated.last?.origin == Loc.CurrentLocation)
    }

    @Test func geocodingSuccessShowsResolvedAddress() async throws {
      let addressDictionary: [String: Any] = [
        "Street": "1 Test St",
        "City": "Sydney",
        "State": "NSW",
        "Country": "Australia",
      ]
      let mkPlacemark = MKPlacemark(coordinate: sydneyCBD, addressDictionary: addressDictionary)
      let stubbedPlacemark = CLPlacemark(placemark: mkPlacemark)
      let expectedAddress = try #require(TKAddressFormatter.singleLineAddress(for: stubbedPlacemark))

      TKNamedCoordinate.reverseGeocodeOverride = { _ in stubbedPlacemark }
      defer { TKNamedCoordinate.reverseGeocodeOverride = nil }

      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      request.fromLocation = TKNamedCoordinate(coordinate: sydneyCBD)

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(updated.last?.origin == expectedAddress)
    }

    @Test func changingDateAfterResolutionDoesNotRevertOriginTitle() async throws {
      // `changedDate` is driven manually so we can trigger a builder rebuild
      // *after* resolution, the way picking a new time in the UI would.
      let changedDate = PublishSubject<TKUIRoutingResultsViewModel.RouteBuilder.Time>()
      let inputs: TKUIRoutingResultsViewModel.UIInput = (
        selected: .empty(),
        tappedSectionButton: .empty(),
        tappedSearch: .empty(),
        tappedDate: .empty(),
        tappedShowModes: .empty(),
        changedDate: changedDate.asAssertingSignal(),
        changedModes: .empty(),
        changedSortOrder: .empty(),
        changedSearch: .empty()
      )

      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      request.fromLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Home")

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()
      _ = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(titles.values.last?.origin == "Home")

      // Rebuild the builder (and thus re-subscribe to the origin annotation's
      // KVO, which re-emits its initial value) the way picking a new time does.
      let requestCountBeforeDateChange = requests.values.count
      changedDate.onNext(.leaveAfter(Date().addingTimeInterval(3600)))
      _ = try await Self.waitForCount(requests, greaterThan: requestCountBeforeDateChange)

      #expect(titles.values.last?.origin == "Home", "Picking a new time must not revert the resolved origin title back to the placeholder")
    }

    @Test func pickingNewOriginViaSearchUpdatesTitle() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs: TKUIRoutingResultsViewModel.UIInput = (
        selected: .empty(),
        tappedSectionButton: .empty(),
        tappedSearch: .empty(),
        tappedDate: .empty(),
        tappedShowModes: .empty(),
        changedDate: .empty(),
        changedModes: .empty(),
        changedSortOrder: .empty(),
        changedSearch: changedSearch.asAssertingSignal()
      )

      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      #expect(titles.values.first?.origin == Loc.CurrentLocation)

      let newOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "New Origin")
      let countBeforeSearch = titles.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: newOrigin))

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeSearch)
      #expect(updated.last?.origin == "New Origin")
    }

    // MARK: - Destination endpoint (symmetric with origin)

    @Test func placeholderDestinationStartsWithCurrentLocationTitle() {
      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let placeholder = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholder, origin: origin, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let recorder = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { recorder.append($0) }).disposed(by: disposeBag)

      #expect(recorder.values.first?.destination == Loc.CurrentLocation)
      #expect(recorder.values.first?.origin == "Home")
    }

    @Test func locationsResolvedUpdatesPlaceholderDestinationTitle() async throws {
      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let placeholder = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholder, origin: origin, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      request.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Work")

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(updated.last?.destination == "Work")
    }

    @Test func placeholderDestinationGeocodingFailureKeepsCurrentLocationTitle() async throws {
      TKNamedCoordinate.reverseGeocodeOverride = { _ in throw StubGeocodeError() }
      defer { TKNamedCoordinate.reverseGeocodeOverride = nil }

      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let placeholder = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholder, origin: origin, inputs: Self.emptyInputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      let request = try await Self.waitForFirst(requests)
      // No name, mimicking TKUIResultsFetcher's default replacementHandler.
      request.toLocation = TKNamedCoordinate(coordinate: sydneyCBD)

      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()

      let updated = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(updated.last?.destination == Loc.CurrentLocation)
    }

    // MARK: - Query input hand-off (`.showSearch`)

    @Test func tappedSearchHandsOffCurrentLocationDestinationTitle() {
      let tappedSearch = PublishSubject<Void>()
      let inputs = Self.inputs(tappedSearch: tappedSearch.asAssertingSignal())

      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let placeholder = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholder, origin: origin, inputs: inputs, mapInput: Self.emptyMapInput)

      let nextEvents = Recorder<TKUIRoutingResultsViewModel.Next>()
      viewModel.next.emit(onNext: { nextEvents.append($0) }).disposed(by: disposeBag)

      tappedSearch.onNext(())

      guard case .showSearch(_, let destination, _) = nextEvents.values.last else {
        Issue.record("Expected a .showSearch event")
        return
      }
      #expect(destination?.title == Loc.CurrentLocation)
    }

    @Test func tappedSearchHandsOffCurrentLocationOriginTitleBeforeAndAfterResolution() async throws {
      let tappedSearch = PublishSubject<Void>()
      let inputs = Self.inputs(tappedSearch: tappedSearch.asAssertingSignal())

      let placeholder = TKLocationManager.shared.currentLocation
      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, origin: placeholder, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let nextEvents = Recorder<TKUIRoutingResultsViewModel.Next>()
      viewModel.next.emit(onNext: { nextEvents.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      tappedSearch.onNext(())
      guard case .showSearch(let originBefore, _, _) = nextEvents.values.last else {
        Issue.record("Expected a .showSearch event")
        return
      }
      #expect(originBefore?.title == Loc.CurrentLocation)

      // Resolve, and wait for the card title itself to move on to "Home" - the
      // query input hand-off must still show the placeholder, not that address.
      let request = try await Self.waitForFirst(requests)
      request.fromLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Home")
      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()
      _ = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)

      tappedSearch.onNext(())
      guard case .showSearch(let originAfter, _, _) = nextEvents.values.last else {
        Issue.record("Expected a second .showSearch event")
        return
      }
      #expect(originAfter?.title == Loc.CurrentLocation)
    }

    // MARK: - "Change Route" → "Route" (`changedSearch` then `tappedSearch`)

    @Test func changeRouteThenRouteKeepsCurrentLocationOriginTitle() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let tappedSearch = PublishSubject<Void>()
      let inputs = Self.inputs(tappedSearch: tappedSearch.asAssertingSignal(), changedSearch: changedSearch.asAssertingSignal())

      let destination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      // Named, not implicit: switching this to the placeholder is then a real
      // title change ("Home" -> "Current Location"), not a same-value no-op that
      // `distinctUntilChanged()` would (correctly) swallow.
      let initialOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination, origin: initialOrigin, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let nextEvents = Recorder<TKUIRoutingResultsViewModel.Next>()
      viewModel.next.emit(onNext: { nextEvents.append($0) }).disposed(by: disposeBag)

      let placeholder = TKLocationManager.shared.currentLocation
      let countBeforeSearch = titles.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: placeholder))
      let updatedTitles = try await Self.waitForCount(titles, greaterThan: countBeforeSearch)
      #expect(updatedTitles.last?.origin == Loc.CurrentLocation)

      tappedSearch.onNext(())
      guard case .showSearch(let origin, _, _) = nextEvents.values.last else {
        Issue.record("Expected a .showSearch event")
        return
      }
      #expect(origin?.title == Loc.CurrentLocation)
    }

    @Test func changeRouteThenRouteKeepsCurrentLocationDestinationTitle() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let tappedSearch = PublishSubject<Void>()
      let inputs = Self.inputs(tappedSearch: tappedSearch.asAssertingSignal(), changedSearch: changedSearch.asAssertingSignal())

      let initialDestination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Central Station")
      let origin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
      let viewModel = TKUIRoutingResultsViewModel(destination: initialDestination, origin: origin, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let nextEvents = Recorder<TKUIRoutingResultsViewModel.Next>()
      viewModel.next.emit(onNext: { nextEvents.append($0) }).disposed(by: disposeBag)

      let placeholder = TKLocationManager.shared.currentLocation
      let countBeforeSearch = titles.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(destination: placeholder))
      let updatedTitles = try await Self.waitForCount(titles, greaterThan: countBeforeSearch)
      #expect(updatedTitles.last?.destination == Loc.CurrentLocation)

      tappedSearch.onNext(())
      guard case .showSearch(_, let destination, _) = nextEvents.values.last else {
        Issue.record("Expected a .showSearch event")
        return
      }
      #expect(destination?.title == Loc.CurrentLocation)
    }

    // MARK: - "Swap" then "Route" (both endpoints change at once)

    @Test func swapThenRouteUpdatesStaleDestinationTitle() async throws {
      let tappedSearch = PublishSubject<Void>()
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(tappedSearch: tappedSearch.asAssertingSignal(), changedSearch: changedSearch.asAssertingSignal())

      let dest1 = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Dest One")
      let placeholderAnnotation = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: dest1, origin: placeholderAnnotation, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let nextEvents = Recorder<TKUIRoutingResultsViewModel.Next>()
      viewModel.next.emit(onNext: { nextEvents.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      // Route from current location, then let it resolve (repro steps 1-2).
      let request = try await Self.waitForFirst(requests)
      request.fromLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Origin")
      let countBeforeOriginResolution = titles.values.count
      viewModel.locationsResolved()
      _ = try await Self.waitForCount(titles, greaterThan: countBeforeOriginResolution)
      #expect(titles.values.last?.origin == "Resolved Origin")

      // Open the query input (repro step 3) - this hands back exactly the
      // placeholder object the builder holds as its origin.
      tappedSearch.onNext(())
      guard case .showSearch(let placeholderEndpoint, _, _) = nextEvents.values.last, let placeholder = placeholderEndpoint else {
        Issue.record("Expected a .showSearch event with a placeholder origin")
        return
      }
      #expect(placeholder.title == Loc.CurrentLocation)

      // Swap, pick a new origin, and press Route (repro steps 4-6): the
      // delegate pushes both new endpoints in one changedSearch event.
      let newOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "New Origin")
      let countBeforeRoute = titles.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: newOrigin, destination: placeholder))

      // The changedSearch event lands synchronously here, before pop() would
      // even run in the real delegate - no async gap for a stale value to persist.
      #expect(titles.values.last?.origin == "New Origin")
      #expect(titles.values.last?.destination == Loc.CurrentLocation, "Destination must show the placeholder, not the stale dest1 title")

      let afterRoute = try await Self.waitForCount(titles, greaterThan: countBeforeRoute)
      #expect(afterRoute.last?.origin == "New Origin")
      #expect(afterRoute.last?.destination == Loc.CurrentLocation)

      // Resolve the new destination too.
      let requestCountBeforeRoute = requests.values.count
      let updatedRequests = try await Self.waitForCount(requests, greaterThan: requestCountBeforeRoute)
      guard let newRequest = updatedRequests.last else {
        Issue.record("Expected a new request after the swap")
        return
      }
      newRequest.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Destination")
      let countBeforeDestinationResolution = titles.values.count
      viewModel.locationsResolved()
      let finalTitles = try await Self.waitForCount(titles, greaterThan: countBeforeDestinationResolution)
      #expect(finalTitles.last?.destination == "Resolved Destination")
    }

    // MARK: - Stale pre-swap request racing locationsResolved()

    @Test func staleRequestDuringSwapDoesNotRevertResolvedDestinationTitle() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let dest1 = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "dest1")
      let viewModel = TKUIRoutingResultsViewModel(destination: dest1, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      // Resolve the origin, like routing from current location and letting it settle.
      let request = try await Self.waitForFirst(requests)
      request.fromLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Origin")
      let countBeforeOriginResolution = titles.values.count
      viewModel.locationsResolved()
      _ = try await Self.waitForCount(titles, greaterThan: countBeforeOriginResolution)
      #expect(titles.values.last?.origin == "Resolved Origin")

      // Swap + pick a new origin + Route: destination becomes the current-location
      // placeholder, matching what the real query input substitutes for a nil origin.
      let newOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Manly")
      let placeholder = TKLocationManager.shared.currentLocation
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: newOrigin, destination: placeholder))

      // Fire locationsResolved() before the 100ms debounce produces the new
      // request - requestToShow is still the stale, pre-swap request here.
      viewModel.locationsResolved()
      #expect(titles.values.last?.destination == Loc.CurrentLocation, "A resolution racing the stale pre-swap request must not reintroduce dest1")

      // Once the new request actually arrives and resolves, the title must follow it.
      let requestCountBeforeSwap = requests.values.count
      let updatedRequests = try await Self.waitForCount(requests, greaterThan: requestCountBeforeSwap)
      guard let newRequest = updatedRequests.last else {
        Issue.record("Expected a new request after the swap")
        return
      }
      newRequest.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Destination")
      let countBeforeFinalResolution = titles.values.count
      viewModel.locationsResolved()
      let finalTitles = try await Self.waitForCount(titles, greaterThan: countBeforeFinalResolution)
      #expect(finalTitles.last?.destination == "Resolved Destination")
    }

    @Test func staleRequestDuringSwapDoesNotRevertResolvedOriginTitle() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let origin1 = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "origin1")
      let placeholderDestination = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholderDestination, origin: origin1, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      // Resolve the destination, like routing to current location and letting it settle.
      let request = try await Self.waitForFirst(requests)
      request.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Destination")
      let countBeforeDestinationResolution = titles.values.count
      viewModel.locationsResolved()
      _ = try await Self.waitForCount(titles, greaterThan: countBeforeDestinationResolution)
      #expect(titles.values.last?.destination == "Resolved Destination")

      // Swap + pick a new destination + Route: origin becomes the current-location placeholder.
      let placeholder = TKLocationManager.shared.currentLocation
      let newDestination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Manly")
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: placeholder, destination: newDestination))

      // Fire locationsResolved() before the 100ms debounce produces the new
      // request - requestToShow is still the stale, pre-swap request here.
      viewModel.locationsResolved()
      #expect(titles.values.last?.origin == Loc.CurrentLocation, "A resolution racing the stale pre-swap request must not reintroduce origin1")

      let requestCountBeforeSwap = requests.values.count
      let updatedRequests = try await Self.waitForCount(requests, greaterThan: requestCountBeforeSwap)
      guard let newRequest = updatedRequests.last else {
        Issue.record("Expected a new request after the swap")
        return
      }
      newRequest.fromLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Origin")
      let countBeforeFinalResolution = titles.values.count
      viewModel.locationsResolved()
      let finalTitles = try await Self.waitForCount(titles, greaterThan: countBeforeFinalResolution)
      #expect(finalTitles.last?.origin == "Resolved Origin")
    }

    // MARK: - buildId drifting with wall-clock time must not block a real resolution
    //
    // `watch`'s scan computes a builder's id synchronously; `locationsChanged`
    // computes its OWN id for the same builder once its (possibly async) reverse
    // geocode completes. `.leaveASAP`'s date is `Date()` on every access, so if
    // that second computation lands in a different wall-clock second, its id
    // differs from the first even though nothing about the route changed - and
    // it's the id `requestChanged` ends up carrying, since it's part of the
    // debounced merge. Stubbing an artificial delay into the geocode is what
    // makes this reproducible on demand rather than by chance.

    @Test func destinationResolutionSucceedsDespiteBuildIdMovingWithWallClock() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let dest1 = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "dest1")
      let viewModel = TKUIRoutingResultsViewModel(destination: dest1, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      _ = try await Self.waitForFirst(requests)

      // Unnamed (unlike the real "Current Location" placeholder) so
      // `locationsChanged`'s reverse geocode - not just watch's scan - has to
      // run, and we can control how long that takes.
      TKNamedCoordinate.reverseGeocodeOverride = { _ in
        try await Task.sleep(for: .milliseconds(1050))
        return nil
      }
      defer { TKNamedCoordinate.reverseGeocodeOverride = nil }

      let newOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Manly")
      let placeholder = TKNamedCoordinate(coordinate: .invalid)
      let countBeforeSwap = requests.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: newOrigin, destination: placeholder))

      // First the quick request from watch's own synchronous id, then - once
      // the stubbed geocode above finishes - a second one from locationsChanged's
      // later, drifted id for the very same, unchanged builder.
      _ = try await Self.waitForCount(requests, greaterThan: countBeforeSwap)
      let updatedRequests = try await Self.waitForCount(requests, greaterThan: countBeforeSwap + 1, timeout: .seconds(3))
      guard let newRequest = updatedRequests.last else {
        Issue.record("Expected a second, later request once the stubbed geocode completed")
        return
      }

      TKNamedCoordinate.reverseGeocodeOverride = nil // don't delay needAddress below
      newRequest.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Destination")
      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()
      let finalTitles = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(finalTitles.last?.destination == "Resolved Destination")
    }

    @Test func originResolutionSucceedsDespiteBuildIdMovingWithWallClock() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let origin1 = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "origin1")
      let destination1 = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "destination1")
      let viewModel = TKUIRoutingResultsViewModel(destination: destination1, origin: origin1, inputs: inputs, mapInput: Self.emptyMapInput)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      _ = try await Self.waitForFirst(requests)

      // See destinationResolutionSucceedsDespiteBuildIdMovingWithWallClock() above.
      TKNamedCoordinate.reverseGeocodeOverride = { _ in
        try await Task.sleep(for: .milliseconds(1050))
        return nil
      }
      defer { TKNamedCoordinate.reverseGeocodeOverride = nil }

      let newDestination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Manly")
      let placeholder = TKNamedCoordinate(coordinate: .invalid)
      let countBeforeSwap = requests.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: placeholder, destination: newDestination))

      _ = try await Self.waitForCount(requests, greaterThan: countBeforeSwap)
      let updatedRequests = try await Self.waitForCount(requests, greaterThan: countBeforeSwap + 1, timeout: .seconds(3))
      guard let newRequest = updatedRequests.last else {
        Issue.record("Expected a second, later request once the stubbed geocode completed")
        return
      }

      TKNamedCoordinate.reverseGeocodeOverride = nil // don't delay needAddress below
      newRequest.fromLocation = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Resolved Origin")
      let countBeforeResolution = titles.values.count
      viewModel.locationsResolved()
      let finalTitles = try await Self.waitForCount(titles, greaterThan: countBeforeResolution)
      #expect(finalTitles.last?.origin == "Resolved Origin")
    }

    // MARK: - locationsResolved() firing before the title pipeline observes the new request

    @Test func resolutionAppliesEvenWhenItRacesTheNewRequest() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let dest1 = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "dest1")
      let placeholderOrigin = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: dest1, origin: placeholderOrigin, inputs: inputs, mapInput: Self.emptyMapInput)

      // Subscribing to `request` before `originDestination` mirrors the card: its
      // fetchProgress-driven locationsResolved() sees a new request before the
      // title pipeline's own subscription does.
      var sawFirstRequest = false
      viewModel.request.drive(onNext: { request in
        guard sawFirstRequest else { sawFirstRequest = true; return }
        // Mimics override(currentLocation:), which mutates the request in place.
        request.toLocation = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Resolved Destination")
        viewModel.locationsResolved()
      }).disposed(by: disposeBag)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      _ = try await Self.waitForFirst(requests)

      let newOrigin = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Manly")
      let placeholder = TKLocationManager.shared.currentLocation
      let countBeforeSwap = requests.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: newOrigin, destination: placeholder))

      // Wait for the swap's request, not the title: the builder-driven title
      // change lands synchronously and would let this pass before the async,
      // debounced resolution this test is actually about even had a chance to run.
      _ = try await Self.waitForCount(requests, greaterThan: countBeforeSwap)
      #expect(titles.values.last?.destination == "Resolved Destination")
    }

    @Test func originResolutionAppliesEvenWhenItRacesTheNewRequest() async throws {
      let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()
      let inputs = Self.inputs(changedSearch: changedSearch.asAssertingSignal())

      let origin1 = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "origin1")
      let placeholderDestination = TKLocationManager.shared.currentLocation
      let viewModel = TKUIRoutingResultsViewModel(destination: placeholderDestination, origin: origin1, inputs: inputs, mapInput: Self.emptyMapInput)

      var sawFirstRequest = false
      viewModel.request.drive(onNext: { request in
        guard sawFirstRequest else { sawFirstRequest = true; return }
        request.fromLocation = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Resolved Origin")
        viewModel.locationsResolved()
      }).disposed(by: disposeBag)

      let titles = Recorder<(origin: String?, destination: String?)>()
      viewModel.originDestination.drive(onNext: { titles.append($0) }).disposed(by: disposeBag)

      let requests = Recorder<TripRequest>()
      viewModel.request.drive(onNext: { requests.append($0) }).disposed(by: disposeBag)

      _ = try await Self.waitForFirst(requests)

      let newDestination = TKNamedCoordinate(latitude: sydneyCBD.latitude, longitude: sydneyCBD.longitude, name: "Manly")
      let placeholder = TKLocationManager.shared.currentLocation
      let countBeforeSwap = requests.values.count
      changedSearch.onNext(TKUIRoutingResultsViewModel.SearchResult(origin: placeholder, destination: newDestination))

      // See resolutionAppliesEvenWhenItRacesTheNewRequest() above for why we wait
      // on the request, not the title.
      _ = try await Self.waitForCount(requests, greaterThan: countBeforeSwap)
      let updated = titles.values
      #expect(updated.last?.origin == "Resolved Origin")
    }

  }

}

private struct StubGeocodeError: Error {}

private extension TKUIRoutingResultsConfigTests.TKUIRoutingResultsEndpointTitleTest {

  static let emptyInputs: TKUIRoutingResultsViewModel.UIInput = inputs()

  /// `emptyInputs` with just `tappedSearch`/`changedSearch` swapped for a
  /// subject-backed signal a test can drive directly.
  static func inputs(
    tappedSearch: Signal<Void> = .empty(),
    changedSearch: Signal<TKUIRoutingResultsViewModel.SearchResult> = .empty()
  ) -> TKUIRoutingResultsViewModel.UIInput {
    (
      selected: .empty(),
      tappedSectionButton: .empty(),
      tappedSearch: tappedSearch,
      tappedDate: .empty(),
      tappedShowModes: .empty(),
      changedDate: .empty(),
      changedModes: .empty(),
      changedSortOrder: .empty(),
      changedSearch: changedSearch
    )
  }

  static let emptyMapInput: TKUIRoutingResultsViewModel.MapInput = (
    tappedMapRoute: .empty(),
    droppedPin: .empty(),
    tappedPin: .empty()
  )

  /// Polls a recorder until it has at least one value, or times out.
  static func waitForFirst<T>(_ recorder: Recorder<T>, timeout: Duration = .seconds(3)) async throws -> T {
    let deadline = ContinuousClock.now + timeout
    while recorder.values.isEmpty {
      guard ContinuousClock.now < deadline else {
        Issue.record("Timed out waiting for a value")
        throw TimeoutError()
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    return recorder.values[0]
  }

  /// Polls a recorder until it has more than `count` values, or times out.
  static func waitForCount<T>(_ recorder: Recorder<T>, greaterThan count: Int, timeout: Duration = .seconds(3)) async throws -> [T] {
    let deadline = ContinuousClock.now + timeout
    while recorder.values.count <= count {
      guard ContinuousClock.now < deadline else {
        Issue.record("Timed out waiting for more values")
        throw TimeoutError()
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    return recorder.values
  }

  struct TimeoutError: Error {}

}

/// Records values driven synchronously on the main thread by a `Driver`. Not
/// actor-isolated on purpose: everything touching it happens on the main
/// thread within these `@MainActor` tests, same as production `.drive` calls.
private final class Recorder<T>: @unchecked Sendable {
  private(set) var values: [T] = []
  func append(_ value: T) { values.append(value) }
}

#endif
