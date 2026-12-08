import SwiftData
import SwiftUI

/// One task as a card (DESIGN.md 7.2). Progress is the whole card: the fill
/// grows from the left edge.
///
/// Gestures (DESIGN.md 8.1): tap cycles the quick stat, double tap opens the
/// details, a long press logs one. The long press is `SLHoldGesture`, which
/// does not get in the way of scrolling. The Task details screen reuses the card
/// as its tracker (`style: .tracker`), where only the long press applies.
struct TaskCard: View {
    enum Style {
        /// A card in the Track grid.
        case track
        /// The large card at the top of Task details.
        case tracker
    }

    let task: TaskItem
    let rules: TaskRules
    let snapshot: TaskSnapshot
    var style: Style = .track
    var settings: TrackSettings = TrackSettings()
    var onOpen: () -> Void = {}

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router

    /// How far the current hold has advanced toward the next step, 0 to 1.
    @State private var phase = 0.0
    @State private var popCount = 0
    @State private var successCount = 0
    @State private var softCount = 0
    /// Counts down the hold; cancelled if the finger lifts early.
    @State private var holdTimer: Task<Void, Never>?
    /// True from the moment a hold lands until just after the finger lifts.
    @State private var justHeld = false

    private var count: Int { snapshot.periodCount }

    private var shownStat: QuickStat {
        guard style == .track else { return .progress }
        return CardStatusFormatter.shownStat(task.quickStat, rules: rules, streakEmphasis: settings.streakEmphasis)
    }

    private var status: CardStatus {
        CardStatusFormatter.status(rules: rules, snapshot: snapshot, stat: shownStat)
    }

    /// An "exactly N" task at its target takes no more (DESIGN.md 6.2).
    private var canLog: Bool {
        !(rules.kind == .do && rules.goalMode == .exactly && count >= rules.doTarget)
    }

    /// No travel animation with Reduce Motion or with effects switched off
    /// (DESIGN.md 8.2 and 9.5).
    private var animatesHold: Bool {
        !reduceMotion && settings.effectsEnabled
    }

    /// A met card recedes; nothing else dims. The background and the text
    /// dim by different amounts (`SLCardEmphasis`).
    private var emphasis: SLCardEmphasis {
        CardStatusFormatter.emphasis(rules: rules, snapshot: snapshot)
    }

    /// An Avoid card within its limit is outlined in its colour.
    private var border: SLSurfaceBorder {
        CardStatusFormatter.border(rules: rules, snapshot: snapshot)
    }

    /// The category shows only on the larger tracker card, where there is
    /// room for it; Track's cards stay as drawn.
    private var periodLine: String {
        CardStatusFormatter.periodLine(rules.period, category: style == .tracker ? task.category?.name : nil)
    }

