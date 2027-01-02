# AGENTS.md

Guidance for coding agents (Claude Code, Codex, …) when working in this repository.

## Tests

- Run the package tests (TripKitTests and TripKitUITests) through the SwiftPM workspace: `xcodebuild test -workspace .swiftpm/xcode/package.xcworkspace -scheme TripKit-Package -destination 'platform=iOS Simulator,name=<installed device>'`.
- Tests that call the live API read `TRIPGO_API_KEY` from the environment and skip without it.

## Running TripKitUIExample

`Examples/TripKitUIExample` exercises TripKitUI changes in a simulator without building the full TripGo app. Build and run the `TripKitUIExample` scheme as is.

- **API key:** it reads `TRIPGO_API_KEY` from the environment (e.g. `SIMCTL_CHILD_TRIPGO_API_KEY=<key> xcrun simctl launch <udid> com.skedgo.TripKitUIExample`). Without one, Debug builds fall back to a dummy key, so TripGo API requests fail but UI work is fine (Apple's geocoder still fills the home card search); Release builds hit a `preconditionFailure`.
- **Frameworks:** the app embeds `TripKit`, `TripKitAPI`, `TripKitUI` and `TripKitInterApp`. A new framework target it links needs adding to its Embed Frameworks phase too, or the app dies at launch with dyld `Library not loaded`.
- **Scenes:** it uses the UIScene life cycle (`SceneDelegate`, scene manifest in `Info.plist`), which the iOS 27 SDK requires; without it the app fails to launch.
