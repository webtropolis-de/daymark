import SwiftUI

struct HabitForm: View {
    private enum Rhythm: String, CaseIterable, Identifiable {
        case daily = "Täglich"
        case weekdays = "Feste Tage"
        case weekly = "Wochenziel"

        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var nameFocused: Bool
    @State private var name: String
    @State private var rhythm: Rhythm
    @State private var target: Int
    @State private var weekdays: Set<Weekday>
    @State private var showArchiveConfirmation = false

    let store: DaybookStore
    let habit: Habit?
    let today: Day
    let onSave: () -> Void

    init(store: DaybookStore, habit: Habit?, today: Day, onSave: @escaping () -> Void) {
        self.store = store
        self.habit = habit
        self.today = today
        self.onSave = onSave
        _name = State(initialValue: habit?.name ?? "")
        let schedule = habit?.plannedSchedule ?? habit?.schedule ?? .daily
        switch schedule {
        case .daily:
            _rhythm = State(initialValue: .daily)
            _target = State(initialValue: 3)
            _weekdays = State(initialValue: [])
        case let .weekly(goal):
            _rhythm = State(initialValue: .weekly)
            _target = State(initialValue: goal)
            _weekdays = State(initialValue: [])
        case let .weekdays(days):
            _rhythm = State(initialValue: .weekdays)
            _target = State(initialValue: 3)
            _weekdays = State(initialValue: days)
        }
    }

    private var schedule: HabitSchedule {
        switch rhythm {
        case .daily: .daily
        case .weekdays: .weekdays(weekdays)
        case .weekly: .weekly(target)
        }
    }

    private var rhythmDescription: String {
        switch rhythm {
        case .daily: "Die Gewohnheit ist jeden Tag geplant."
        case .weekdays: "Nur die gewählten Tage zählen für deine Serie."
        case .weekly: "Du kannst jeden Tag antworten. Für deine Serie zählt das Wochenziel."
        }
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            Text(habit == nil ? "Neue Gewohnheit" : "Gewohnheit bearbeiten")
                .font(Design.section)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.callout.weight(.medium))
                TextField("z. B. Sport machen", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .accessibilityLabel("Name der Gewohnheit")
                if cleanName.count > 80 {
                    Text("Der Name darf höchstens 80 Zeichen lang sein.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Picker("Rhythmus", selection: $rhythm) {
                    ForEach(Rhythm.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Rhythmus")

                if rhythm == .weekly {
                    Stepper("Mindestens \(target)× pro Woche", value: $target, in: 1...7)
                        .accessibilityLabel("Wochenziel")
                        .accessibilityValue("\(target) Tage pro Woche")
                }
                if rhythm == .weekdays {
                    HStack(spacing: 5) {
                        ForEach(Weekday.allCases) { day in
                            Toggle(day.shortTitle, isOn: weekdaySelection(day))
                                .toggleStyle(.button)
                                .accessibilityLabel(day.title)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Geplante Wochentage")
                }
                Text(rhythmDescription)
                    .font(.callout)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)

                if let habit, schedule.isValid, schedule != habit.schedule {
                    let start = store.scheduleEditStartsOn(for: habit, on: today)
                    Text("Der neue Rhythmus gilt ab \(Design.dateLabel(start)).")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                }
            }

            HStack {
                if habit != nil {
                    Button("Archivieren") { showArchiveConfirmation = true }
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(habit == nil ? "Hinzufügen" : "Sichern", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(cleanName.isEmpty || cleanName.count > 80 || !schedule.isValid)
            }
        }
        .padding(24)
        .frame(width: 414)
        .onAppear { nameFocused = true }
        .alert("Gewohnheit archivieren?", isPresented: $showArchiveConfirmation, presenting: habit) { habit in
            Button("Abbrechen", role: .cancel) {}
            Button("Archivieren", role: .destructive) {
                store.archiveHabit(habit, on: today)
                dismiss()
            }
        } message: { habit in
            Text("„\(habit.name)“ verschwindet aus den täglichen Fragen. Bisherige Antworten bleiben im Verlauf.")
        }
    }

    private func weekdaySelection(_ day: Weekday) -> Binding<Bool> {
        Binding {
            weekdays.contains(day)
        } set: { selected in
            if selected {
                weekdays.insert(day)
            } else {
                weekdays.remove(day)
            }
        }
    }

    private func save() {
        if let habit {
            store.editHabit(habit, name: cleanName, schedule: schedule, on: today)
        } else {
            store.addHabit(name: cleanName, schedule: schedule, on: today)
        }
        dismiss()
        onSave()
    }
}
