import SwiftUI
import UIKit

/// A field that takes one emoji from the system's emoji keyboard: the icon
/// picker's way to use any emoji (DESIGN.md 7.4). It opens the emoji
/// keyboard where the system allows it, and keeps only the last emoji
/// typed (`SLIcon.emoji(inTyped:)`), so it never holds letters or two
/// emoji. Each emoji typed is passed to `onEmoji`.
///
/// Drawn inside a recessed well like `SLTextField`.
struct SLEmojiField: View {
    let placeholder: String
    /// The emoji chosen now, shown in the field.
    var current: String?
    let onEmoji: (String) -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        SLEmojiTextFieldView(
            placeholder: placeholder,
            current: current,
            textColor: UIColor(theme.palette.textPrimary),
            placeholderColor: UIColor(theme.palette.textFaint),
            placeholderSize: theme.typography.scaled(theme.typography.size(for: .body)),
            onEmoji: onEmoji
        )
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background(SLSurface(role: .well))
    }
}

/// The UIKit field inside `SLEmojiField`. SwiftUI's `TextField` cannot ask
/// for the emoji keyboard.
private struct SLEmojiTextFieldView: UIViewRepresentable {
    let placeholder: String
    let current: String?
    let textColor: UIColor
    let placeholderColor: UIColor
    /// The placeholder is written like other fields' text: body size.
    let placeholderSize: CGFloat
    let onEmoji: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onEmoji: onEmoji)
    }

    func makeUIView(context: Context) -> SLEmojiTextField {
        let field = SLEmojiTextField()
        field.borderStyle = .none
        field.backgroundColor = .clear
        field.font = UIFont.systemFont(ofSize: 24)
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartInsertDeleteType = .no
        field.returnKeyType = .done
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.accessibilityLabel = "Emoji"
        field.accessibilityIdentifier = "emoji-field"
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: SLEmojiTextField, context: Context) {
        context.coordinator.onEmoji = onEmoji
        field.textColor = textColor
        field.tintColor = textColor
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: placeholderColor,
                .font: UIFont.systemFont(ofSize: placeholderSize, weight: .medium),
            ]
        )
        if !field.isFirstResponder {
            field.text = current
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var onEmoji: (String) -> Void

        init(onEmoji: @escaping (String) -> Void) {
            self.onEmoji = onEmoji
        }

        /// Keeps only the last emoji typed, and passes it on.
        @objc func changed(_ field: UITextField) {
            // Leave text that is still being composed alone.
            guard field.markedTextRange == nil else { return }
            let emoji = SLIcon.emoji(inTyped: field.text ?? "")
            if field.text != (emoji ?? "") {
                field.text = emoji
            }
            if let emoji {
                onEmoji(emoji)
            }
        }

        /// Starts empty, so the emoji typed is the only one in the field
        /// wherever the caret was put.
        func textFieldDidBeginEditing(_ field: UITextField) {
            field.text = ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return false
        }
    }
}

/// A text field that asks for the emoji keyboard, if the user has it.
final class SLEmojiTextField: UITextField {
    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode
    }
}
