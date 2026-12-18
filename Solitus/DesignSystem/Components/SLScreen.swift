import SwiftUI

/// The frame every scrolling page shares: the background, the screen
/// margins, room for the floating tab bar, and a width limit so pages do
/// not stretch across a wide screen (`SLScreenWidth`, DESIGN.md 7.12).
///
/// A page may pin a header (its title and an action) to the top: the
/// header stays put while the content scrolls below it, fading out at the
/// header's lower edge. A pushed page with no header, whose Back and other
/// buttons float over the top of the screen (Task details), can have its
/// content fade out the same way below them (`fadesUnderBar`).
struct SLScreen<Header: View, Content: View>: View {
    let width: SLScreenWidth
    let header: Header?
    let content: Content
    /// The content fades out where the navigation bar's buttons begin,
    /// instead of running behind them.
    var fadesUnderBar = false

    @Environment(\.slTheme) private var theme
    /// Whether `SLColumnsLayout` has two columns, for VoiceOver's order.
    @State private var sideBySide = false

    /// Space above the first thing on the page.
    private static var topPadding: CGFloat { 20 }

    init(
        width: SLScreenWidth = .readable,
        @ViewBuilder pinnedHeader: () -> Header,
        @ViewBuilder content: () -> Content
    ) {
        self.width = width
        self.header = pinnedHeader()
        self.content = content()
    }

    var body: some View {
        let metrics = theme.metrics
        if let header {
            VStack(spacing: 0) {
                column(header)
                    .padding(.top, SLScreen.topPadding)
                // The content scrolls up to the header's lower edge and
                // fades out there, so it never runs behind the title.
                scrollView(topPadding: metrics.panelSpacing)
                    .mask { topFade(height: metrics.panelSpacing) }
            }
            .background(SLBackground())
        } else if fadesUnderBar {
            // The mask starts at the top of the safe area, which on a
            // pushed page is the bottom of the navigation bar: content
            // above it is hidden, and fades in over the first points below.
            scrollView(topPadding: SLScreen.topPadding)
                .mask { topFade(height: SLScreen.topPadding) }
                .background(SLBackground())
        } else {
            scrollView(topPadding: SLScreen.topPadding)
                .background(SLBackground())
        }
    }

    /// Opaque everywhere except a short fade in from the top edge. Only the
    /// mask's opacity matters, not its colour.
    private func topFade(height: CGFloat) -> some View {
        let solid = theme.palette.ground
        return VStack(spacing: 0) {
            LinearGradient(colors: [solid.opacity(0), solid], startPoint: .top, endPoint: .bottom)
                .frame(height: height)
            solid
        }
        // The content also scrolls under the tab bar and the home indicator.
        .ignoresSafeArea(edges: .bottom)
    }

    private func scrollView(topPadding: CGFloat) -> some View {
        let metrics = theme.metrics
        return ScrollView {
            column(Group {
                if width == .columns {
                    // One column on a phone, two side by side on a wide
                    // screen; each part says which (`slColumn`).
                    SLColumnsLayout(layout: metrics.layout, spacing: metrics.panelSpacing) {
                        content
                    }
                    .environment(\.slColumnsSideBySide, sideBySide)
                    .accessibilityElement(children: .contain)
                    .onGeometryChange(for: Bool.self) { proxy in
                        metrics.layout.pageColumns(width: proxy.size.width, spacing: metrics.panelSpacing).count == 2
                    } action: { sideBySide = $0 }
                } else {
                    VStack(alignment: .leading, spacing: metrics.panelSpacing) {
                        content
                    }
                }
            })
            .padding(.top, topPadding)
            // Leave room for the floating tab bar.
            .padding(.bottom, metrics.tabBarHeight + metrics.tabBarBottomInset + metrics.panelSpacing)
        }
        .scrollIndicators(.hidden)
    }

    /// The widest the page's content grows.
    private var maxWidth: CGFloat {
        let metrics = theme.metrics
        switch width {
        case .readable: return metrics.layout.readableWidth
        case .columns: return metrics.layout.twoColumnMaxWidth
        case .track: return metrics.layout.trackMaxWidth(columnGap: metrics.gridColumnGap)
        }
    }

