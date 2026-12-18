import SwiftUI

/// A segmented control in the app's style (DESIGN.md 7.4): a recessed track
/// with a raised selected piece.
struct SLSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// What VoiceOver reads for an option whose title is short ("1Y" as
    /// "1 year"). Options not in it are read by their title.
    var spokenTitles: [Value: String] = [:]

    @Environment(\.slTheme) private var theme
    @Namespace private var namespace

    var body: some View {
        // Side by side while every option fits its equal share at 80% of
        // its size or more; otherwise one above another, as at the largest
        // text sizes, rather than cut short.
        ViewThatFits(in: .horizontal) {
            SLEqualRow(minimumScale: SLSegmented.minimumScale) {
                segments(stacked: false)
            }
            VStack(spacing: 0) {
                segments(stacked: true)
            }
        }
        .padding(3)
        .background(SLSurface(role: .well))
    }

    /// The least a title shrinks to in a row before the options stack.
    static var minimumScale: CGFloat { SLTypography.minimumTextScale }

    private func segments(stacked: Bool) -> some View {
        let metrics = theme.metrics
        return ForEach(options, id: \.value) { option in
            let isSelected = option.value == selection
            Button {
                withAnimation(.snappy(duration: 0.22)) {
                    selection = option.value
                }
            } label: {
                Text(option.title)
                    .font(theme.font(.body))
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                    .lineLimit(stacked ? nil : 1)
                    .minimumScaleFactor(stacked ? 1 : SLSegmented.minimumScale)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .padding(.horizontal, 6)
                    .padding(.vertical, stacked ? 8 : 0)
                    .frame(maxWidth: .infinity, minHeight: metrics.minTapTarget - 6)
                    .background {
                        if isSelected {
                            SLSurface(role: .raised)
                                .matchedGeometryEffect(id: "selected", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spokenTitles[option.value] ?? option.title)
            .slSelected(isSelected)
        }
    }
}

/// A row of views of equal width, side by side (a segmented control's
/// options). Its ideal width is what the widest needs, at `minimumScale`
/// of its size, times their number: inside a `ViewThatFits`, the row is
/// taken only where every view gets that much.
struct SLEqualRow: Layout {
    var minimumScale: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let count = CGFloat(subviews.count)
        let width: CGFloat
        if let proposed = proposal.width, proposed.isFinite {
            width = proposed
        } else {
            let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            width = widest * minimumScale * count
        }
        let share = width / count
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: share, height: proposal.height)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let share = bounds.width / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + share * CGFloat(index), y: bounds.minY),
                proposal: ProposedViewSize(width: share, height: bounds.height)
            )
        }
    }
}

