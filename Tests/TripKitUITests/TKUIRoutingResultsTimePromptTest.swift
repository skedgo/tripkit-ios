//
//  TKUIRoutingResultsTimePromptTest.swift
//  TripKitUITests
//
//  Regression tests for RM26846 — with `allowsASAP = false`, the results card
//  prompts for a time by itself, but could do so twice for the same route.
//

#if canImport(Testing)

import Foundation
import Testing

import RxSwift
import RxCocoa

@testable import TripKit
@testable import TripKitUI

extension TKUIRoutingResultsConfigTests {

  @MainActor
  struct TKUIRoutingResultsTimePromptTest {

    private let disposeBag = DisposeBag()
    private let changedModes = PublishSubject<[String]?>()
    private let changedSearch = PublishSubject<TKUIRoutingResultsViewModel.SearchResult>()

    private let home = TKNamedCoordinate(latitude: -33.8398, longitude: 151.2095, name: "Home")
    private let work = TKNamedCoordinate(latitude: -33.8688, longitude: 151.2093, name: "Work")
    private let beach = TKNamedCoordinate(latitude: -33.8908, longitude: 151.2743, name: "Beach")

    init() {
      TKUIRoutingResultsCard.config = .empty
      TKUIRoutingResultsCard.config.timePickerConfig.allowsASAP = false
    }

    @Test func promptsOnceWhenOriginAndDestinationAreKnown() {
      defer { TKUIRoutingResultsCard.config = .empty }
      let prompts = countPrompts(destination: work, origin: home)
      #expect(prompts.value == 1, "Prompted \(prompts.value) times")
    }

    @Test func promptsOnceAfterChangingRoute() {
      defer { TKUIRoutingResultsCard.config = .empty }
      let prompts = countPrompts(destination: work, origin: nil)
      #expect(prompts.value == 0, "Nothing to prompt for until there's an origin")

      changedSearch.onNext(.init(origin: home, destination: beach))
      #expect(prompts.value == 1, "Prompted \(prompts.value) times")
    }

    @Test func changingModesDoesNotPromptAgain() async throws {
      defer { TKUIRoutingResultsCard.config = .empty }
      let prompts = countPrompts(destination: work, origin: home)
      #expect(prompts.value == 1, "Prompted \(prompts.value) times")

      changedModes.onNext(nil)
      try await Task.sleep(for: .milliseconds(1300)) // Mode changes are debounced by 1s
      #expect(prompts.value == 1, "Prompted \(prompts.value) times")
    }

    private final class Counter {
      var value = 0
    }

    private func countPrompts(destination: TKNamedCoordinate, origin: TKNamedCoordinate?) -> Counter {
      let inputs: TKUIRoutingResultsViewModel.UIInput = (
        selected: .empty(),
        tappedSectionButton: .empty(),
        tappedSearch: .empty(),
        tappedDate: .empty(),
        tappedShowModes: .empty(),
        changedDate: .empty(),
        changedModes: changedModes.asAssertingSignal(),
        changedSortOrder: .empty(),
        changedSearch: changedSearch.asAssertingSignal()
      )
      let viewModel = TKUIRoutingResultsViewModel(
        destination: destination, origin: origin, inputs: inputs,
        mapInput: (tappedMapRoute: .empty(), droppedPin: .empty(), tappedPin: .empty())
      )

      // Like the card, which binds `next` last. On its own, `next` would keep
      // resubscribing to the shared builder and see its initial value repeatedly.
      viewModel.timeTitle.drive().disposed(by: disposeBag)

      let counter = Counter()
      viewModel.next
        .emit(onNext: { next in
          if case .presentDatePicker = next { counter.value += 1 }
        })
        .disposed(by: disposeBag)
      return counter
    }

  }

}

#endif
