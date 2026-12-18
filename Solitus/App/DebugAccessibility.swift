import SwiftUI

extension View {
    /// Debug builds: the system accessibility settings that launch
    /// arguments name (`-reduceMotion`, `-reduceTransparency`,
    /// `-increaseContrast`, `-boldText`; `DebugLaunch`) as SwiftUI's
    /// environment gives them to every view below, whatever the device's own
    /// settings. Screenshots and UI tests take each setting this way without
    /// changing the simulator for everything else. Release builds: nothing.
    func debugAccessibilityOverrides() -> some View {
        #if DEBUG
        modifier(DebugAccessibilityOverrides())
        #else
        self
        #endif
    }
}

#if DEBUG
private struct DebugAccessibilityOverrides: ViewModifier {
    func body(content: Content) -> some View {
        content
            .transformEnvironment(\._accessibilityReduceMotion) { if DebugLaunch.reduceMotion { $0 = true } }
            .transformEnvironment(\._accessibilityReduceTransparency) { if DebugLaunch.reduceTransparency { $0 = true } }
            .transformEnvironment(\._colorSchemeContrast) { if DebugLaunch.increaseContrast { $0 = .increased } }
            .transformEnvironment(\.legibilityWeight) { if DebugLaunch.boldText { $0 = .bold } }
            .task {
                guard let delay = DebugLaunch.dumpAccessibility else { return }
                try? await Task.sleep(for: .seconds(delay))
                AccessibilityDump.write(to: FileManager.default.temporaryDirectory.appending(path: "a11y-dump.txt"))
            }
    }
}
#endif
