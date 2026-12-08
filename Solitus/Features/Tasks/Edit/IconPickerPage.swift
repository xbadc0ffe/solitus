import SwiftUI

/// The icon picker (DESIGN.md 7.4): a page of the Add/Edit sheet, opened
/// from the icon button beside the task's name.
///
/// A search field stays at the top. With nothing typed, the page shows the
/// emoji field, then every symbol of `SymbolCatalog` in its sections. With
/// a search, it shows the symbols and the emoji that match, and the emoji
/// field. It opens at the section of the symbol already chosen. Choosing a
/// symbol or an emoji (tapped, or typed into the field) sets it and goes
/// back to the form.
struct IconPickerPage: View {
    /// The stored icon: a symbol name or an emoji.
    @Binding var symbol: String
    /// Called once an icon is chosen.
    let onChoose: () -> Void

    @Environment(\.slTheme) private var theme

    /// Debug builds can start with a search typed, for a screenshot.
    @State private var query = DebugLaunch.iconSearch ?? ""

    private var current: SLIcon { SLIcon(stored: symbol) }

    var body: some View {
        let metrics = theme.metrics
        VStack(spacing: 0) {
            SLTextField(placeholder: "Search icons", text: $query, symbol: "magnifyingglass", clearable: true)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityIdentifier("icon-search")
                .padding(.horizontal, metrics.screenMargin)
                .padding(.top, 8)
                .padding(.bottom, 10)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: metrics.panelSpacing) {
                        if IconSearch.words(in: query).isEmpty {
                            emojiGroup(matches: [])
                            ForEach(SymbolCatalog.sections) { section in
                                SLGroup(section.title) {
                                    symbolGrid(section.symbols)
                                }
                                .id(section.id)
                            }
                        } else {
                            let symbols = SymbolCatalog.search(query)
                            SLGroup("Symbols") {
                                if symbols.isEmpty {
                                    SLNote("No symbol matches “\(query)”.")
                                } else {
                                    symbolGrid(symbols)
                                }
                            }
                            emojiGroup(matches: EmojiCatalog.search(query))
                        }
                    }
                    .padding(.horizontal, metrics.screenMargin)
                    .padding(.bottom, 40)
                    .id(IconPickerPage.topID)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: query) {
                    // Results start at the top.
                    proxy.scrollTo(IconPickerPage.topID, anchor: .top)
                }
                .onAppear {
                    // Open at the chosen symbol's section, so it is in sight.
                    // The first section, and an emoji, are seen from the top.
                    if let section = currentSection, section.id != SymbolCatalog.sections.first?.id {
                        proxy.scrollTo(section.id, anchor: .top)
                    }
                }
            }
        }
    }

    private static let topID = "icon-picker-top"

    /// The section that holds the chosen symbol, if it is in the catalogue.
    private var currentSection: SymbolSection? {
        guard case .symbol(let name) = current, IconSearch.words(in: query).isEmpty else { return nil }
        return SymbolCatalog.sections.first { $0.symbols.contains { $0.name == name } }
    }

    // MARK: Groups

    private func emojiGroup(matches: [EmojiChoice]) -> some View {
        SLGroup("Emoji") {
            if !matches.isEmpty {
                grid {
                    ForEach(matches) { match in
                        cell(.emoji(match.emoji), identifier: "emoji-" + match.emoji)
                    }
                }
            }
            SLEmojiField(placeholder: "Type any emoji", current: current.isEmoji ? symbol : nil) { emoji in
                choose(.emoji(emoji))
            }
            SLNote(matches.isEmpty && !IconSearch.words(in: query).isEmpty
                ? "No emoji is named “\(query)”. The emoji keyboard's own search finds every emoji."
                : "Tap the field for the emoji keyboard. Its search finds every emoji.")
        }
    }

    private func symbolGrid(_ symbols: [SymbolChoice]) -> some View {
        grid {
            ForEach(symbols) { choice in
                cell(.symbol(choice.name), identifier: "icon-" + choice.name)
            }
        }
    }

    private func grid<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: theme.metrics.minTapTarget), spacing: 6)],
            spacing: 6,
            content: content
        )
    }

    private func cell(_ icon: SLIcon, identifier: String) -> some View {
        let isSelected = icon == current
        return Button {
            choose(icon)
        } label: {
            SLIconView(icon, size: icon.isEmoji ? 24 : 19)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background {
                    if isSelected {
                        SLSurface(role: .raised)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon.spokenName)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier(identifier)
    }

    private func choose(_ icon: SLIcon) {
        symbol = icon.stored
        onChoose()
    }
}