    /// The page's column: its width limit, centred, inside the margins.
    private func column(_ view: some View) -> some View {
        view
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, theme.metrics.screenMargin)
    }
}

/// How wide a page's content may grow (DESIGN.md 7.12). The numbers are
/// `SLLayout`'s.
enum SLScreenWidth: Equatable {
    /// One column, at most `SLLayout.readableWidth`, centred: Tasks,
    /// Settings, the full history.
    case readable
    /// Two columns side by side once there is room
    /// (`SLLayout.twoColumnMinWidth`), at most `twoColumnMaxWidth` together;
    /// below that one column, as `readable`, in the order the parts are
    /// written. Task details and Trends.
    case columns
    /// As wide as Track's grid may grow (`SLLayout.trackMaxWidth`).
    case track
}

extension SLScreen where Header == EmptyView {
    init(width: SLScreenWidth = .readable, fadesUnderBar: Bool = false, @ViewBuilder content: () -> Content) {
        self.width = width
        self.header = nil
        self.content = content()
        self.fadesUnderBar = fadesUnderBar
    }
}

/// A page title in the header style ("Trends", "Tasks", "Settings").
struct SLScreenTitle: View {
    let text: String

    @Environment(\.slTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(theme.font(.header))
            .foregroundStyle(theme.palette.textPrimary)
            .frame(minHeight: theme.metrics.headerHeight)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A line teaching something: a lead in bold, then the rest ("Hold" "a card
/// to log one.").
struct SLHint: Hashable {
    let lead: String
    let rest: String
}

/// Hints one under another, each with its lead in bold.
struct SLHintList: View {
    let hints: [SLHint]

    @Environment(\.slTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(hints, id: \.self) { hint in
                Text("\(Text(hint.lead).fontWeight(.semibold).foregroundStyle(theme.palette.textPrimary)) \(hint.rest)")
                    .font(theme.font(.body))
                    .foregroundStyle(theme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// What a screen shows when it has nothing to show (DESIGN.md 7.11): an
/// icon, a title and a sentence, perhaps hints, and at most one button for
/// the obvious next step. VoiceOver reads the words as one element and
/// reaches the button after it.
struct SLEmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var hints: [SLHint] = []
    /// The words' accessibility identifier; the button's adds "-action".
    var identifier = "empty-state"
    var actionTitle: String?
    /// The symbol on the action's button.
    var actionSymbol: String? = "plus"
    var action: () -> Void = {}

    @Environment(\.slTheme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(theme.palette.textFaint)
                    .accessibilityHidden(true)
                Text(title)
                    .font(theme.font(.header))
                    .foregroundStyle(theme.palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .font(theme.font(.body))
                    .foregroundStyle(theme.palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !hints.isEmpty {
                    SLHintList(hints: hints)
                        .padding(.top, 4)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
            if let actionTitle {
                SLButton(title: actionTitle, symbol: actionSymbol, action: action)
                    .accessibilityIdentifier(identifier + "-action")
                    .padding(.top, 6)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(SLSurface(role: .panel))
        // On Track, which spans a wide screen, the panel keeps a page's
        // width and is centred (DESIGN.md 7.12).
        .frame(maxWidth: theme.metrics.layout.readableWidth)
        .frame(maxWidth: .infinity)
    }
}

/// A small note of hints above a page's content, closed with its ×
/// (DESIGN.md 7.11, the gesture tips on Track).
struct SLTipNote: View {
    let title: String
    let hints: [SLHint]
    /// What VoiceOver calls the ×.
    let closeLabel: String
    let onClose: () -> Void

    @Environment(\.slTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(theme.font(.secondary).weight(.semibold))
                    .foregroundStyle(theme.palette.textSecondary)
                SLHintList(hints: hints)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tip-note")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.palette.textSecondary)
                    .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(closeLabel)
        }
        .padding(.leading, theme.metrics.innerPadding)
        .padding(.trailing, 2)
        // Above Track's cards on a wide screen it keeps a page's width, at
        // the cards' left edge (DESIGN.md 7.12).
        .frame(maxWidth: theme.metrics.layout.readableWidth)
        .background(SLSurface(role: .panel))
    }
}
