import SwiftData
import SwiftUI

/// The two ways to add a task (DESIGN.md 7.14): Guided, large, and Manual,
/// the form, smaller under it.
struct AddTaskSheet: View {
    @Environment(\.slTheme) private var theme
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a task")
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            SLChoiceButton(title: "Guided", detail: "A few questions, one at a time", tone: .green, minHeight: 84) {
                router.sheet = .guidedTask
            }
            .accessibilityIdentifier("add-guided")
            SLButton(title: "Manual", fillsWidth: true) {
                router.sheet = .manualTask
            }
            .accessibilityHint("The whole form")
            .accessibilityIdentifier("add-manual")
        }
        .padding(.horizontal, theme.metrics.screenMargin)
        .padding(.top, 4)
        .padding(.bottom, 20)
    }
}

/// The guided new task (DESIGN.md 7.14): one question to a page, with an
/// example card that fills in. `GuidedWalk` holds the answers and decides
/// what is asked; this draws the pages.
struct GuidedTaskSheet: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router

    @State private var walk = GuidedWalk.atLaunch
    @State private var showsIcons = false
    @State private var showsColours = false
    @State private var editingSlot: Int?
    @State private var failure: String?
    @State private var turned = ContinuousClock.now
    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    /// Next is not taken again this soon after a page turns: it is in the
    /// same place on every page, and Save on the last, so a double tap
    /// would skip a page or save before the last one is seen.
    private static let turnPause = Duration.milliseconds(350)

    @AccessibilityFocusState private var isHeadingFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if showsIcons {
                SLSheetBar(title: "Icon", leading: "Back", trailing: nil, onLeading: { showsIcons = false })
                IconPickerPage(symbol: $walk.draft.symbol) { showsIcons = false }
            } else {
                SLSheetBar(
                    title: "Step \(walk.number) of \(walk.pages.count)",
                    leading: walk.isFirst ? "Cancel" : "Back",
                    trailing: walk.isFirst ? nil : "Cancel",
                    onLeading: { walk.isFirst ? close() : back() },
                    onTrailing: close
                )
                page
                if let failure {
                    SLNote(failure)
                        .padding(.horizontal, theme.metrics.screenMargin)
                        .padding(.top, 8)
                }
                SLChoiceButton(title: walk.isLast ? "Save" : "Next", tone: .green, action: next)
                    .accessibilityIdentifier("guided-next")
                    .padding(.horizontal, theme.metrics.screenMargin)
                    .padding(.vertical, 10)
            }
        }
        // The button just pressed belongs to the next page now: VoiceOver
        // starts at its question.
        .onChange(of: walk.page) {
            isHeadingFocused = true
            failure = nil
            turned = .now
        }
    }

    private var page: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    GuidedCard(walk: walk, clock: clock)
                        .padding(.horizontal, -5)
                    heading
                    question(proxy)
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // Something required is missing: back to where it says so.
            .onChange(of: walk.refusals) {
                withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo(Self.requiredID) }
            }
        }
        // Each page starts at its top.
        .id(walk.page)
    }

    private static let requiredID = "guided-required"

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(walk.question)
                .font(theme.font(.trackerTitle))
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("guided-question")
                .accessibilityFocused($isHeadingFocused)
            if walk.page.isOptional {
                Text("Optional")
                    .font(theme.font(.secondary).weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
            }
            SLNote(walk.explanation)
        }
        .padding(.horizontal, 4)
    }

    // MARK: The questions

    @ViewBuilder private func question(_ proxy: ScrollViewProxy) -> some View {
        switch walk.page {
        case .name: name
        case .type:
            required {
                choice("Do", "Hold its card when you've done it.", id: "do", isSelected: walk.hasType && walk.draft.kind == .do) { walk.choose(.do) }
                choice("Avoid", "Hold its card when it happens.", id: "avoid", isSelected: walk.hasType && walk.draft.kind == .avoid) { walk.choose(.avoid) }
            }
        case .frequency:
            required {
                ForEach([TaskPeriod.daily, .weekly, .monthly], id: \.self) { period in
                    choice(CardStatusFormatter.periodName(period), nil, id: period.rawValue, isSelected: walk.hasFrequency && walk.draft.period == period) {
                        editingSlot = nil
                        walk.choose(period)
                    }
                }
            }
        case .value: value
        case .goal: goal
        case .time:
            PreferredSlotsGroup(draft: $walk.draft, editingSlot: $editingSlot, proxy: proxy)
        case .rest: rest
        }
    }

    /// Answers of which one must be picked.
    private func required<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 12) { content() }
            .slRequired(isMissing: walk.showsMissing, note: walk.missingNote, refusals: walk.refusals)
            .id(Self.requiredID)
    }

    private func choice(_ title: String, _ detail: String?, id: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        SLChoiceButton(title: title, detail: detail, tone: isSelected ? .blue : .neutral, isSelected: isSelected) {
            withAnimation(.snappy(duration: 0.2), action)
        }
        .accessibilityIdentifier("guided-" + id)
    }

    @ViewBuilder private var name: some View {
        SLGroup("Name") {
            HStack(spacing: 10) {
                TaskIconButton(symbol: walk.draft.symbol) { showsIcons = true }
                SLTextField(placeholder: "Task name", text: $walk.draft.name)
                    .submitLabel(.done)
            }
            SLNote("The icon is optional.")
        }
        .slRequired(isMissing: walk.showsMissing, note: walk.missingNote, refusals: walk.refusals)
        .id(Self.requiredID)
        SLGroup("Category (optional)") {
            CategoryChoices(draft: $walk.draft)
        }
    }

    @ViewBuilder private var value: some View {
        required {
            choice("Yes", "It asks for the number each time.", id: "value-yes", isSelected: walk.hasValue && walk.draft.tracksValue) { walk.chooseValue(true) }
            choice("No", "Just mark it done.", id: "value-no", isSelected: walk.hasValue && !walk.draft.tracksValue) { walk.chooseValue(false) }
        }
        if walk.hasValue && walk.draft.tracksValue {
            SLGroup("The number (optional)") {
                ValueSettings(draft: $walk.draft)
            }
        }
    }

    @ViewBuilder private var goal: some View {
        required {
            ForEach(GuidedGoal.options(for: walk.draft.kind), id: \.self) { option in
                let words = Self.words(for: option)
                choice(words.title, words.detail, id: "goal-" + option.rawValue, isSelected: walk.goal == option) {
                    editingSlot = nil
                    walk.choose(option)
                }
            }
        }
        if walk.goal?.takesNumber == true {
            SLGroup("The number") {
                SLStepper(
                    label: walk.draft.targetLabel,
                    value: Binding(get: { walk.draft.target }, set: {
                        editingSlot = nil
                        walk.draft.setTarget($0)
                    }),
                    range: GuidedWalk.numberRange
                )
            }
        }
    }

    private static func words(for goal: GuidedGoal) -> (title: String, detail: String) {
        switch goal {
        case .exactly: return ("Exactly", "It's done once you reach the number.")
        case .atLeast: return ("At least", "It's done at the number, but you can keep going.")
        case .none: return ("None", "It happened or it didn't.")
        case .upTo: return ("Up to a number", "It's fine until you go over.")
        case .noLimit: return ("No limit", "Just keep count.")
        }
    }

    @ViewBuilder private var rest: some View {
        OnTrackGroup(draft: $walk.draft)
        SLGroup("Colour") {
            ColourChoice(draft: $walk.draft, isOpen: $showsColours)
        }
        ScoringGroup(draft: $walk.draft)
        DetailSectionsGroup(draft: $walk.draft)
        SLGroup("Notes") {
            TaskNotesField(draft: $walk.draft)
        }
    }

    // MARK: Moving

    private func next() {
        guard turned.duration(to: .now) >= Self.turnPause else { return }
        guard walk.isLast else {
            editingSlot = nil
            walk.draft.takeTypedCategory(among: categories.map(\.option))
            walk.next()
            return
        }
        save()
    }

    private func back() {
        editingSlot = nil
        walk.back()
    }

    private func close() { router.sheet = nil }

    private func save() {
        // Not saved twice while the sheet is on its way down.
        guard walk.isReady, router.sheet != nil else { return }
        walk.draft.insert(into: context, now: clock.now)
        do {
            try context.save()
        } catch {
            context.rollback()
            let words = "This could not be saved. Try again."
            failure = words
            AccessibilityNotification.Announcement(words).post()
            return
        }
        router.dataChanged()
        close()
    }
}

extension GuidedWalk {
    /// An empty walk; debug builds can start at a page, for a screenshot.
    static var atLaunch: GuidedWalk {
        var walk = GuidedWalk()
        guard let page = DebugLaunch.guidedPage.flatMap(GuidedPage.init) else { return walk }
        walk.draft.name = "Walk"
        walk.draft.symbol = "figure.walk"
        let answers: [(GuidedPage, (inout GuidedWalk) -> Void)] = [
            (.type, { $0.choose(TaskKind.do) }),
            (.frequency, { $0.choose(TaskPeriod.daily) }),
            (.value, { $0.chooseValue(false) }),
            (.goal, { $0.choose(GuidedGoal.exactly); $0.draft.setTarget(2) }),
            (.time, { _ in }),
        ]
        while walk.page != page {
            let before = walk.page
            answers.first { $0.0 == before }?.1(&walk)
            walk.next()
            if walk.page == before { break }
        }
        if DebugLaunch.guidedNext { walk.next() }
        return walk
    }
}
