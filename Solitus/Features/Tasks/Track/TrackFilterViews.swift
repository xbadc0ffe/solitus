import SwiftData
import SwiftUI

/// The filter button at the top right of Track (DESIGN.md 7.2). A tap
/// steps through the filters, a double tap goes to High priority (or back
/// to All), and a hold opens the filter page. The hold is `SLHoldGesture`,
/// since the button sits in Track's scroll view.
struct TrackFilterButton: View {
    let filter: TrackFilter
    /// "All", "Weekly", "Weekly · Health".
    let name: String
    let onTap: () -> Void
    let onDoubleTap: () -> Void
    let onHold: () -> Void

    @Environment(\.slTheme) private var theme
    @State private var justHeld = false
    @State private var held = 0

    var body: some View {
        let palette = theme.palette
        let isOn = !filter.isAll
        Image(systemName: "line.3.horizontal.decrease")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isOn ? palette.textPrimary : palette.textSecondary)
            .frame(width: 38, height: 38)
            .background(SLSurface(role: isOn ? .raised : .well, cornerRadius: 19))
            .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
            .onTapGesture {
                // Lifting the finger after a hold is not a tap.
                guard !justHeld else { return }
                onTap()
            }
            .gesture(SLHoldGesture(minimumDuration: TrackFilterTiming.holdDuration, onBegan: beginHold, onEnded: endHold))
            .sensoryFeedback(.impact(weight: .medium), trigger: held)
            // Every change of filter is felt (DESIGN.md 7.2).
            .sensoryFeedback(.selection, trigger: filter)
            .accessibilityElement()
            .accessibilityLabel("Filter")
            .accessibilityValue(name)
            .accessibilityHint("Shows the next group of tasks.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
            .accessibilityAction(named: filter == .highPriority ? "Show all" : "Show high priority") { onDoubleTap() }
            .accessibilityAction(named: "Choose filters") { onHold() }
            .accessibilityIdentifier("track-filter")
    }

    private func beginHold() {
        justHeld = true
        held += 1
        onHold()
    }

    private func endHold() {
        Task {
            try? await Task.sleep(for: .seconds(SLHoldTiming.tapGuard))
            justHeld = false
        }
    }
}

/// Under Track's header while a filter is on, so it is never on unseen:
/// its name and how many cards it shows ("Weekly  3 of 10"), and a button
/// back to All. Tapping the name opens the filter page.
struct TrackFilterStrip: View {
    let name: String
    let count: String
    let onOpen: () -> Void
    let onClear: () -> Void