/// A stepper in the app's style: round raised buttons either side of the
/// value.
struct SLStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    /// How the value is written, such as "85%" or "2 days".
    var format: (Int) -> String = { String($0) }

    @Environment(\.slTheme) private var theme

    var body: some View {
        Group {
            // At accessibility text sizes the label goes above the buttons
            // and wraps, rather than being cut short beside them.
            if theme.dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    labelText
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        controls
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // One row, the controls as siblings of the label, so the
                // value keeps its full width beside a long label.
                HStack(spacing: 8) {
                    labelText
                        .lineLimit(2)
                        .minimumScaleFactor(SLTypography.minimumTextScale)
                    Spacer(minLength: 4)
                    controls
                }
            }
        }
        // One element for VoiceOver: swiping up or down changes the value,
        // as on the system's steppers.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                if value + step <= range.upperBound { value += step }
            case .decrement:
                if value - step >= range.lowerBound { value -= step }
            @unknown default:
                break
            }
        }
    }

    private var labelText: some View {
        Text(label)
            .font(theme.font(.body))
            .foregroundStyle(theme.palette.textPrimary)
    }

    @ViewBuilder private var controls: some View {
        button("minus", enabled: value - step >= range.lowerBound) { value -= step }
            .accessibilityLabel("Less")
        Text(format(value))
            .font(theme.font(.body).weight(.semibold))
            .foregroundStyle(theme.palette.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(SLTypography.minimumTextScale)
            .frame(minWidth: 58)
            .contentTransition(.numericText())
        button("plus", enabled: value + step <= range.upperBound) { value += step }
            .accessibilityLabel("More")
    }

    private func button(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        let tap = theme.metrics.minTapTarget
        return Button {
            withAnimation(.snappy(duration: 0.15)) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(width: 36, height: 36)
                .background(SLSurface(role: .raised, cornerRadius: 18))
                .frame(width: tap, height: tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

/// A switch in the app's style: a recessed track with a bead.
struct SLToggle: View {
    let label: String
    var note: String?
    @Binding var isOn: Bool

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(theme.font(.body))
                        .foregroundStyle(palette.textPrimary)
                    if let note {
                        Text(note)
                            .font(theme.font(.secondary))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                ZStack(alignment: isOn ? .trailing : .leading) {
                    SLSurface(role: .well, cornerRadius: 16)
                    if isOn {
                        SLSurface(role: .raised, cornerRadius: 16)
                    }
                    Circle()
                        .fill(isOn ? palette.textPrimary : palette.textFaint)
                        .frame(width: 24, height: 24)
                        .padding(4)
                }
                .frame(width: 54, height: 32)
            }
            .frame(minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(note ?? "")
    }
}

/// A raised chip: a preferred time or day, a weekday, a tint swatch's frame.
struct SLChip: View {
    let title: String
    var isSelected = false
    /// Space drawn between this chip and its neighbours, taken from inside
    /// its own tap area. Chips laid side by side with no spacing and a gap
    /// look apart but take touches across their whole share of the row: a
    /// row of seven is then at least 44 points a chip on a 375-point phone,
    /// where seven chips with 4 points of spacing between them were not.
    var gap: CGFloat = 0
    let action: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(theme.font(.body))
                .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(SLTypography.minimumTextScale)
                .padding(.horizontal, gap > 0 ? gap / 2 + 4 : 10)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(
                    SLSurface(role: isSelected ? .raised : .well, cornerRadius: theme.metrics.wellRadius)
                        .padding(.horizontal, gap / 2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .slSelected(isSelected)
    }
}

/// A text field in a recessed well.
struct SLTextField: View {
    let placeholder: String
    @Binding var text: String
    /// Moves the keyboard to this field when set.
    var focus: FocusState<Bool>.Binding?
    /// A symbol before the text, such as "magnifyingglass" for a search.
    var symbol: String?
    /// Shows a button that empties the field while it holds text.
    var clearable = false
    /// Makes the field multi-line: Return starts a new line, and the field
    /// grows with its text between these numbers of lines, then scrolls.
    var lines: ClosedRange<Int>?
    /// What VoiceOver calls the field; the placeholder when nil. Every
    /// field has a name, also once it holds text.
    var label: String?

    @Environment(\.slTheme) private var theme
    /// Focus when the caller gives none.
    @FocusState private var ownFocus: Bool

    private var focusBinding: FocusState<Bool>.Binding { focus ?? $ownFocus }

    var body: some View {
        let palette = theme.palette
        HStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.textFaint)
                    .accessibilityHidden(true)
            }
            if let lines {
                TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(palette.textFaint), axis: .vertical)
                    .lineLimit(lines)
                    .focused(focusBinding)
                    .font(theme.font(.body))
                    .foregroundStyle(palette.textPrimary)
                    .tint(palette.textPrimary)
                    .padding(.vertical, 11)
            } else {
                TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(palette.textFaint))
                    .focused(focusBinding)
                    .font(theme.font(.body))
                    .foregroundStyle(palette.textPrimary)
                    .tint(palette.textPrimary)
                    .submitLabel(.done)
            }
            if clearable && !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(palette.textFaint)
                        .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -12)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: theme.metrics.minTapTarget)
        .background {
            // A touch on the well around the text focuses the field: a
            // multi-line field is only as tall as its text, inside 11
            // points of well above and below. The field itself, in front,
            // takes its own touches.
            SLSurface(role: .well)
                .contentShape(Rectangle())
                .onTapGesture { focusBinding.wrappedValue = true }
        }
        .accessibilityLabel(label ?? placeholder)
    }
}

/// A titled group of controls on a form or settings page.
struct SLGroup<Content: View>: View {
    let title: String
    let content: Content

    @Environment(\.slTheme) private var theme

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(theme.metrics.innerPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SLSurface(role: .panel))
        }
    }
}

/// A line of small explanatory text under a control.
struct SLNote: View {
    let text: String

    @Environment(\.slTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(theme.font(.secondary))
            .foregroundStyle(theme.palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
