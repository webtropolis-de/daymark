import Charts
import SwiftUI

struct StatisticsView: View {
    let store: DaybookStore
    let today: Day

    @Environment(\.colorScheme) private var colorScheme
    @State private var range: StatisticsRange = .month
    @State private var question: MoodQuestion = .feelings

    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        let snapshot = StatisticsSnapshot(store: store, endingOn: today, range: range, question: question)

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                if let firstDay = snapshot.days.first {
                    Text("\(Design.shortDate(firstDay)) – \(Design.dateLabel(today))")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 0)
                Picker("Zeitraum", selection: $range) {
                    ForEach(StatisticsRange.allCases) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Zeitraum")
                .frame(width: 223)
            }

            HStack(spacing: 10) {
                summaryTile(
                    "Aktive Tage", icon: "calendar", value: snapshot.activeDays, tone: palette.accentWash
                )
                summaryTile(
                    "Check-in-Tage", icon: "face.smiling", value: snapshot.checkInDays, tone: palette.lilac
                )
                summaryTile(
                    "Tagebuchtage", icon: "book.closed", value: snapshot.journalDays, tone: palette.peach
                )
            }

            MoodHistoryPanel(days: snapshot.days, samples: snapshot.mood, question: $question, palette: palette)
            HabitHistoryPanel(statistics: snapshot.habits, palette: palette)
        }
    }

    private func summaryTile(_ title: String, icon: String, value: Int, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text("\(value)")
                .font(.system(size: 29, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.ink)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.muted)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text("\(value) von \(range.rawValue) Tagen"))
    }
}

private struct MoodHistoryPanel: View {
    let days: [Day]
    let samples: [MoodSample]
    @Binding var question: MoodQuestion
    let palette: Palette

    @State private var selectedIndex: Int?

    private var selected: MoodSample? {
        guard let selectedIndex else { return nil }
        return samples.first { $0.index == selectedIndex }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                Text("Check-in-Verlauf")
                    .font(Design.section)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Picker("Check-in-Frage", selection: $question) {
                    ForEach(MoodQuestion.allCases) { question in
                        Text(question.statisticsLabel).tag(question)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .accessibilityLabel("Check-in-Frage")
                .frame(width: 152)
            }

            if samples.isEmpty {
                Text("Für „\(question.statisticsLabel)“ gibt es in diesem Zeitraum noch keine Antworten.")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .frame(minHeight: 50, alignment: .leading)
            } else {
                chart
                    .frame(height: 175)

                Text(chartDetail)
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelSurface())
        .onChange(of: question) { selectedIndex = nil }
        .onChange(of: days) { selectedIndex = nil }
    }

    private var chartDetail: String {
        if let selected {
            return "\(Design.dateLabel(selected.day)) · \(selected.rating) von 6"
        }
        let average = Double(samples.reduce(0) { $0 + $1.rating }) / Double(samples.count)
        let formatted = average.formatted(.number.precision(.fractionLength(1)).locale(Design.german))
        let coverage = samples.count == 1 ? "1 Antwort" : "\(samples.count) Antworten"
        return "Ø \(formatted) von 6 · \(coverage)"
    }

    private var chart: some View {
        let tickCount = days.count == 7 ? 4 : 6
        let ticks = (0..<tickCount).map { $0 * (days.count - 1) / (tickCount - 1) }

        return Chart {
            if let selected {
                RuleMark(x: .value("Tag", selected.index))
                    .foregroundStyle(palette.muted.opacity(0.35))
                    .lineStyle(StrokeStyle(dash: [3, 3]))
                    .accessibilityHidden(true)
            }

            ForEach(samples) { sample in
                LineMark(
                    x: .value("Tag", sample.index),
                    y: .value("Antwort", sample.rating),
                    series: .value("Tagesfolge", sample.segment)
                )
                .foregroundStyle(palette.accent)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .accessibilityHidden(true)

                PointMark(x: .value("Tag", sample.index), y: .value("Antwort", sample.rating))
                    .foregroundStyle(palette.accent)
                    .symbolSize(selected?.id == sample.id ? 70 : 31)
                    .accessibilityLabel(Design.dateLabel(sample.day))
                    .accessibilityValue(Text("\(sample.rating) von 6"))
            }
        }
        .chartXScale(domain: 0...(days.count - 1), range: .plotDimension(padding: 24))
        .chartYScale(domain: 1...6, range: .plotDimension(padding: 5))
        .chartXSelection(value: $selectedIndex)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisTick().foregroundStyle(palette.line)
                if let index = value.as(Int.self), days.indices.contains(index) {
                    AxisValueLabel {
                        Text(Design.shortDate(days[index]))
                            .font(.caption2)
                            .foregroundStyle(palette.muted)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [1, 2, 3, 4, 5, 6]) { _ in
                AxisGridLine().foregroundStyle(palette.line)
                AxisValueLabel().foregroundStyle(palette.muted)
            }
        }
        .accessibilityLabel("Check-in-Verlauf, \(question.statisticsLabel)")
        .accessibilityHint("Zeigt die vorhandenen Antworten auf einer Skala von 1 bis 6")
    }
}

private struct HabitHistoryPanel: View {
    let statistics: [HabitPeriodStatistics]
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Gewohnheiten")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)

            if statistics.isEmpty {
                Text("In diesem Zeitraum gab es keine Gewohnheiten.")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            } else {
                ForEach(statistics) { row in
                    HabitHistoryRow(statistics: row, palette: palette)
                        .padding(.top, 12)
                        .overlay(alignment: .top) {
                            Rectangle().fill(palette.line).frame(height: 1)
                        }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelSurface())
    }
}

private struct HabitHistoryRow: View {
    let statistics: HabitPeriodStatistics
    let palette: Palette

    private var statuses: [(title: String, count: Int, tint: Color)] {
        [
            ("Ja", statistics.answers.yes, palette.accent),
            ("Nein", statistics.answers.no, palette.muted.opacity(0.73)),
            ("Offen", statistics.answers.open, palette.line)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(statistics.habit.name)
                .font(.headline)
                .foregroundStyle(palette.ink)
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    ForEach(statuses, id: \.title) { status in
                        Rectangle()
                            .fill(status.tint)
                            .frame(width: proxy.size.width * CGFloat(status.count) / CGFloat(statistics.answers.total))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            HStack(spacing: 14) {
                ForEach(statuses, id: \.title) { status in
                    HStack(spacing: 4) {
                        Circle().fill(status.tint).frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text("\(status.title) \(status.count)")
                            .monospacedDigit()
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(palette.muted)

            if let week = statistics.currentWeek {
                Text("Diese Woche \(week.completed) von \(week.target)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.ink)
            }
            if statistics.weeksWithAnswers > 0 {
                Text("Wochenziel erreicht in \(statistics.attainedWeeks) von \(statistics.weeksWithAnswers) abgeschlossenen Wochen mit Antworten")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private extension MoodQuestion {
    var statisticsLabel: String {
        switch self {
        case .feelings: "Stimmung"
        case .energy: "Energie"
        case .calm: "Ruhe"
        case .clarity: "Abschalten"
        case .connection: "Verbundenheit"
        }
    }
}