    @Environment(\.slTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = theme.palette
        HStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                    Text(name)
                        .font(theme.font(.body).weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        // Wraps at accessibility text sizes.
                        .lineLimit(theme.dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(SLTypography.minimumTextScale)
                        .contentTransition(.opacity)
                    Text(count)
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.textSecondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .fixedSize()
                }
                .padding(.leading, 14)
                .frame(minHeight: theme.metrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Showing " + name + ", " + count)
            .accessibilityHint("Opens the filter page.")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("track-filter-strip")

            Button(action: onClear) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TrackFilterWording.showAll)
            .accessibilityIdentifier("track-filter-clear")
        }
        .background(SLSurface(role: .raised, cornerRadius: theme.metrics.minTapTarget / 2))
        // A new filter shows with a small pulse: the quick confirmation.
        .keyframeAnimator(initialValue: 1.0, trigger: name) { view, scale in
            view.scaleEffect(scale, anchor: .leading)
        } keyframes: { _ in
            TrackFilterViews.pulse(to: reduceMotion ? 1.0 : TrackFilterViews.pulseScale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum TrackFilterViews {
    /// How far the strip swells when the filter changes. **v1 proposal.**
    static let pulseScale = 1.04
    /// The swell, then the settle back exactly to its size.
    static let pulseRise: TimeInterval = 0.12
    static let pulseSettle: TimeInterval = 0.3

    static func pulse(to scale: Double) -> some Keyframes<Double> {
        KeyframeTrack {
            CubicKeyframe(scale, duration: pulseRise)
            SLKeyframes.settle(duration: pulseSettle)
        }
    }
}

/// The filter page (DESIGN.md 7.2), opened by holding the filter button or
/// tapping the strip: period, category, state, priority, expiring and
/// neglected together, with Clear. Changes show on Track at once, behind
/// the page.
struct TrackFilterSheet: View {
    @Environment(\.slTheme) private var theme
    @Environment(\.appNow) private var now
    @Environment(\.appClock) private var clock
    @Environment(AppRouter.self) private var router

    @Query(filter: #Predicate<TaskItem> { !$0.isArchived }, sort: \TaskItem.sortOrder)
    private var tasks: [TaskItem]
    @Query(sort: \TaskCategory.sortOrder) private var categoryModels: [TaskCategory]
    @Query private var settingsQuery: [AppSettings]
    @AppStorage(AppPreferences.trackFilter, store: AppPreferences.store) private var storedFilter = ""

    var body: some View {
        let calc = TaskCalc(weekStart: settingsQuery.first?.weekStart ?? 1)
        let cards = tasks.map { TrackView.filterCard(for: $0, calc: calc, appDay: clock.appDay, today: now.today) }
        let categories = TrackFilter.categories(categoryModels.map(TrackView.filterCategory), in: cards)
        let filter = TrackFilterMemory.decode(storedFilter, today: now.today).sanitized(categories: categories)
        let shown = filter.apply(cards).count

        VStack(spacing: 0) {
            SLSheetBar(
                title: "Filter",
                leading: "Done",
                trailing: "Clear",
                trailingEnabled: !filter.isAll,
                onLeading: { router.sheet = nil },
                onTrailing: { set(.all) }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                    SLGroup("Repeats") {
                        SLSegmented(
                            options: [(nil, "Any")] + TaskPeriod.allCases.map { (Optional($0), TrackFilterWording.periodName($0)) },
                            selection: binding(filter, \.period)
                        )
                    }
                    if !categories.isEmpty {
                        SLGroup("Category") {
                            SLOptionRow(title: "Any", isSelected: filter.categoryID == nil) {
                                set(with(filter) { $0.categoryID = nil })
                            }
                            ForEach(categories) { category in
                                SLOptionRow(
                                    title: category.name,
                                    dotHex: categoryModels.first { $0.id == category.id }?.colorHex,
                                    isSelected: filter.categoryID == category.id
                                ) {
                                    set(with(filter) { $0.categoryID = category.id })
                                }
                            }
                        }
                    }
                    SLGroup("State") {
                        SLSegmented(
                            options: [(nil, "Any")] + TrackTaskState.allCases.map { (Optional($0), TrackFilterWording.stateName($0)) },
                            selection: binding(filter, \.state)
                        )
                        SLNote(TrackFilterWording.stateNote)
                    }
                    SLGroup("Priority") {
                        SLToggle(label: "High priority only", isOn: binding(filter, \.highPriorityOnly))
                            .accessibilityIdentifier("filter-priority")
                    }
                    SLGroup("Needs attention") {
                        SLToggle(label: "Expiring only", note: TrackFilterWording.expiringNote, isOn: binding(filter, \.expiringOnly))
                            .accessibilityIdentifier("filter-expiring")
                        SLToggle(label: "Neglected only", note: TrackFilterWording.neglectedNote, isOn: binding(filter, \.neglectedOnly))
                            .accessibilityIdentifier("filter-neglected")
                        SLNote(TrackFilterWording.attentionNote)
                    }
                    SLNote("Showing " + TrackFilterWording.count(shown, of: cards.count) + (cards.count == 1 ? " task." : " tasks."))
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("filter-count")
                    SLNote("Track goes back to All at the start of each day.")
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, theme.metrics.screenMargin)
                .padding(.vertical, theme.metrics.panelSpacing)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func binding<Value>(_ filter: TrackFilter, _ path: WritableKeyPath<TrackFilter, Value>) -> Binding<Value> {
        Binding(
            get: { filter[keyPath: path] },
            set: { value in set(with(filter) { $0[keyPath: path] = value }) }
        )
    }

    private func with(_ filter: TrackFilter, _ change: (inout TrackFilter) -> Void) -> TrackFilter {
        var copy = filter
        change(&copy)
        return copy
    }

    private func set(_ filter: TrackFilter) {
        withAnimation(.snappy(duration: 0.3)) {
            storedFilter = TrackFilterMemory.encode(filter, on: now.today)
        }
    }
}
