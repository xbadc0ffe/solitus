import SwiftUI

/// The end of the walk (DESIGN.md 7.13): what was imported, each with Undo,
/// and what was not, each with Bring back.
struct HistoryEndPage: View {
    struct Imported: Identifiable {
        let id: String
        let title: String
        let detail: String
    }

    struct Left: Identifiable {
        let id: String
        let title: String
        let detail: String
    }

    let imported: [Imported]
    let left: [Left]
    let onUndo: (String) -> Void
    let onBringBack: ([String]) -> Void
    let onDone: () -> Void
    let onNewFile: () -> Void

    @Environment(\.slTheme) private var theme
    @State private var asksForNewFile = false

    var body: some View {
        VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
            SLNote(summary)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("history-end")
            VStack(spacing: 12) {
                SLChoiceButton(title: "Done", tone: .green, action: onDone)
                    .accessibilityIdentifier("history-close")
                // Above the list, which can be long.
                if left.count > 1 {
                    SLChoiceButton(title: "Go Through the \(left.count) Not Imported Again", tone: .yellow) { onBringBack(left.map(\.id)) }
                        .accessibilityIdentifier("history-back-all")
                }
            }
            if !left.isEmpty {
                SLGroup("Not imported") {
                    ForEach(left) { item in
                        row(item.title, item.detail, "Bring back", id: "history-back-" + item.title) { onBringBack([item.id]) }
                    }
                }
            }
            if !imported.isEmpty {
                SLGroup("Imported") {
                    ForEach(imported) { item in
                        row(item.title, item.detail, "Undo", id: "history-undo-" + item.title) { onUndo(item.id) }
                    }
                }
            }
            SLButton(title: "Import a different file…", symbol: "doc", fillsWidth: true) {
                if imported.isEmpty { onNewFile() } else { asksForNewFile = true }
            }
            .accessibilityIdentifier("history-new-file")
        }
        .alert("Import a different file?", isPresented: $asksForNewFile) {
            Button("Cancel", role: .cancel) {}
            Button("Choose a File", action: onNewFile)
        } message: {
            Text("What you imported from this file stays in your tasks. Once the new file opens, you can no longer undo it here.")
        }
    }

    private var summary: String {
        let done = HistoryWording.count(imported.count, "task", "tasks") + " imported"
        return left.isEmpty ? done + ". That is everything in the file." : done + ", \(left.count.formatted()) not imported."
    }

    private func row(_ title: String, _ detail: String, _ action: String, id: String, perform: @escaping () -> Void) -> some View {
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
            Text(detail)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        let button = SLButton(title: action, action: perform)
            .accessibilityLabel("\(action) \(title)")
            .accessibilityIdentifier(id)
        return Group {
            if theme.dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { text; button }
            } else {
                HStack(spacing: 10) {
                    text
                    Spacer(minLength: 4)
                    button.fixedSize()
                }
            }
        }
    }
}