    var body: some View {
        let metrics = theme.metrics
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(task.name)
                    .font(theme.font(style == .track ? .cardTitle : .trackerTitle))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(theme.typography.cardTitleMinimumScale)
                if rules.isPriority {
                    // A quiet marker, told by its shape rather than a colour.
                    SLPriorityMark()
                }
            }
            Text(periodLine)
                .font(theme.font(.secondary))
                .foregroundStyle(palette.cardTextSecondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(status.value)
                    .font(theme.font(.status))
                    .foregroundStyle(palette.textPrimary)
                    .contentTransition(.numericText())
                Text(status.caption)
                    .font(theme.font(.secondary))
                    .foregroundStyle(palette.cardTextSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .opacity(emphasis.textOpacity)
        .padding(metrics.innerPadding)
        .frame(
            maxWidth: .infinity,
            minHeight: style == .track ? metrics.cardHeight : metrics.trackerCardHeight,
            alignment: .topLeading
        )
        .background {
            ZStack(alignment: .bottomTrailing) {
                SLSurface(role: .card, border: border)
                fill
                SLIconView(stored: task.symbol, size: 52, tone: .ghost)
                    .padding(.trailing, 10)
                    .padding(.bottom, 8)
            }
            .opacity(emphasis.backgroundOpacity)
            // The task's colour, else its category's (DESIGN.md 7.2). The
            // alert red of a logged Avoid task is not made from the tint and
            // stays red.
            .slTint(task.tintHex)
        }
        .contentShape(shape)
        .keyframeAnimator(initialValue: 1.0, trigger: popCount) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            // The "pop": a brief overshoot when a hold lands.
            KeyframeTrack {
                SpringKeyframe(1.035, duration: 0.12)
                SpringKeyframe(1.0, duration: 0.28)
            }
        }
        // OPEN: 12.7 recognising the double tap delays the single tap
        // slightly. Judge it on a device.
        .onTapGesture(count: 2) {
            if style == .track && !justHeld { onOpen() }
        }
        .onTapGesture {
            if style == .track && !justHeld { cycleStat() }
        }
        .gesture(SLHoldGesture(onBegan: beginHold, onEnded: endHold))
        .sensoryFeedback(.success, trigger: successCount)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: softCount)
        .animation(.easeInOut(duration: 0.2), value: status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CardStatusFormatter.accessibilityLabel(
            name: task.name,
            isPriority: rules.isPriority,
            periodLine: periodLine,
            status: status
        ))
        .accessibilityIdentifier("card-" + task.name)
        .accessibilityAction(named: "Log one") {
            commitHold()
            justHeld = false
        }
        .accessibilityAction(named: "Open details") { onOpen() }
    }

    // MARK: Fill

    /// The layers come from `CardStatusFormatter.fillLayers`; the hold in
    /// progress travels in the layer the next log lands in.
    private var fill: some View {
        let layers = CardStatusFormatter.fillLayers(rules: rules, count: count)
        return ZStack {
            ForEach(layers.indices, id: \.self) { index in
                let layer = layers[index]
                SLFill(
                    fraction: layer.fraction,
                    sections: layer.sections,
                    phase: layer.takesHold ? phase : 0,
                    tone: layer.tone
                )
            }
        }
    }

    // MARK: Gestures

    private func cycleStat() {
        task.quickStat = CardStatusFormatter.nextStat(
            after: shownStat,
            rules: rules,
            streakEmphasis: settings.streakEmphasis
        )
        try? context.save()
    }

    /// While the finger is down the fill advances toward the next step,
    /// fast at first and easing out. When it arrives the entry is saved.
    /// Lifting early drains the fill back and saves nothing.
    private func beginHold() {
        holdTimer?.cancel()
        justHeld = false
        // The finger has already rested for `restTime`; the whole hold
        // takes `holdDuration`.
        let travelTime = max(SweepFill.holdDuration - SLHoldGesture.restTime, 0.1)
        if canLog && animatesHold {
            withAnimation(.easeOut(duration: travelTime)) {
                phase = 1
            }
        }
        holdTimer = Task {
            try? await Task.sleep(for: .seconds(travelTime))
            if !Task.isCancelled {
                commitHold()
            }
        }
    }

    private func endHold() {
        holdTimer?.cancel()
        holdTimer = nil
        if phase != 0 {
            withAnimation(.easeOut(duration: 0.25)) {
                phase = 0
            }
        }
        if justHeld {
            // Lifting the finger after a hold is not a tap.
            Task {
                try? await Task.sleep(for: .seconds(0.35))
                justHeld = false
            }
        }
    }

    /// The hold arrived: save the entry, pop, and play the haptic.
    private func commitHold() {
        holdTimer = nil
        justHeld = true
        let store = EntryStore(context: context, clock: clock, weekStart: settings.weekStart)
        let result = try? store.logOne(for: task)

        // The saved count now covers what the hold was showing.
        var instant = Transaction()
        instant.disablesAnimations = !reduceMotion
        withTransaction(instant) {
            phase = 0
        }

        switch result {
        case .logged:
            successCount += 1
            if animatesHold { popCount += 1 }
            router.dataChanged()
        case .atTarget:
            softCount += 1
        case nil:
            break
        }
    }
}

/// The settings a card needs, as a value, so the card does not query them.
struct TrackSettings: Equatable {
    var weekStart = 1
    var streakEmphasis = true
    var effectsEnabled = true

    init() {}

    init(_ settings: AppSettings?) {
        guard let settings else { return }
        weekStart = settings.weekStart
        streakEmphasis = settings.streakEmphasis
        effectsEnabled = settings.effectsEnabled
    }
}
