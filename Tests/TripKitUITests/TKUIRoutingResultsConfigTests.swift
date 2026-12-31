//
//  TKUIRoutingResultsConfigTests.swift
//  TripKitUITests
//

#if canImport(Testing)

import Testing

/// Parent of the suites that depend on the global `TKUIRoutingResultsCard.config`.
/// `.serialized` only covers a suite and what's nested in it, so separate suites
/// would run in parallel and change the configuration under each other.
@Suite(.serialized)
struct TKUIRoutingResultsConfigTests {}

#endif
