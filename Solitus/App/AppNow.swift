import SwiftUI

// The clock and "now" in the environment. `RootView` sets both: the clock
// carries the day start from the settings, and `AppNow` is refreshed every
// minute, at the day start, and whenever the app comes forward
// (DESIGN.md 8.4). The defaults below serve views shown outside the root
// view, such as previews.

private struct AppNowKey: EnvironmentKey {
    static let defaultValue = AppNow(clock: SystemClock(dayStart: .midnight))
}

private struct AppClockKey: EnvironmentKey {
    static let defaultValue: any AppClock = SystemClock(dayStart: .midnight)
}

extension EnvironmentValues {
    /// The app's day and the time on the clock (`AppNow`).
    var appNow: AppNow {
        get { self[AppNowKey.self] }
        set { self[AppNowKey.self] = newValue }
    }

    /// The injectable clock (DESIGN.md section 6), with the app's day.
    var appClock: any AppClock {
        get { self[AppClockKey.self] }
        set { self[AppClockKey.self] = newValue }
    }
}
