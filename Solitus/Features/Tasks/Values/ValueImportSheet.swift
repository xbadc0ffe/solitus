import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Importing a value task's past readings from a CSV file or pasted rows
/// (DESIGN.md 7.10, Import). Opened from Task details.
///
/// Three steps in one sheet: where the rows come from; a preview of what
/// was understood, with any question the file leaves open; then Import,
/// which writes everything in one save and returns to Task details, where
/// Undo import takes it back. The wording is `ValueImportPreview`; reading
/// is `ValueImportFile`; writing is `EntryStore.importValues`.
struct ValueImportSheet: View {
    let task: TaskItem
    let clock: any AppClock

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    @State private var text = DebugLaunch.importText ?? ""
    @State private var file: ValueImportFile?
    @State private var choices: ValueImportChoices?
    @State private var preview: ValueImportPreview?
    @State private var failure: String?
    @State private var isReading = false
    @State private var showsPicker = false
    @FocusState private var textFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let preview, let file, let choices {
                SLSheetBar(
                    title: "Import values",
                    leading: "Back",
                    trailing: "Import",
                    trailingEnabled: canImport(file: file, choices: choices, preview: preview),
                    onLeading: back,
                    onTrailing: { save(preview) }
                )
                ScrollView {
                    previewContent(preview, file: file, choices: choices)
                        .padding(.horizontal, theme.metrics.screenMargin)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            } else {
                SLSheetBar(title: "Import values", leading: "Cancel", trailing: nil, onLeading: { router.sheet = nil })
                ScrollView {
                    source
                        .padding(.horizontal, theme.metrics.screenMargin)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .fileImporter(
            isPresented: $showsPicker,
            allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .delimitedText, .plainText, .text]
        ) { result in
            switch result {
            case .success(let url):
                readFile(url)
            case .failure:
                failure = "The file could not be opened."
            }
        }
        .task {
            if DebugLaunch.importText != nil {
                read(text)
            }
        }
    }

    // MARK: Source

    private var source: some View {
        let palette = theme.palette
        return VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
            SLNote("Bring in past readings of \(task.name) from a CSV file, as spreadsheets and health apps export them, or paste the rows. Each row needs a date and a value; other columns are left out. Nothing is written until you have seen what was read.")
                .padding(.horizontal, 4)

            SLButton(title: "Choose a file", symbol: "doc", fillsWidth: true) {
                failure = nil
                showsPicker = true
            }
            .accessibilityIdentifier("import-file")

            SLGroup("Or paste rows") {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Date, value\n2024-03-02, 186.4\n2024-03-09, 185.9")
                            .font(theme.font(.body).monospaced())
                            .foregroundStyle(palette.textFaint)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .accessibilityHidden(true)
                    }
                    TextEditor(text: $text)
                        .font(theme.font(.body).monospaced())
                        .foregroundStyle(palette.textPrimary)
                        .tint(palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($textFocused)
                        .accessibilityLabel("Rows to import")
                        .accessibilityIdentifier("import-text")
                }
                .frame(minHeight: 150)
                .padding(8)
                .background(SLSurface(role: .well))

                SLButton(title: isReading ? "Reading…" : "Read the rows", symbol: "text.magnifyingglass", fillsWidth: true) {
                    textFocused = false
                    read(text)
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isReading)
                .accessibilityIdentifier("import-read")
            }

            if let failure {
                SLNote(failure)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("import-failure")
            }
        }
    }

    // MARK: Preview

    private func previewContent(_ preview: ValueImportPreview, file: ValueImportFile, choices: ValueImportChoices) -> some View {
        let palette = theme.palette
        // Until the date question is answered, most dates mean nothing yet.
        let waiting = file.asksDateOrder && choices.dateOrder == nil
        return VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
            VStack(alignment: .leading, spacing: 4) {
                Text(waiting ? preview.waitingHeadline : preview.headline)
                    .font(theme.font(.largeNumber))
                    .foregroundStyle(palette.textPrimary)
                if waiting {
                    Text("The dates are read once you say how they are written.")
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textSecondary)
                } else if let span = preview.span {
                    Text(span)
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textSecondary)
                }
                if !waiting, let range = preview.range {
                    Text(range)
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .padding(theme.metrics.innerPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SLSurface(role: .panel))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("import-summary")

            if let example = file.ambiguousExample, file.impliedOrder == nil {
                SLGroup("Dates") {
                    SLNote(ValueImportPreview.dateQuestion(example: example))
                    ForEach(ImportDateOrder.allCases, id: \.self) { order in
                        SLOptionRow(
                            title: ValueImportPreview.dateChoice(order, example: example, calendar: clock.calendar),
                            isSelected: choices.dateOrder == order
                        ) {
                            choose { $0.dateOrder = order }
                        }
                        .accessibilityIdentifier("import-order-" + order.rawValue)
                    }
                }
            }

            if file.valueColumns.count > 1 {
                SLGroup("Values from") {
                    ForEach(file.valueColumns) { column in
                        SLOptionRow(title: column.title, isSelected: choices.valueColumn == column.index) {
                            choose { $0.valueColumn = column.index }
                        }
                    }
                }
            }

            if !waiting {
                details(preview, choices: choices)
            }

            SLNote(waiting ? "Choose how the dates are written to go on." : preview.actionSummary)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("import-action")

            if let failure {
                SLNote(failure)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// What was read, once it can be: the first and last readings, days
    /// already logged, notes and rows passed over.
    @ViewBuilder
    private func details(_ preview: ValueImportPreview, choices: ValueImportChoices) -> some View {
        let palette = theme.palette
        if !preview.samples.isEmpty {
            SLGroup(preview.samplesSkipMiddle ? "First and last" : "Readings") {
                VStack(spacing: 8) {
                    ForEach(Array(preview.samples.enumerated()), id: \.offset) { index, reading in
                        if preview.samplesSkipMiddle && index == 3 {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.textFaint)
                                .frame(maxWidth: .infinity)
                                .accessibilityHidden(true)
                        }
                        HStack {
                            Text(preview.sampleDate(reading))
                                .foregroundStyle(palette.textSecondary)
                            Spacer()
                            Text(preview.sampleValue(reading))
                                .foregroundStyle(palette.textPrimary)
                                .monospacedDigit()
                        }
                        .font(theme.font(.body))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .accessibilityIdentifier("import-samples")
        }

        if let conflict = preview.conflictLine {
            SLGroup("Days already logged") {
                SLNote(conflict)
                SLOptionRow(title: "Keep the values in \(task.name)", isSelected: !choices.replacesExisting) {
                    choose { $0.replacesExisting = false }
                }
                .accessibilityIdentifier("import-keep")
                SLOptionRow(title: "Use the file's values", isSelected: choices.replacesExisting) {
                    choose { $0.replacesExisting = true }
                }
                .accessibilityIdentifier("import-replace")
            }
        }

        ForEach(preview.notes, id: \.self) { note in
            SLNote(note)
                .padding(.horizontal, 4)
        }

        if let title = preview.skippedTitle {
            SLGroup(title) {
                ForEach(preview.skippedLines, id: \.self) { line in
                    SLNote(line)
                }
            }
            .accessibilityIdentifier("import-skipped")
        }
    }

    private func canImport(file: ValueImportFile, choices: ValueImportChoices, preview: ValueImportPreview) -> Bool {
        if file.asksDateOrder && choices.dateOrder == nil {
            return false
        }
        return !preview.plan.writes.isEmpty
    }

    // MARK: Actions

    private func readFile(_ url: URL) {
        let opened = url.startAccessingSecurityScopedResource()
        defer {
            if opened { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            failure = "The file could not be read."
            return
        }
        read(ValueImportText.decode(data))
    }

    /// Reads the rows away from the main thread: a file of years of daily
    /// readings is thousands of rows.
    private func read(_ source: String) {
        let name = task.name
        let unit = task.unit
        failure = nil
        isReading = true
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                ValueImportFile.read(source, taskName: name, unit: unit)
            }.value
            isReading = false
            switch result {
            case .success(let read):
                guard let column = read.valueColumns.first else { return }
                file = read
                choices = ValueImportChoices(valueColumn: column.index, dateOrder: nil)
                refresh()
            case .failure(let problem):
                failure = problem.message
            }
        }
    }

    private func choose(_ change: (inout ValueImportChoices) -> Void) {
        guard var current = choices else { return }
        change(&current)
        choices = current
        refresh()
    }

    /// Works out the readings and the plan again after a choice.
    private func refresh() {
        guard let file, let choices else {
            preview = nil
            return
        }
        let appDay = clock.appDay
        let rules = task.rules(in: appDay)
        let readings = file.readings(choices, appDay: appDay, today: clock.today)
        let values = task.dayValues
        let plan = ValueImportPlan.make(
            readings.readings,
            counts: task.dayCounts,
            values: values,
            createdDay: rules.createdDay,
            places: task.valueDecimals,
            replaces: choices.replacesExisting
        )
        let column = file.valueColumns.count > 1
            ? file.valueColumns.first { $0.index == choices.valueColumn }?.title
            : nil
        preview = ValueImportPreview(
            readings: readings,
            plan: plan,
            format: task.valueFormat,
            taskName: task.name,
            createdDay: rules.createdDay,
            latest: ValueStats.latest(in: values, onOrBefore: clock.today)?.value,
            fileUnit: file.unit(of: choices.valueColumn),
            columnTitle: column,
            calendar: clock.calendar,
            otherTaskRows: file.otherTaskRows
        )
    }

    private func back() {
        file = nil
        choices = nil
        preview = nil
        failure = nil
    }

    private func save(_ preview: ValueImportPreview) {
        let store = EntryStore(context: context, clock: clock)
        do {
            let receipt = try store.importValues(preview.plan, into: task)
            router.lastImport = receipt
            router.dataChanged()
            router.sheet = nil
        } catch {
            failure = "The readings could not be saved, so nothing was imported. Try again."
        }
    }
}
