import SwiftUI

/// Task details' graph (DESIGN.md 7.3), under the heat calendar: the title,
/// a legend with today's values, and the scrolling graph with today at the
/// right edge. What it draws is `TaskGraphModel`.
struct TaskGraphPanel: View {
    let model: TaskGraphModel
    let calendar: Calendar

    @Environment(\.slTheme) private var theme

    var body: some View {
        if let values = model.values {
            ValueGraphPanel(model: values, title: model.title, calendar: calendar)
        } else {
            lines
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.title)
                .font(theme.font(.body).weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            TrendLegend(lines: model.lines, bar: model.barLegend)
            TrendGraph(model: model, calendar: calendar)
        }
        .padding(theme.metrics.innerPadding)
        .background(SLSurface(role: .panel))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-graph")
    }
}
