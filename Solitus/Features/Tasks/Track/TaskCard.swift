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
    /// Keeps a card that has just been completed at full strength until
    /// Track has moved it to its place (DESIGN.md 7.2).
    var holdsDim = false
    /// Lifted off the page while Track moves it over other cards.
    var isLifted = false
    var onOpen: () -> Void = {}
    /// A hold began (true) or ended (false) on this card.
    var onHoldChange: (Bool) -> Void = { _ in }
    /// A hold landed one.
    var onLanded: () -> Void = {}

    @Environment(\.slTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.appClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router

    /// How far the current hold has advanced toward the next step, 0 to 1.
    @State private var phase = 0.0
    @State private var popCount = 0
    @State private var popScale = SLHoldTiming.popScale
    /// The last landing's feel; each new one plays its haptic.
    @State private var landing: HoldLanding?
    /// The press in progress, from the finger resting to its lift.
    @State private var hold: HoldSequence?
    /// Counts down the current fill or pause; cancelled when the finger lifts.
    @State private var holdTimer: Task<Void, Never>?
    /// True from the moment a hold lands until just after the finger lifts.
    @State private var justHeld = false
    /// Whether a finger is on the card: a value task's hold outlives the
    /// lift while its number is asked for (DESIGN.md 7.10).
    @State private var fingerDown = false

    private var count: Int { snapshot.periodCount }

    private var shownStat: QuickStat {
        guard style == .track else { return .progress }
        return CardStatusFormatter.shownStat(task.quickStat, rules: rules, snapshot: snapshot, streakEmphasis: settings.streakEmphasis)
    }

    private var status: CardStatus {
        CardStatusFormatter.status(rules: rules, snapshot: snapshot, stat: shownStat, valueFormat: task.valueFormat)
    }

    /// No travel animation with Reduce Motion or with effects switched off
    /// (DESIGN.md 8.2 and 9.5).
    private var animatesHold: Bool {
        !reduceMotion && settings.effectsEnabled
    }

    /// A met card recedes; nothing else dims. The background and the text
    /// dim by different amounts (`SLCardEmphasis`). On Track the dim waits
    /// until a completed card has settled in its new place.
    private var emphasis: SLCardEmphasis {
        holdsDim ? .normal : CardStatusFormatter.emphasis(rules: rules, snapshot: snapshot)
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
            // A caption with a shorter form uses it where the whole one
            // does not fit (a 375-point phone).
            ViewThatFits(in: .horizontal) {
                statusLine(caption: status.caption)
                if let short = status.shortCaption {
                    statusLine(caption: short)
                }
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
                SLSurface(role: .card, border: border, lift: isLifted ? 1 : 0)
                    .animation(.easeInOut(duration: TrackMotion.liftRise), value: isLifted)
                fill
                    // With motion off nothing travels: each new count's
                    // fill cross-fades in, a step at a time (DESIGN.md 8.2).
                    .id(animatesHold ? 0 : count)
                    .transition(.opacity)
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
            // The "pop": a brief overshoot when a hold lands, a little
            // larger for the landing that completes the task.
            KeyframeTrack {
                SpringKeyframe(popScale, duration: 0.12)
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
        .sensoryFeedback(trigger: landing) { _, new in
            new.map { TaskCard.haptic(for: $0.feel) }
        }
        // A hold in progress must not log after the card has left the
        // screen (another finger on a tab, say).
        .onDisappear(perform: abandonHold)
        .animation(.easeInOut(duration: 0.2), value: status)
        .animation(.easeInOut(duration: TrackMotion.dimDuration), value: emphasis)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CardStatusFormatter.accessibilityLabel(
            name: task.name,
            isPriority: rules.isPriority,
            periodLine: periodLine,
            status: status,
            progress: shownStat == .value ? CardStatusFormatter.progress(rules: rules, snapshot: snapshot) : nil
        ))
        .accessibilityIdentifier("card-" + task.name)
        .accessibilityAction(named: "Log one") {
            // A value task asks for its number first, as a hold does.
            if HoldSequence(rules: rules, count: count).asksForValue {
                askForValue()
                return
            }
            // VoiceOver logs one directly, with no hold to continue.
            let outcome = logOne()
            switch outcome {
            case .logged(let periodCount):
                play(HoldFeel.landing(rules: rules, count: periodCount, number: 1))
            case .atTarget:
                play(.atTarget)
            case .failed:
                break
            }
            justHeld = false
        }
        .accessibilityAction(named: "Open details") { onOpen() }
    }

    /// The status, large, with its caption beside it.
    private func statusLine(caption: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(status.value)
                .font(theme.font(.status))
                .foregroundStyle(theme.palette.textPrimary)
                .contentTransition(.numericText())
            Text(caption)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.cardTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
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
            snapshot: snapshot,
            streakEmphasis: settings.streakEmphasis
        )
        try? context.save()
    }

    /// The finger has rested: a press begins. `HoldSequence` decides what
    /// follows; this view only performs its effects (DESIGN.md 8.2).
    private func beginHold() {
        // A value still being asked for belongs to the hold before.
        guard hold?.isAsking != true else { return }
        holdTimer?.cancel()
        justHeld = false
        fingerDown = true
        var sequence = HoldSequence(rules: rules, count: count)
        let effects = sequence.begin()
        hold = sequence
        onHoldChange(true)
        perform(effects)
    }

    /// The finger lifted, or moved far enough to be a scroll. What has
    /// landed stays; a section in progress drains back.
    private func endHold() {
        fingerDown = false
        if hold?.isAsking == true {
            // The value sheet is up: the card keeps its section full and
            // Track keeps still until the sheet answers.
            return
        }
        holdTimer?.cancel()
        holdTimer = nil
        if var sequence = hold {
            let effects = sequence.lift()
            hold = nil
            perform(effects)
            onHoldChange(false)
        }
        if justHeld {
            // Lifting the finger after a hold is not a tap.
            Task {
                try? await Task.sleep(for: .seconds(SLHoldTiming.tapGuard))
                justHeld = false
            }
        }
    }

    private func abandonHold() {
        holdTimer?.cancel()
        holdTimer = nil
        if hold != nil {
            hold = nil
            onHoldChange(false)
        }
        phase = 0
    }

    /// Passes an event to the press in progress and performs what it
    /// returns. Does nothing once the finger has lifted.
    private func send(_ event: (inout HoldSequence) -> [HoldEffect]) {
        guard var sequence = hold else { return }
        let effects = event(&sequence)
        hold = sequence
        perform(effects)
    }

    private func perform(_ effects: [HoldEffect]) {
        for effect in effects {
            switch effect {
            case .fill(let seconds, let travels, let token):
                // With Reduce Motion or effects off the section does not
                // travel; it appears when it lands, with a cross-fade.
                if travels && animatesHold {
                    withAnimation(.easeOut(duration: seconds)) {
                        phase = 1
                    }
                }
                holdTimer = Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    if !Task.isCancelled {
                        send { $0.arrived(token: token) }
                    }
                }
            case .log:
                let outcome = logOne()
                send { $0.landed(outcome) }
            case .ask:
                askForValue()
            case .settle:
                // The saved count now covers what the hold was showing.
                var instant = Transaction()
                instant.disablesAnimations = !reduceMotion
                withTransaction(instant) {
                    phase = 0
                }
            case .feel(let feel):
                play(feel)
            case .pause(let seconds, let token):
                holdTimer = Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    if !Task.isCancelled {
                        send { $0.pauseEnded(token: token) }
                    }
                }
            case .drain:
                if phase != 0 {
                    withAnimation(.easeOut(duration: SLHoldTiming.drain)) {
                        phase = 0
                    }
                }
            }
        }
    }

    // MARK: Value tasks

    /// Opens the value sheet (DESIGN.md 7.10). The sheet logs the reading
    /// and answers here.
    private func askForValue() {
        justHeld = true
        router.sheet = .enterValue(ValueEntryRequest(task: task, weekStart: settings.weekStart) { result in
            answered(result)
        })
    }

    /// The value sheet's answer. Saved, the section lands as any log does
    /// (the haptic and pop at once, under the sheet going down); cancelled,
    /// it drains back as an early lift would. Track keeps the card where it
    /// is until the sheet has gone, then lets it move.
    private func answered(_ result: ValueEntryResult) {
        let outcome: HoldOutcome?
        switch result {
        case .saved(let saved): outcome = saved
        case .cancelled: outcome = nil
        }
        if hold?.isAsking == true {
            send { $0.answered(outcome) }
        } else if let outcome {
            // VoiceOver's "Log one": there is no hold to land.
            switch outcome {
            case .logged(let periodCount): play(HoldFeel.landing(rules: rules, count: periodCount, number: 1))
            case .atTarget: play(.atTarget)
            case .failed: break
            }
        }
        let landed: Bool
        if case .logged = outcome { landed = true } else { landed = false }
        Task {
            if landed {
                try? await Task.sleep(for: .seconds(SLSheetTiming.duration))
                onLanded()
            }
            justHeld = false
            if !fingerDown, hold != nil {
                hold = nil
                onHoldChange(false)
            }
        }
    }

    /// Saves one for today.
    private func logOne() -> HoldOutcome {
        justHeld = true
        let store = EntryStore(context: context, clock: clock, weekStart: settings.weekStart)
        switch try? store.logOne(for: task) {
        case .logged(let periodCount):
            onLanded()
            router.dataChanged()
            return .logged(periodCount: periodCount)
        case .atTarget:
            return .atTarget
        case nil:
            return .failed
        }
    }

    /// A landing's haptic, and its pop unless motion is off.
    private func play(_ feel: HoldFeel) {
        landing = HoldLanding(number: (landing?.number ?? 0) + 1, feel: feel)
        if feel.pops && animatesHold {
            popScale = feel == .complete ? SLHoldTiming.completePopScale : SLHoldTiming.popScale
            popCount += 1
        }
    }

    /// The haptic for a landing (DESIGN.md 8.2): an impact that rises with
    /// each landing of a hold, the success haptic for the one that completes
    /// the task, and a soft tap when nothing could be logged.
    private static func haptic(for feel: HoldFeel) -> SensoryFeedback {
        switch feel {
        case .step: return .impact(weight: .medium, intensity: feel.intensity)
        case .complete: return .success
        case .atTarget: return .impact(flexibility: .soft)
        }
    }
}

/// One landing of a hold, numbered so that two alike still play twice.
private struct HoldLanding: Equatable {
    let number: Int
    let feel: HoldFeel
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
