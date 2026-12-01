import SwiftUI

struct MoodView: View {
    let store: DaybookStore
    let day: Day

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var completionPlayID = 0

    private var palette: Palette { Palette(colorScheme) }

    private var questions: [MoodQuestion] { MoodQuestion.allCases }

    var body: some View {
        let answered = questions.count { store.mood(for: $0, on: day) != nil }
        let isComplete = store.isCheckInComplete(on: day)

        VStack(alignment: .leading, spacing: 13) {
            introduction(answered, isComplete: isComplete)

            VStack(spacing: 9) {
                ForEach(questions) { question in
                    let answer = store.mood(for: question, on: day)
                    MoodQuestionRow(
                        question: question,
                        answer: answer,
                        palette: palette
                    ) { value in
                        store.setMood(value, for: question, on: day)
                    }
                }
            }
        }
        .onChange(of: day) { completionPlayID = 0 }
    }

    private func introduction(_ answered: Int, isComplete: Bool) -> some View {
        let today = day == .today
        let title = today ? "Für heute fertig" : "Check-in abschließen"
        return HStack(spacing: 14) {
            HStack(spacing: 10) {
                progressIndicator(answered, isComplete: isComplete)
                VStack(alignment: .leading, spacing: 4) {
                    if isComplete {
                        Text(today ? "Für heute abgeschlossen" : "Check-in abgeschlossen")
                            .font(.subheadline.weight(.semibold))
                    } else {
                        Text("Du kannst Fragen offenlassen.")
                            .font(.subheadline)
                    }
                    Text("\(answered) von \(questions.count) beantwortet")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.muted)
                }
            }
            .foregroundStyle(palette.ink)
            Spacer(minLength: 0)

            if isComplete {
                Button("Check-in wieder öffnen") { setComplete(false) }
                    .buttonStyle(.bordered)
                    .tint(palette.accent)
            } else {
                Button(title) { setComplete(true) }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
            }
        }
        .frame(minHeight: 42)
        .padding(.horizontal, 17)
        .padding(.vertical, 7)
        .background(palette.accentWash, in: RoundedRectangle(cornerRadius: 18))
    }

    private func setComplete(_ isComplete: Bool) {
        store.setCheckInComplete(isComplete, on: day)
        if isComplete && day == .today && store.isCheckInComplete(on: day) {
            completionPlayID += 1
        } else {
            completionPlayID = 0
        }
    }

    @ViewBuilder
    private func progressIndicator(_ answered: Int, isComplete: Bool) -> some View {
        Group {
            if isComplete {
                if day == .today && completionPlayID > 0 && !reduceMotion {
                    DaymarkAnimation(.celebration, playID: completionPlayID)
                        .frame(width: 42, height: 42)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(palette.accent)
                }
            } else {
                HStack(spacing: 4) {
                    ForEach(1...questions.count, id: \.self) { position in
                        Circle()
                            .fill(position <= answered ? palette.accent : palette.accent.opacity(0.20))
                            .frame(width: 6, height: 6)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct MoodQuestionRow: View {
    let question: MoodQuestion
    let answer: Int?
    let palette: Palette
    let onChange: (Int?) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20)

        ViewThatFits(in: .horizontal) {
            inlineLayout(scaleWidth: 326)
            inlineLayout(scaleWidth: 228)

            VStack(alignment: .leading, spacing: 8) {
                prompt
                scale
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(palette.surface, in: shape)
        .overlay {
            shape.strokeBorder(palette.line, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(question.title)
    }

    private func inlineLayout(scaleWidth: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 14) {
            prompt
                .frame(minWidth: 180, idealWidth: 180, maxWidth: .infinity, alignment: .leading)
            scale
                .frame(width: scaleWidth)
        }
    }

    private var prompt: some View {
        HStack(spacing: 10) {
            Image(systemName: question.icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.accent)
                .frame(width: 34, height: 34)
                .background(iconBackground, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)

            Text(question.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if answer != nil {
                Button {
                    onChange(nil)
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.callout)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.muted)
                .accessibilityLabel("Antwort entfernen")
                .help("Antwort entfernen")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }

    private var iconBackground: Color {
        switch question {
        case .feelings: palette.peach
        case .energy: palette.butter
        case .calm: palette.accentWash
        case .clarity: palette.lilac
        case .connection: palette.peach
        }
    }

    private var scale: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                ForEach(1...6, id: \.self) { value in
                    choice(value)
                }
            }

            HStack(alignment: .top) {
                Text(question.lowLabel)
                Spacer(minLength: 12)
                Text(question.highLabel)
                    .multilineTextAlignment(.trailing)
            }
            .font(.caption)
            .foregroundStyle(palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        }
    }

    private func choice(_ value: Int) -> some View {
        let selected = answer == value
        let label: String
        switch value {
        case 1: label = "1 von 6, \(question.lowLabel)"
        case 6: label = "6 von 6, \(question.highLabel)"
        default: label = "\(value) von 6"
        }

        return Button {
            onChange(value)
        } label: {
            VStack(spacing: 3) {
                MoodFace(value: value)
                    .stroke(style: StrokeStyle(lineWidth: 1.45, lineCap: .round, lineJoin: .round))
                    .frame(width: 22, height: 22)
                Text("\(value)")
                    .font(.caption2.weight(selected ? .bold : .medium))
                    .monospacedDigit()
            }
            .frame(minWidth: 30, maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(MoodChoiceStyle(palette: palette, selected: selected))
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct MoodChoiceStyle: ButtonStyle {
    let palette: Palette
    let selected: Bool

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        let fill = selected ? palette.accent : palette.accentWash.opacity(hovering || configuration.isPressed ? 1 : 0.5)
        let outline = selected && isFocused ? palette.onAccent : palette.accent

        configuration.label
            .foregroundStyle(selected ? palette.onAccent : palette.ink)
            .background(fill, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? outline : Color.clear, lineWidth: 2)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

private struct MoodFace: Shape {
    let value: Int

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }

        var path = Path(ellipseIn: rect.insetBy(dx: 1.1, dy: 1.1))
        for x in [CGFloat(0.35), 0.65] {
            if value == 6 {
                path.move(to: point(x - 0.055, 0.41))
                path.addQuadCurve(to: point(x + 0.055, 0.41), control: point(x, 0.30))
            } else {
                path.move(to: point(x, 0.37))
                path.addLine(to: point(x, 0.41))
            }
        }

        path.move(to: point(0.32, 0.63))
        if value == 6 {
            path.addLine(to: point(0.68, 0.63))
            path.addQuadCurve(to: point(0.32, 0.63), control: point(0.5, 0.94))
        } else {
            let curve = CGFloat(value - 3) * 0.12
            path.addQuadCurve(to: point(0.68, 0.63), control: point(0.5, 0.63 + curve))
        }
        return path
    }
}
