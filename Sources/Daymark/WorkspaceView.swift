import SwiftUI

struct WorkspaceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openWindow) private var openWindow
    @Bindable var navigation: WorkspaceNavigation

    let store: DaybookStore
    let avatarSeed: Int
    let onWindowReady: (OpenWindowAction) -> Void

    init(
        store: DaybookStore,
        navigation: WorkspaceNavigation,
        avatarSeed: Int,
        onWindowReady: @escaping (OpenWindowAction) -> Void
    ) {
        self.store = store
        self.navigation = navigation
        self.avatarSeed = avatarSeed
        self.onWindowReady = onWindowReady
    }

    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 162, ideal: 184, max: 205)
        } detail: {
            VStack(spacing: 0) {
                if let message = store.errorMessage {
                    HStack {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if store.canRetrySaving {
                            Button("Erneut sichern") { store.retrySaving() }
                        }
                    }
                        .font(.callout)
                        .padding(.horizontal, 34)
                        .padding(.vertical, 12)
                        .background(palette.accentWash)
                        .foregroundStyle(palette.ink)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 23) {
                        header
                        pageBody
                    }
                    .frame(maxWidth: 900, alignment: .leading)
                    .padding(.horizontal, 34)
                    .padding(.top, 24)
                    .padding(.bottom, 35)
                    .frame(maxWidth: .infinity)
                }
                .id(navigation.page)
            }
            .background(palette.canvas)
        }
        .tint(palette.accent)
        .onAppear { onWindowReady(openWindow) }
        .sheet(item: $navigation.habitForm) { request in
            HabitForm(store: store, habit: request.habit, today: navigation.today) {
                if request.habit == nil { navigation.jumpToToday() }
            }
        }
    }

    private var sidebar: some View {
        List(selection: $navigation.page) {
            ForEach(WorkspacePage.allCases) { page in
                Label {
                    Text(page.rawValue)
                        .font(.system(size: 13, weight: navigation.page == page ? .semibold : .regular))
                } icon: {
                    Image(systemName: page.icon)
                        .font(.system(size: 13, weight: .medium))
                }
                .frame(minHeight: 26)
                .tag(page)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .frame(width: 34, height: 34)
                    .background(palette.hero, in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                Text("Daymark")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 17)
            .padding(.vertical, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SettingsLink {
                HStack(spacing: 8) {
                    if avatarSeed != 0 {
                        DaymarkAvatar(seed: avatarSeed)
                            .frame(width: 26, height: 26)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "gearshape")
                            .accessibilityHidden(true)
                    }
                    Text("Einstellungen")
                }
                .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 17)
            .padding(.vertical, 14)
        }
        .background(palette.sidebar)
    }

    @ViewBuilder
    private var header: some View {
        let day = navigation.day
        let subtitle = day == navigation.today
            ? "Heute · \(Design.dateLabel(day))"
            : Design.dateLabel(day)

        if navigation.page == .daybook {
            dayHeader(day, subtitle: subtitle)
        } else {
            PageHeader(title: navigation.page.rawValue, subtitle: navigation.page.showsDayControls ? subtitle : nil) {
                if navigation.page.showsDayControls {
                    DateControls(day: $navigation.day, today: navigation.today)
                }
            }
        }
    }

    private func dayHeader(_ day: Day, subtitle: String) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Text(subtitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.muted)
                Text(day.date.formatted(.dateTime.weekday(.wide).locale(Design.german)))
                    .font(.system(size: 47, weight: .medium, design: .rounded))
                    .tracking(-1.3)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                DateControls(day: $navigation.day, today: navigation.today)
                    .padding(.top, 5)
            }
            Spacer(minLength: 0)
            DaymarkAnimation(.daylight)
                .frame(minWidth: 165, idealWidth: 263, maxWidth: 291)
                .frame(height: 154)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 27)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.hero, in: RoundedRectangle(cornerRadius: 24))
    }

    @ViewBuilder
    private var pageBody: some View {
        switch navigation.page {
        case .daybook:
            DaybookView(
                store: store,
                day: navigation.day,
                today: navigation.today,
                onSelectDay: { navigation.day = $0 },
                onEdit: { navigation.habitForm = $0 },
                onNavigate: { navigation.page = $0 }
            )
        case .mood:
            MoodView(store: store, day: navigation.day)
        case .journal:
            JournalView(store: store, day: navigation.day)
                .id(navigation.day)
        case .history:
            HistoryView(
                store: store,
                today: navigation.today,
                onOpenDay: { open($0, page: .daybook) },
                onOpenJournal: { open($0, page: .journal) }
            )
        case .weekReview:
            WeekReviewView(store: store, today: navigation.today, avatarSeed: avatarSeed) {
                open($0, page: .daybook)
            }
        case .statistics:
            StatisticsView(store: store, today: navigation.today)
        }
    }

    private func open(_ day: Day, page: WorkspacePage) {
        navigation.day = day
        navigation.page = page
    }
}

private struct DateControls: View {
    @Binding var day: Day
    let today: Day

    var body: some View {
        HStack(spacing: 6) {
            Button { day = day.adding(days: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 31, height: 31)
            }
            .accessibilityLabel("Vorheriger Tag")
            .help("Vorheriger Tag")

            Button { day = today } label: {
                Text("Heute").padding(.horizontal, 13).frame(height: 31)
            }
            .disabled(day == today)
            .help("Zum heutigen Tag")

            Button { day = day.adding(days: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 31, height: 31)
            }
            .disabled(day >= today)
            .accessibilityLabel("Nächster Tag")
            .help("Nächster Tag")
        }
        .buttonStyle(TileButtonStyle())
    }
}
