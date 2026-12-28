import SwiftData
import SwiftUI

/// One task as a card (DESIGN.md 7.2). Progress is the whole card: the fill
/// grows from the left edge.
///
/// Gestures (DESIGN.md 8.1): tap cycles the quick stat, double tap opens the
/// details, a long press logs one and, kept down, goes on logging where the
/// task can take more (`HoldSequence`). The long press is `SLHoldGesture`,
/// which does not get in the way of scrolling. The Task details screen
/// reuses the card as its tracker (`style: .tracker`), where only the long
/// press applies.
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
    /// The clear sheet took back what the card held, and has gone: Track
    /// lets the change register before the card moves (DESIGN.md 8.2).
    var onCleared: () -> Void = {}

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
    /// Whether a finger is on the card: a value task's hold outlives the
    /// lift while its number is asked for (DESIGN.md 7.10).
    @State private var fingerDown = false
    /// A hold on a card with nothing to add presses it in (DESIGN.md 8.2).
    @State private var pressed = false
    /// The clear sheet was opened by VoiceOver, with no hold: Track keeps
    /// the order still until it answers, as for a hold.
    @State private var clearingWithoutHold = false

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

    /// Waiting, at rest, done or a slip (`SLCardEmphasis`, DESIGN.md 7.2).
    /// On Track a completed card keeps its look until it has settled in its
    /// new place, then turns grey.
    private var emphasis: SLCardEmphasis {
        CardStatusFormatter.emphasis(rules: rules, snapshot: snapshot, settled: !holdsDim)
    }

    /// The change of emphasis fades over the dim's duration. On Task
    /// details, where the card does not move, a card turning grey first
    /// lets the landing play for the beat a Track card holds it.
    private var emphasisAnimation: Animation {
        let beat = style == .tracker && emphasis.isNeutral ? TrackMotion.completionBeat : 0
        return .easeInOut(duration: TrackMotion.dimDuration).delay(beat)
    }

    /// An Avoid card is outlined in its colour until something is logged,
    /// then has the red edge (`hasAlertEdge`, DESIGN.md 7.2).
    private var border: SLSurfaceBorder {
        CardStatusFormatter.border(rules: rules, snapshot: snapshot)
    }

    /// The category shows only on the larger tracker card, where there is
    /// room for it; Track's cards stay as drawn.
    private var periodLine: String {
        CardStatusFormatter.periodLine(rules.period, kind: rules.kind, category: style == .tracker ? task.category?.name : nil)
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
                if rules.kind == .avoid {
                    // The kind, told by a shape as well as the outline.
                    SLAvoidMark()
                }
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
            // does not fit (a 375-point phone). A done card's check mark
            // stays; its caption goes if there is no room for both. At
            // accessibility text sizes the caption goes under the status
            // instead, and the card grows taller.
            ViewThatFits(in: .horizontal) {
                statusLine(caption: status.caption)
                if let short = status.shortCaption {
                    statusLine(caption: short)
                }
                if theme.dynamicTypeSize.isAccessibilitySize {
                    stackedStatus
                } else if emphasis.showsCheckMark {
                    statusLine(caption: nil)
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
            ZStack {
                // Turning grey cross-fades the card in its colour into the
                // card in grey, rather than relying on gradients to blend.
                background
                    .id(emphasis.isNeutral)
                    .transition(.opacity)
            }
        }
        .contentShape(shape)
        // A hold with nothing to add presses the card in, honestly: no
        // fill moves, so nothing looks logged (DESIGN.md 8.2).
        .scaleEffect(pressed && animatesHold ? SLHoldTiming.offerPressScale : 1)
        .opacity(pressed && !animatesHold ? SLHoldTiming.offerPressOpacity : 1)
        .keyframeAnimator(initialValue: 1.0, trigger: popCount) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            // The "pop": a brief overshoot when a hold lands, a little
            // larger for the landing that completes the task.
            SLKeyframes.pop(to: popScale)
        }
        // OPEN: 12.7 recognising the double tap delays the single tap
        // slightly. Judge it on a device.
        // A press that began a hold is neither tap (`slTap`, DESIGN.md 8.1).
        .slTap(count: 2) {
            if style == .track { onOpen() }
        }
        .slTap {
            if style == .track { cycleStat() }
        }
        .gesture(SLHoldGesture(onBegan: beginHold, onEnded: endHold))
        .sensoryFeedback(trigger: landing) { _, new in
            new.map { TaskCard.haptic(for: $0.feel) }
        }
        // A hold in progress must not log after the card has left the
        // screen (another finger on a tab, say).
        .onDisappear(perform: abandonHold)
        .animation(.easeInOut(duration: 0.2), value: status)
        .animation(emphasisAnimation, value: emphasis)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CardStatusFormatter.accessibilityLabel(
            name: task.name,
            isPriority: rules.isPriority,
            periodLine: periodLine,
            status: status,
            progress: shownStat == .value ? CardStatusFormatter.progress(rules: rules, snapshot: snapshot) : nil,
            warning: CardStatusFormatter.warning(rules.period, daysLeft: snapshot.warningDaysLeft)
        ))
        .accessibilityIdentifier("card-" + task.name)
        // Where a hold offers to clear, so does VoiceOver (DESIGN.md 8.2).
        .accessibilityActions {
            if !rules.acceptsLog(count: count) {
                Button(ClearOffer.actionName(for: rules)) { offerClear(fromHold: false) }
            }
        }
        // Only Track's card opens the details; on Task details there is
        // nothing to open.
        .accessibilityActions {
            if style == .track {
                Button("Open details") { onOpen() }
            }
        }
        // Outermost, so VoiceOver offers it first.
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
        }
    }

    /// The surface, the fill and the faint icon, in the card's colour or,
    /// done, in grey (`SLCardEmphasis`).
    private var background: some View {
        ZStack(alignment: .bottomTrailing) {
            SLSurface(role: .card, border: border, lift: isLifted ? 1 : 0)
                .animation(.easeInOut(duration: TrackMotion.liftRise), value: isLifted)
            fill
                // With motion off nothing travels: each new count's
                // fill cross-fades in, a step at a time (DESIGN.md 8.2).
                .id(animatesHold ? 0 : count)
                .transition(.opacity)
            // Over the fill, so the card's colour does not tint it.
            if CardStatusFormatter.hasAlertEdge(rules: rules, snapshot: snapshot) {
                SLAlertEdge()
            }
            // What is usually done and about to be missed (DESIGN.md 6.12).
            SLWarningEdge(isShown: snapshot.warningDaysLeft != nil)
            SLIconView(stored: task.symbol, size: 52, tone: .ghost)
                .padding(.trailing, 10)
                .padding(.bottom, 8)
        }
        .opacity(emphasis.backgroundOpacity)
        .slCardEmphasis(emphasis)
        // The task's colour, else its category's (DESIGN.md 7.2). The
        // alert red of a logged Avoid task is not made from the tint and
        // stays red.
        .slTint(task.tintHex)
    }

    /// The status, large, with its caption beside it; a done card's check
    /// mark before it.
    private func statusLine(caption: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if emphasis.showsCheckMark {
                SLDoneMark()
            }
            Text(status.value)
                .font(theme.font(.status))
                .foregroundStyle(theme.palette.textPrimary)
                .contentTransition(.numericText())
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(theme.font(.secondary))
                    .foregroundStyle(theme.palette.cardTextSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(SLTypography.minimumTextScale)
                    .accessibilityIdentifier(SLTypography.givesWayIdentifier)
            }
        }
    }

    /// The status with its whole caption beneath it, wrapping: the last
    /// form at accessibility text sizes.
    private var stackedStatus: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if emphasis.showsCheckMark {
                    SLDoneMark()
                }
                Text(status.value)
                    .font(theme.font(.status))
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(SLTypography.minimumTextScale)
                    .contentTransition(.numericText())
            }
            if !status.caption.isEmpty {
                Text(status.caption)
                    .font(theme.font(.secondary))
                    .foregroundStyle(theme.palette.cardTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
        // A sheet still waiting for its answer belongs to the hold before.
        guard hold?.isWaiting != true, !clearingWithoutHold else { return }
        holdTimer?.cancel()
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
        if hold?.isWaiting == true {
            // The value sheet or the clear sheet is up: the card keeps as
            // it is and Track keeps still until the sheet answers.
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
    }

    private func abandonHold() {
        holdTimer?.cancel()
        holdTimer = nil
        if hold != nil {
            hold = nil
            onHoldChange(false)
        }
        phase = 0
        pressed = false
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
            case .fill(let seconds, let token):
                // With Reduce Motion or effects off the section does not
                // travel; it appears when it lands, with a cross-fade.
                if animatesHold {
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
            case .press(let seconds, let token):
                withAnimation(.easeOut(duration: seconds)) {
                    pressed = true
                }
                holdTimer = Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    if !Task.isCancelled {
                        send { $0.arrived(token: token) }
                    }
                }
            case .offer:
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    pressed = false
                }
                offerClear(fromHold: true)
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
                if pressed {
                    withAnimation(.easeOut(duration: SLHoldTiming.drain)) {
                        pressed = false
                    }
                }
            }
        }
    }

    // MARK: Value tasks

    /// Opens the value sheet (DESIGN.md 7.10). The sheet logs the reading
    /// and answers here.
    private func askForValue() {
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
            if !fingerDown, hold != nil {
                hold = nil
                onHoldChange(false)
            }
        }
    }

    // MARK: Clearing

    /// Opens the clear sheet (DESIGN.md 8.2), from a hold that pressed the
    /// card in or from VoiceOver's action. The sheet changes the store and
    /// answers here.
    private func offerClear(fromHold: Bool) {
        if !fromHold {
            // No finger holds Track still: the card does, until the answer.
            clearingWithoutHold = true
            onHoldChange(true)
        }
        router.sheet = .clearTask(ClearRequest(task: task, weekStart: settings.weekStart) { result in
            clearAnswered(result)
        })
    }

    /// The clear sheet's answer. The card has already changed in place,
    /// under the sheet; once the sheet has gone, Track lets the change
    /// register for a beat and then moves the card, as after a shake to
    /// undo.
    private func clearAnswered(_ result: ClearResult) {
        if hold?.isOffering == true {
            send { $0.offerAnswered() }
        }
        Task {
            try? await Task.sleep(for: .seconds(SLSheetTiming.duration))
            if result.changed {
                onCleared()
            }
            if clearingWithoutHold {
                clearingWithoutHold = false
                onHoldChange(false)
            }
            if !fingerDown, hold != nil {
                hold = nil
                onHoldChange(false)
            }
        }
    }

    /// Saves one for today.
    private func logOne() -> HoldOutcome {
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
        case .offer: return .impact(weight: .light, intensity: 0.6)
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
