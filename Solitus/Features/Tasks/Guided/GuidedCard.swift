import SwiftData
import SwiftUI

/// The example at the top of every page of the guided new task (DESIGN.md
/// 7.14): the task's card as it will stand on Track, filled in as the
/// questions are answered, with the part the page is about lit up. What is
/// not answered yet is a faint word in its place.
///
/// It is drawn from the draft, not by `TaskCard`, which needs a stored task
/// and takes gestures. A line under the card holds what a card does not
/// show: the number it asks for and the usual times.
struct GuidedCard: View {
    let walk: GuidedWalk
    let clock: any AppClock

    @Environment(\.slTheme) private var theme
    @Query(sort: \TaskCategory.sortOrder) private var categories: [TaskCategory]

    private var draft: TaskDraft { walk.draft }

    private var rules: TaskRules {
        TaskRules(
            kind: draft.kind,
            period: draft.period,
            goalMode: draft.goalMode,
            target: draft.target,
            createdDay: clock.today,
            isPriority: draft.isPriority,
            tracksValue: draft.tracksValue
        )
    }

    var body: some View {
        let options = categories.map(\.option)
        VStack(alignment: .leading, spacing: 10) {
            card(category: draft.chosenCategory(among: options)?.name)
                .slTint(draft.tintHex(among: options))
                .slHighlight(walk.page == .type || walk.page == .rest, cornerRadius: theme.metrics.cardRadius + 5)
            if let value = valueLine {
                extra(value, symbol: "number", isLit: walk.page == .value)
            }
            if let time = timeLine {
                extra(time, symbol: draft.remindersEnabled ? "bell" : "clock", isLit: walk.page == .time)
            }
        }
        // Room for the light around the card.
        .padding(5)
        .animation(.easeInOut(duration: 0.2), value: walk)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example card")
        .accessibilityValue(spoken(category: draft.chosenCategory(among: options)?.name))
        .accessibilityIdentifier("guided-card")
    }

    // MARK: The card

    private func card(category: String?) -> some View {
        let palette = theme.palette
        let name = draft.trimmedName
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                part(name.isEmpty ? "Name" : name, isSet: !name.isEmpty, font: .cardTitle)
                    .slHighlight(walk.page == .name, rise: 2)
                if walk.hasType && draft.kind == .avoid {
                    SLAvoidMark()
                }
                if draft.isPriority {
                    SLPriorityMark()
                }
            }
            part(periodLine(category: category), isSet: walk.hasFrequency, font: .secondary)
                // On the first page it is lit for its category.
                .slHighlight(walk.page == .frequency || (walk.page == .name && category != nil), rise: 2)
            Spacer(minLength: 10)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if walk.goal == nil {
                    part("Goal", isSet: false, font: .secondary)
                } else {
                    if !status.value.isEmpty {
                        part(status.value, isSet: true, font: .status)
                    }
                    Text(status.caption)
                        .font(theme.font(.secondary))
                        .foregroundStyle(palette.cardTextSecondary)
                }
            }
            .modifier(StatusBaseline())
            .slHighlight(walk.page == .goal)
        }
        .padding(theme.metrics.innerPadding)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.cardHeight, alignment: .topLeading)
        .background {
            ZStack(alignment: .bottomTrailing) {
                SLSurface(role: .card, border: walk.hasType ? CardStatusFormatter.border(rules: rules, snapshot: snapshot) : .standard)
                if walk.goal != nil {
                    // Empty, for its sections: they show the number chosen.
                    ForEach(CardStatusFormatter.fillLayers(rules: rules, count: 0), id: \.self) { layer in
                        SLFill(fraction: 0, sections: layer.sections, phase: 0, tone: layer.tone)
                    }
                }
                SLIconView(stored: draft.symbol, size: 52, tone: .ghost)
                    .slHighlight(walk.page == .name, cornerRadius: 12, outset: 4)
                    .padding(.trailing, 10)
                    .padding(.bottom, 8)
            }
        }
    }

    private func part(_ text: String, isSet: Bool, font: SLTextRole) -> some View {
        Text(text)
            .font(theme.font(font))
            .foregroundStyle(isSet ? theme.palette.textPrimary : theme.palette.textFaint)
            .lineLimit(1)
            .minimumScaleFactor(theme.typography.cardTitleMinimumScale)
    }

    private func extra(_ text: String, symbol: String, isLit: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(theme.font(.secondary))
        .foregroundStyle(theme.palette.textSecondary)
        .slHighlight(isLit)
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }

    // MARK: Words

    /// Nothing logged yet.
    private var snapshot: TaskSnapshot {
        TaskCalc().snapshot(TaskHistory(rules: rules, counts: [:]), today: clock.today)
    }

    private var status: CardStatus { CardStatusFormatter.progress(rules: rules, snapshot: snapshot) }

    private func periodLine(category: String?) -> String {
        guard walk.hasFrequency else {
            return ["How often", category].compactMap { $0 }.joined(separator: CardStatusFormatter.periodSeparator)
        }
        return CardStatusFormatter.periodLine(draft.period, kind: draft.kind, category: category)
    }

    private var valueLine: String? {
        guard draft.tracksValue else { return walk.page == .value ? "No number" : nil }
        return "Asks for a number" + (draft.storedUnit.map { " in \($0)" } ?? "")
    }

    private var timeLine: String? {
        guard walk.pages.contains(.time) else { return nil }
        let times = draft.slotRules.compactMap { slot in
            draft.period == .daily
                ? slot.minutes.map { PreferredSlotsGroup.timeText($0, clock: clock) }
                : SlotWording.summary(slot, period: draft.period)
        }
        guard !times.isEmpty else { return walk.page == .time ? "No set time" : nil }
        return times.joined(separator: ", ")
    }

    private func spoken(category: String?) -> String {
        [
            draft.trimmedName.isEmpty ? "No name yet" : draft.trimmedName,
            walk.hasType ? (draft.kind == .do ? "Do" : "Avoid") : nil,
            walk.hasFrequency ? CardStatusFormatter.periodName(draft.period) : nil,
            category,
            walk.goal == nil ? nil : status.spoken,
            valueLine,
            timeLine,
        ].compactMap { $0 }.joined(separator: ", ")
    }
}
