import SwiftUI

struct HabitForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var nameFocused: Bool
    @State private var name: String
    @State private var weekly: Bool
    @State private var target: Int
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
        if case let .weekly(goal) = schedule {
            _weekly = State(initialValue: true)
            _target = State(initialValue: goal)
        } else {
            _weekly = State(initialValue: false)
            _target = State(initialValue: 3)
        }
    }

    private var schedule: HabitSchedule { weekly ? .weekly(target) : .daily }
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
                Picker("Rhythmus", selection: $weekly) {
                    Text("Täglich").tag(false)
                    Text("Wochenziel").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Rhythmus")

                if weekly {
                    Stepper("Mindestens \(target)× pro Woche", value: $target, in: 1...7)
                        .accessibilityLabel("Wochenziel")
                        .accessibilityValue("\(target) Tage pro Woche")
                }
                Text(weekly ? "Du antwortest jeden Tag. Für deine Serie zählt das Wochenziel." : "Jedes Ja verlängert deine Tages-Serie.")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)

                if let habit, schedule != habit.schedule {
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
                    .disabled(cleanName.isEmpty || cleanName.count > 80)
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
