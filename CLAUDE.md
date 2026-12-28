# Solitus: rules for Claude Code sessions

Read `docs/DESIGN.md` before changing anything. It is the specification.

- Gate: `scripts/smoke` (needs the Mac; the PC cannot build Swift). On the Mac it also runs as the pre-push hook; see `docs/BUILD_NOTES.md` section 2.
- TODO: `TODO.md` is the one list of pending work. Add an item when it is agreed or reported, and remove it in the change that builds it. The build order, open questions and design notes for later ideas are in `docs/DESIGN.md` sections 11 to 13.
- Docs: `docs/DESIGN.md` (the spec) and `docs/BUILD_NOTES.md` (verified state, commands, what is still unverified).
- Version: `MARKETING_VERSION` in `Solitus.xcodeproj/project.pbxproj`, the same in every target.

## Project

- iOS and iPadOS app. SwiftUI, SwiftData, Swift Charts. Swift 6 language mode, MainActor default isolation.
- Bundle ID `com.badc0ffe.solitus`. App Group `group.com.badc0ffe.solitus`.
- Build number is a `yyyyMMddHHmm` timestamp set by `ship`.
- MIT licence. Repository `xbadc0ffe/solitus`.

## Hard rules

- First-party Apple frameworks only. No third-party packages.
- No network requests, analytics or accounts.
- No force unwraps in shipped code.
- No SwiftUI `Form` or `List`. Build screens from `ScrollView`, stacks and `SLSurface`.
- Never call `.navigationBarBackButtonHidden(true)`.
- The task model is `TaskItem`, never `Task`.
- Views never apply a material, shadow, border or colour directly. Surfaces come from `SLSurface(role:)`, colours from `SLTheme`, progress from an `SLFillEffect`, tilt from an `SLMotionProvider` (DESIGN.md section 4.3).
- Every pop-up page uses `SLSheet` (`.slSheet(item:)`), which is drawn in the view tree and passes the theme, surface style and motion tilt on. A system sheet, if one is ever needed, must be given all three explicitly; system sheets do not inherit custom environment values.
- A long press inside a scroll view uses `SLHoldGesture`, never `.onLongPressGesture`, which can stop the scroll view from scrolling.
- Do not add, remove or rename a stored property of a SwiftData model without a new schema version and a migration stage; TestFlight installs already hold stores of earlier schema versions (`docs/BUILD_NOTES.md` section 4 says which, and what a new version needs).
- "Today" comes from the injectable `AppClock` (`Core/Clock.swift`), never from `Date()` inside a service.
- Do not use SwiftUI's `@Entry` macro; the model class `Entry` shadows it. Declare environment values with an `EnvironmentKey`.
- Calculation services take plain values (`TaskRules`, `TaskHistory`, `[DayKey: Int]`), not SwiftData models. Pure value types and services are marked `nonisolated`.
- Every rule in DESIGN.md section 6 lives in a service with no SwiftUI import and has unit tests (Swift Testing). Form and card logic lives in plain values (`TaskDraft`, `CardStatusFormatter`, `TrendData`) and is unit tested too.
- Gestures and flows are covered by UI tests in `SolitusUITests`. Run them after touching a gesture, the sheet, navigation or the form: `xcodebuild test -scheme SolitusUITests -destination 'platform=iOS Simulator,name=iPhone 17'`.
- Entries are keyed by a `yyyy-MM-dd` string, never by `Date`.
- Use file-system-synchronised groups in the Xcode project so new files need no project edits.

## Working method

- Follow the build order in DESIGN.md section 11.
- Describe the plan before implementing anything not covered by DESIGN.md.
- Do not decide the open questions in DESIGN.md section 12. Implement the stated default and leave a `// OPEN: 12.x` comment.
- Items marked "v1 proposal" keep their numbers as named constants in one place, so they can be tuned.
- The mockups in `design/mockups/` are reference for layout and values. They are not runnable and are not to be ported line by line.

## Mac

- Always upload a new version to TestFlight once it passes all the tests, without asking: this is the owner's standing instruction and replaces the global rule for this project. Run `ship Solitus <version>` from the repository root on the pushed commit, then record the build in `docs/BUILD_NOTES.md` section 8. Screenshots come from the launch arguments in `Solitus/App/DebugLaunch.swift` (listed in `docs/BUILD_NOTES.md` section 2).
