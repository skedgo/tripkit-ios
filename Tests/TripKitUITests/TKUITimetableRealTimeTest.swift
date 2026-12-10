//
//  TKUITimetableRealTimeTest.swift
//  TripKitUITests
//

#if canImport(Testing)

import Testing

import RxSwift

@testable import TripKitUI

@MainActor
struct TKUITimetableRealTimeTest {

  /// The departures arrive after the timetable starts polling, so that first poll mustn't wait a whole interval.
  @Test func pollsOnceDeparturesArrive() {
    let departures = PublishSubject<[Int]>()
    var polled: [[Int]] = []
    let disposeBag = DisposeBag()
    TKUITimetableViewModel.realTimeTriggers(for: departures, every: .seconds(30), scheduler: MainScheduler.instance)
      .subscribe(onNext: { polled.append($0) })
      .disposed(by: disposeBag)

    departures.onNext([1, 2])
    #expect(polled == [[1, 2]])

    // More departures, e.g. when scrolling, wait for the next interval
    departures.onNext([1, 2, 3])
    #expect(polled == [[1, 2]])
  }

  /// When the timetable reappears, the departures are already there.
  @Test func pollsRightAwayWithExistingDepartures() {
    let departures = BehaviorSubject<[Int]>(value: [1, 2])
    var polled: [[Int]] = []
    let disposeBag = DisposeBag()
    TKUITimetableViewModel.realTimeTriggers(for: departures, every: .seconds(30), scheduler: MainScheduler.instance)
      .subscribe(onNext: { polled.append($0) })
      .disposed(by: disposeBag)

    #expect(polled == [[1, 2]])
  }

}

#endif
