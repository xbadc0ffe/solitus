#if DEBUG
import UIKit

/// Debug builds: writes the accessibility elements VoiceOver can reach, in
/// the order it reaches them, to `a11y-dump.txt` in the app's temporary
/// folder (`-dumpAccessibility 3`: three seconds after launch). XCTest's
/// own tree also lists the parts of a combined element and what a sheet
/// hides, so it cannot say what VoiceOver hears; this walks UIKit's
/// accessibility containers the way VoiceOver does: hidden subtrees are
/// skipped, an element's children are not visited, and a modal view hides
/// its siblings.
enum AccessibilityDump {
    static func write(to url: URL) {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden }
        var lines: [String] = []
        for window in windows {
            visit(window, lines: &lines)
        }
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func visit(_ object: NSObject, lines: inout [String]) {
        if object.accessibilityElementsHidden { return }
        if let view = object as? UIView, view.isHidden || view.alpha < 0.01 { return }
        if object.isAccessibilityElement {
            lines.append(describe(object))
            return
        }
        var children = Self.children(of: object)
        // A modal element hides its siblings from VoiceOver.
        if let modal = children.last(where: { $0.accessibilityViewIsModal }) {
            children = [modal]
        }
        for child in children {
            visit(child, lines: &lines)
        }
    }

    private static func children(of object: NSObject) -> [NSObject] {
        if let elements = object.accessibilityElements as? [NSObject] {
            return elements
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound && count > 0 {
            return (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
        }
        // Plain views list no order of their own; UIKit then reads their
        // subviews by place, top to bottom and left to right (so a
        // navigation bar, added last, is still read first).
        if let view = object as? UIView {
            return view.subviews.sorted { a, b in
                let fa = a.accessibilityFrame, fb = b.accessibilityFrame
                if abs(fa.minY - fb.minY) > 1 { return fa.minY < fb.minY }
                return fa.minX < fb.minX
            }
        }
        return []
    }

    private static func describe(_ element: NSObject) -> String {
        var parts = ["'\(element.accessibilityLabel ?? "")'"]
        if let value = element.accessibilityValue, !value.isEmpty { parts.append("value '\(value)'") }
        let traits = traitNames(element.accessibilityTraits)
        if !traits.isEmpty { parts.append("[" + traits.joined(separator: ",") + "]") }
        if let hint = element.accessibilityHint, !hint.isEmpty { parts.append("hint '\(hint)'") }
        if let actions = element.accessibilityCustomActions, !actions.isEmpty {
            parts.append("actions " + actions.map { "'\($0.name)'" }.joined(separator: ", "))
        }
        if let identifier = (element as? UIAccessibilityIdentification)?.accessibilityIdentifier, !identifier.isEmpty {
            parts.append("id \(identifier)")
        }
        let frame = element.accessibilityFrame
        parts.append(String(format: "@%.0f,%.0f %.0fx%.0f", frame.minX, frame.minY, frame.width, frame.height))
        return parts.joined(separator: " ")
    }

    private static func traitNames(_ traits: UIAccessibilityTraits) -> [String] {
        let names: [(UIAccessibilityTraits, String)] = [
            (.button, "button"), (.link, "link"), (.header, "header"), (.selected, "selected"),
            (.adjustable, "adjustable"), (.image, "image"), (.staticText, "text"), (.notEnabled, "disabled"),
            (.updatesFrequently, "updates"), (.searchField, "search"), (.tabBar, "tabBar"),
            (.summaryElement, "summary"), (.allowsDirectInteraction, "direct"), (.causesPageTurn, "pageTurn"),
            (.playsSound, "sound"), (.startsMediaSession, "media"), (.keyboardKey, "key"),
        ]
        return names.filter { traits.contains($0.0) }.map(\.1)
    }
}
#endif
