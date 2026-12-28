import SwiftData
import SwiftUI

/// Erase data (DESIGN.md 7.8), opened from the Data group in Settings.
///
/// The first page suggests exporting a CSV and offers two choices: erase
/// history (keep tasks) or erase everything (keep settings). Each choice
/// opens a second page that names what will be lost and how much of it,
/// and what stays. Only holding the button there until it fills erases.
struct EraseDataSheet: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router

    @Query(sort: \TaskItem.sortOrder) private var tasks: [TaskItem]

    private enum Step: Equatable {
        case choose
        case confirm(EraseScope)
        case done(EraseScope, erased: EraseCounts)
    }

    @State private var step: Step = .choose
    @State private var counts = EraseCounts()
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            SLSheetBar(title: "Erase data", leading: leadingTitle, trailing: nil, onLeading: leadingAction)
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    switch step {
                    case .choose:
                        choices
                    case .confirm(let scope):
                        confirmation(scope)
                    case .done(let scope, let erased):
                        finished(scope, erased: erased)
                    }
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .task { refreshCounts() }
    }

    // MARK: Pages

    @ViewBuilder
    private var choices: some View {
        let file = CSVFile(tasks: tasks, appDay: clock.appDay)
        SLGroup("Before you erase") {
            SLNote(EmptyStates.eraseExportNote(rows: file.rows))
            ShareLink(item: file, preview: SharePreview("Solitus export")) {
                SLButtonLabel(title: "Export CSV", symbol: "square.and.arrow.up", fillsWidth: true)
            }
            .buttonStyle(.plain)
            .disabled(file.rows == 0)
        }
        choice(.history)
        choice(.everything)
    }

    private func choice(_ scope: EraseScope) -> some View {
        SLGroup(EraseWording.title(scope)) {
            SLNote(EraseWording.summary(scope, counts))
            SLButton(title: EraseWording.title(scope) + "…", symbol: "trash", tone: .destructive, fillsWidth: true) {
                refreshCounts()
                failure = nil
                withAnimation(.snappy(duration: 0.2)) { step = .confirm(scope) }
            }
            .disabled(!EraseWording.hasAnything(scope, counts))
        }
    }

    @ViewBuilder
    private func confirmation(_ scope: EraseScope) -> some View {
        Text(EraseWording.question(scope))
            .font(theme.font(.header))
            .foregroundStyle(theme.palette.textPrimary)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
        SLGroup("This deletes") {
            ForEach(EraseWording.losses(scope, counts), id: \.self) { line in
                bullet(line, symbol: "minus.circle", isLoss: true)
            }
        }
        SLGroup("This keeps") {
            ForEach(EraseWording.keeps(scope, counts), id: \.self) { line in
                bullet(line, symbol: "checkmark.circle", isLoss: false)
            }
        }
        SLNote(EraseWording.consequence(scope))
            .padding(.horizontal, 4)
        SLHoldButton(title: EraseWording.holdTitle(scope), symbol: "trash") {
            erase(scope)
        }
        if let failure {
            SLNote(failure)
                .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func finished(_ scope: EraseScope, erased: EraseCounts) -> some View {
        SLGroup(scope == .history ? "History erased" : "Everything erased") {
            SLNote(EraseWording.done(scope, erased: erased))
            SLButton(title: "Done", fillsWidth: true) {
                router.sheet = nil
            }
        }
    }

    private func bullet(_ text: String, symbol: String, isLoss: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isLoss ? theme.palette.alertText : theme.palette.textSecondary)
                .accessibilityHidden(true)
            Text(text)
                .font(theme.font(.body))
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Actions

    private var leadingTitle: String {
        switch step {
        case .choose: return "Cancel"
        case .confirm: return "Back"
        case .done: return "Close"
        }
    }

    private func leadingAction() {
        switch step {
        case .confirm:
            withAnimation(.snappy(duration: 0.2)) { step = .choose }
        case .choose, .done:
            router.sheet = nil
        }
    }

    private func refreshCounts() {
        counts = (try? DataEraser(context: context, clock: clock).counts()) ?? EraseCounts()
    }

    private func erase(_ scope: EraseScope) {
        // Only the confirmation page for this scope may erase.
        guard step == .confirm(scope) else { return }
        do {
            let erased = try DataEraser(context: context, clock: clock).erase(scope)
            // Rebuilds the pending reminders from what is left: none after
            // erasing everything.
            router.lastImport = nil
            // An undo would bring back days that were just erased.
            HistorySessionStore.app.forgetReceipts()
            router.dataChanged()
            refreshCounts()
            withAnimation(.snappy(duration: 0.2)) { step = .done(scope, erased: erased) }
        } catch {
            context.rollback()
            failure = "Nothing was erased: \(error.localizedDescription)"
        }
    }
}
