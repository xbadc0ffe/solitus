import SwiftUI

/// The one presentation every pop-up page shares (DESIGN.md 7.6).
///
/// - Slides up from the bottom over the current screen.
/// - Leaves about 64 points of the screen behind it visible at the top,
///   dimmed by a scrim.
/// - The sheet blurs what is behind it, has rounded top corners and a small
///   grabber. With Reduce Transparency on it is an opaque dark surface.
/// - Dismissed by dragging the grabber down or by tapping the strip above.
///
/// It is drawn inside the view that presents it, not by the system, so it
/// keeps that view's environment. It still sets the theme, surface style and
/// motion tilt on its content explicitly (DESIGN.md 4.3).
///
/// A compact sheet (the value sheet, DESIGN.md 7.10) is as tall as its
/// content and sits at the bottom, above the keyboard, so the screen it was
/// opened from stays in sight above it, dimmed.
struct SLSheetHost<Item: Identifiable, SheetContent: View>: ViewModifier {
    @Binding var item: Item?
    var isCompact: (Item) -> Bool = { _ in false }
    @ViewBuilder let sheetContent: (Item) -> SheetContent

    @Environment(\.slTheme) private var theme
    @Environment(\.slSurfaceStyle) private var surfaceStyle
    @Environment(\.slTilt) private var tilt
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var drag: CGFloat = 0

    /// The strip of the screen behind that stays visible above the sheet.
    static var topGap: CGFloat { 64 }
    private static var dismissDistance: CGFloat { 110 }

    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            content
                .accessibilityHidden(item != nil)

            if item != nil {
                theme.palette.sheetScrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .accessibilityLabel("Close")
                    .accessibilityAddTraits(.isButton)
                    // Left before the sheet in VoiceOver's order: where
                    // frames overlap, the later element takes a touch, so
                    // this full-screen button after the sheet would take
                    // every touch meant for the sheet's controls.
                    .transition(.opacity)
                    .zIndex(1)
            }

            if let item {
                sheet(for: item)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                    .zIndex(2)
            }
        }
        .animation(.snappy(duration: SLSheetTiming.duration), value: item?.id)
    }

    @ViewBuilder
    private func sheet(for item: Item) -> some View {
        if isCompact(item) {
            panel(for: item)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.top, SLSheetHost.topGap)
                .offset(y: drag)
        } else {
            panel(for: item)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, SLSheetHost.topGap)
                .offset(y: drag)
        }
    }

    private func panel(for item: Item) -> some View {
        VStack(spacing: 0) {
            // The grabber. Dragging it down dismisses the sheet.
            Capsule()
                .fill(theme.palette.textFaint)
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity, minHeight: 26)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { value in
                            drag = max(value.translation.height, 0)
                        }
                        .onEnded { value in
                            if value.translation.height > SLSheetHost.dismissDistance {
                                dismiss()
                            }
                            withAnimation(.snappy(duration: 0.25)) {
                                drag = 0
                            }
                        }
                )
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { dismiss() }

            sheetContent(item)
                .slDesign(theme: theme, surfaceStyle: surfaceStyle, tilt: tilt)
        }
        // On a wide screen a centred panel, as wide as a page's column
        // (DESIGN.md 7.12).
        .frame(maxWidth: theme.metrics.layout.sheetMaxWidth)
        .background(SLSurface(role: .sheet).ignoresSafeArea(edges: .bottom))
        // VoiceOver's escape gesture (a two-finger Z) closes it, as it
        // closes a system sheet.
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { dismiss() }
    }

    private func dismiss() {
        item = nil
    }
}

/// How long a sheet takes to come up or go down.
enum SLSheetTiming {
    static let duration: TimeInterval = 0.32
}

extension View {
    /// Presents an `SLSheet` over this view while `item` is set. Items for
    /// which `isCompact` is true get a compact sheet.
    func slSheet<Item: Identifiable, SheetContent: View>(
        item: Binding<Item?>,
        isCompact: @escaping (Item) -> Bool = { _ in false },
        @ViewBuilder content: @escaping (Item) -> SheetContent
    ) -> some View {
        modifier(SLSheetHost(item: item, isCompact: isCompact, sheetContent: content))
    }
}

/// The bar at the top of a sheet: an action on each side of a title.
struct SLSheetBar: View {
    let title: String
    let leading: String
    let trailing: String?
    var trailingEnabled = true
    let onLeading: () -> Void
    var onTrailing: () -> Void = {}

    @Environment(\.slTheme) private var theme

    var body: some View {
        let palette = theme.palette
        SLSheetBarLayout {
            Text(title)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Button(action: onLeading) {
                barLabel(leading, alignment: .leading)
            }
            .foregroundStyle(palette.textSecondary)
            // The scrim and the grabber are also called "Close".
            .accessibilityIdentifier("sheet-leading")
            if let trailing {
                Button(action: onTrailing) {
                    barLabel(trailing, alignment: .trailing)
                }
                .fontWeight(.semibold)
                .foregroundStyle(trailingEnabled ? palette.textPrimary : palette.textFaint)
                .disabled(!trailingEnabled)
            }
        }
        .buttonStyle(.plain)
        .font(theme.font(.body))
        .frame(minHeight: theme.metrics.minTapTarget)
        .padding(.horizontal, theme.metrics.screenMargin)
    }

    /// A bar button's word, with a touch area of at least 44 by 44 points
    /// around it; the word stays at the bar's edge.
    private func barLabel(_ title: String, alignment: Alignment) -> some View {
        let tap = theme.metrics.minTapTarget
        return Text(title)
            .frame(minWidth: tap, minHeight: tap, alignment: alignment)
            .contentShape(Rectangle())
    }
}

/// A sheet bar's title, centred, with its buttons at either edge. Where
/// the title would reach a button (long titles, large text) the buttons
/// keep their row and the title goes on a line of its own beneath them,
/// rather than running under them. Subviews: the title, the leading
/// button and, optionally, the trailing one.
struct SLSheetBarLayout: Layout {
    /// The least space between the title and a button.
    var gap: CGFloat = 8
    /// Between the buttons' row and a title beneath it.
    var lineSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? ideal(subviews)
        let parts = measure(width: width, subviews: subviews)
        return CGSize(width: width, height: parts.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let title = subviews.first else { return }
        let parts = measure(width: bounds.width, subviews: subviews)
        let buttons = subviews.dropFirst()
        if parts.inline {
            let midY = bounds.minY + parts.height / 2
            title.place(at: CGPoint(x: bounds.midX, y: midY), anchor: .center, proposal: ProposedViewSize(parts.title))
            if let leading = buttons.first {
                leading.place(at: CGPoint(x: bounds.minX, y: midY), anchor: .leading, proposal: .unspecified)
            }
            if buttons.count > 1, let trailing = buttons.last {
                trailing.place(at: CGPoint(x: bounds.maxX, y: midY), anchor: .trailing, proposal: .unspecified)
            }
        } else {
            let rowMidY = bounds.minY + parts.buttonHeight / 2
            if let leading = buttons.first {
                leading.place(at: CGPoint(x: bounds.minX, y: rowMidY), anchor: .leading, proposal: .unspecified)
            }
            if buttons.count > 1, let trailing = buttons.last {
                trailing.place(at: CGPoint(x: bounds.maxX, y: rowMidY), anchor: .trailing, proposal: .unspecified)
            }
            title.place(
                at: CGPoint(x: bounds.midX, y: bounds.minY + parts.buttonHeight + lineSpacing),
                anchor: .top,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
        }
    }

    private struct Parts {
        var inline: Bool
        var title: CGSize
        var buttonHeight: CGFloat
        var height: CGFloat
    }

    private func ideal(_ subviews: Subviews) -> CGFloat {
        guard let title = subviews.first else { return 0 }
        let side = subviews.dropFirst().map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return title.sizeThatFits(.unspecified).width + 2 * (side + gap)
    }

    private func measure(width: CGFloat, subviews: Subviews) -> Parts {
        guard let title = subviews.first else {
            return Parts(inline: true, title: .zero, buttonHeight: 0, height: 0)
        }
        let buttons = subviews.dropFirst().map { $0.sizeThatFits(.unspecified) }
        let side = buttons.map(\.width).max() ?? 0
        let buttonHeight = buttons.map(\.height).max() ?? 0
        let titleIdeal = title.sizeThatFits(.unspecified)
        if titleIdeal.width + 2 * (side + gap) <= width {
            return Parts(inline: true, title: titleIdeal, buttonHeight: buttonHeight, height: max(titleIdeal.height, buttonHeight))
        }
        let wrapped = title.sizeThatFits(ProposedViewSize(width: width, height: nil))
        return Parts(inline: false, title: wrapped, buttonHeight: buttonHeight, height: buttonHeight + lineSpacing + wrapped.height)
    }
}
