import SwiftData
import SwiftUI
import UIKit

/// The app shell: the background, the current section's screen, and the
/// floating tab bar (DESIGN.md 4.4 and 7.1).
///
/// The tab bar is built from a list of `AppSection` values. This view also
/// owns the design environment (theme, surface style, motion tilt) and sets
/// it once for everything below.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var settingsQuery: [AppSettings]

    @State private var selection: AppSection = DebugLaunch.startTab ?? .track
    @State private var motion = SLMotionProvider(source: .still)
    @State private var router = AppRouter()
    @State private var now = AppNow(clock: DebugLaunch.clock(dayStart: .midnight))
    /// Shake to undo and its banner (DESIGN.md 8.3).
    @State private var logUndo = LogUndo()
    /// The file widgets read (DESIGN.md section 10).
    @State private var widgets = WidgetRefresher(file: DebugLaunch.usesAppStore ? WidgetSnapshotFile.inAppGroup() : nil)
    @AppStorage(AppPreferences.shakeToUndo, store: AppPreferences.store) private var shakeToUndo = true

    private let sections = AppSection.tasksSections

    private var settings: AppSettings? { settingsQuery.first }

    /// The clock every screen and service is given: the device's time (or
    /// `-fixedNow`'s), with the day start from the settings, so its `today`
    /// is the app's day (DESIGN.md 6.1).
    private var clock: any AppClock {
        RootView.clock(for: settings)
    }

    private static func clock(for settings: AppSettings?) -> any AppClock {
        DebugLaunch.clock(dayStart: DayStart(minutes: settings?.dayStartMinutes ?? 0))
    }

    private var theme: SLTheme {
        SLTheme.darkTinted(
            hex: settings?.glassTintHex ?? SLPalette.defaultTintHex,
            dynamicTypeSize: dynamicTypeSize,
            increasedContrast: contrast == .increased
        )
    }

    var body: some View {
        @Bindable var router = router
        ZStack(alignment: .bottom) {
            SLBackground()

            screen(for: selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // The keyboard belongs to a sheet; the page behind it stays
                // where it is.
                .ignoresSafeArea(.keyboard, edges: .bottom)
                // VoiceOver reads the page before the tab bar, as it is
                // drawn, rather than the bar first. The bar, later, also
                // takes a touch where the page scrolls under it.
                .accessibilitySortPriority(1)

            SLTabBar(sections: sections, selection: $selection)
                .ignoresSafeArea(.keyboard, edges: .bottom)

            // Hears a shake on every screen (DESIGN.md 8.3).
            ShakeCatcher(onShake: handleShake)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)

            // Keeps the first-run flags (DESIGN.md 7.11).
            FirstRunWatcher()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .slSheet(item: $router.sheet, isCompact: \.isCompact) { route in
            switch route {
            case .addTask:
                AddTaskSheet()
            case .guidedTask:
                GuidedTaskSheet()
            case .manualTask:
                TaskEditSheet(task: nil, appDay: clock.appDay)
            case .editTask(let task):
                TaskEditSheet(task: task, appDay: clock.appDay)
            case .editDay(let task, let day):
                DayEditSheet(task: task, day: day, clock: clock, weekStart: settings?.weekStart ?? 1)
            case .trendGraph:
                TrendSheet()
            case .eraseData:
                EraseDataSheet()
            case .categories:
                CategoriesSheet()
            case .trackFilter:
                TrackFilterSheet()
            case .enterValue(let request):
                ValueEntrySheet(request: request, clock: clock)
            case .importValues(let task):
                ValueImportSheet(task: task, clock: clock)
            case .importHistory:
                HistoryImportSheet(clock: clock, weekStart: settings?.weekStart ?? 1)
            case .clearTask(let request):
                ClearTaskSheet(request: request, clock: clock)
            case .editNotes(let task):
                NotesSheet(task: task)
            }
        }
        // Over every screen and sheet.
        .overlay(alignment: .top) {
            UndoBannerView(undo: logUndo, onRedo: redo, onUndo: confirmUndo)
        }
        .slDesign(
            theme: theme,
            surfaceStyle: settings?.surfaceStyle ?? .flat,
            tilt: motion.tilt
        )
        .environment(router)
        .environment(logUndo)
        .environment(\.appClock, clock)
        .environment(\.appNow, now)
        // "Now" moves on every minute, at the day start, when the clock or
        // the time zone changes, and when the app comes forward
        // (DESIGN.md 8.4). The system's day-changed notification comes at
        // midnight, which is not the app's rollover unless the day starts
        // at midnight, so the day start has its own timer.
        .background {
            TimelineView(.everyMinute) { timeline in
                Color.clear.onChange(of: timeline.date, initial: true) { refreshNow() }
            }
        }
        .task(id: [now.today.ordinal, now.dayStart.minutes]) {
            await waitForRollover()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            refreshNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange)) { _ in
            refreshNow()
        }
        // A new day start moves "now" (and perhaps today) at once.
        .onChange(of: settings?.dayStartMinutes) { refreshNow() }
        // OPEN: 12.5 there is no light theme yet, so the app is always dark.
        .preferredColorScheme(.dark)
        .task {
            let settings = AppSettings.ensureExists(in: context)
            if let minutes = DebugLaunch.dayStartMinutes {
                settings.dayStartMinutes = minutes
                try? context.save()
            }
            // The settings just read, not the query, which may not have
            // caught up yet: sample data fills in the app's today.
            SampleData.installIfRequested(context: context, clock: RootView.clock(for: settings))
            if DebugLaunch.changesTasks {
                DebugLaunch.applyTaskChanges(context: context, clock: RootView.clock(for: settings))
            }
            if DebugLaunch.welcomeSeen {
                AppPreferences.store.set(true, forKey: AppPreferences.hasHadTasks)
            }
            if DebugLaunch.setIcon != nil || DebugLaunch.setNotes != nil {
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
                DebugLaunch.applyIcon(to: tasks)
                DebugLaunch.applyNotes(to: tasks)
                try? context.save()
            }
            if let filter = DebugLaunch.startFilter(categories: (try? context.fetch(FetchDescriptor<TaskCategory>())) ?? []) {
                AppPreferences.store.set(
                    TrackFilterMemory.encode(filter, on: RootView.clock(for: settings).today),
                    forKey: AppPreferences.trackFilter
                )
            }
            refreshNow()
            rebuildRemindersAndWidgets()
            switch DebugLaunch.openSheet {
            case "add": router.sheet = .manualTask
            case "choose": router.sheet = .addTask
            case "guided": router.sheet = .guidedTask
            case "edit":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                let named = DebugLaunch.editTask.flatMap { name in tasks.first { $0.name == name } }
                if let task = named ?? tasks.first {
                    router.sheet = .editTask(task)
                }
            case "day":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                let named = DebugLaunch.editTask.flatMap { name in tasks.first { $0.name == name } }
                if let task = named ?? tasks.first {
                    let today = RootView.clock(for: settings).today
                    router.sheet = .editDay(task, DebugLaunch.editDay(DebugLaunch.editDay, today: today))
                }
            case "value":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                let named = DebugLaunch.editTask.flatMap { name in tasks.first { $0.name == name } }
                if let task = named ?? tasks.first(where: \.tracksValue) {
                    router.sheet = .enterValue(ValueEntryRequest(task: task, weekStart: settings.weekStart) { _ in })
                }
            case "import":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                let named = DebugLaunch.editTask.flatMap { name in tasks.first { $0.name == name } }
                if let task = named ?? tasks.first(where: \.tracksValue) {
                    router.sheet = .importValues(task)
                }
            case "clear":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                if let task = DebugLaunch.editTask.flatMap({ name in tasks.first { $0.name == name } }) ?? tasks.first {
                    router.sheet = .clearTask(ClearRequest(task: task, weekStart: settings.weekStart) { _ in })
                }
            case "notes":
                let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
                let named = DebugLaunch.editTask.flatMap { name in tasks.first { $0.name == name } }
                if let task = named ?? tasks.first {
                    router.sheet = .editNotes(task)
                }
            case "trend": router.sheet = .trendGraph
            case "erase": router.sheet = .eraseData
            case "history": router.sheet = .importHistory
            case "categories": router.sheet = .categories
            case "filter": router.sheet = .trackFilter
            default: break
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshNow()
                rebuildRemindersAndWidgets()
            }
            updateMotion()
        }
        // Reminders and the widget snapshot are rebuilt whenever a task is
        // saved or an entry changes (DESIGN.md section 10).
        .onChange(of: router.changeCount) {
            rebuildRemindersAndWidgets()
            logUndo.routerChanged(to: router.changeCount)
        }
        .onChange(of: reduceMotion) { updateMotion() }
        .onChange(of: settings?.effectsEnabled) { updateMotion() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            updateMotion()
        }
    }

    /// The phone was shaken. Ignored when Shake to Undo is off in the
    /// system's settings (Accessibility › Touch) or in the app's, and while
    /// the clear sheet is asking about a task's logs itself.
    private func handleShake() {
        guard ShakeUndoPolicy.responds(systemAllows: UIAccessibility.isShakeToUndoEnabled, appSetting: shakeToUndo) else { return }
        if case .clearTask = router.sheet { return }
        logUndo.shake(context: context, clock: clock, voiceOver: UIAccessibility.isVoiceOverRunning)
    }

    private func confirmUndo(_ prompt: UndoPrompt) {
        logUndo.confirm(
            prompt,
            context: context,
            clock: clock,
            weekStart: settings?.weekStart ?? 1,
            router: router,
            voiceOver: UIAccessibility.isVoiceOverRunning
        )
    }

    private func redo() {
        logUndo.redo(
            context: context,
            clock: clock,
            weekStart: settings?.weekStart ?? 1,
            router: router,
            voiceOver: UIAccessibility.isVoiceOverRunning
        )
    }

    /// Motion runs only in the foreground, and never with Reduce Motion,
    /// Low Power Mode or the app's own effects switch off (DESIGN.md 9.5).
    private func updateMotion() {
        let allowed = scenePhase == .active
            && !reduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && (settings?.effectsEnabled ?? true)
        if allowed {
            motion.start()
        } else {
            motion.stop()
        }
    }

    /// The reminders and the widget snapshot, both worked out from the
    /// store and today, change together (DESIGN.md section 10).
    private func rebuildRemindersAndWidgets() {
        ReminderCoordinator.reschedule(context: context, clock: clock, weekStart: settings?.weekStart ?? 1)
        widgets.refresh(context: context, clock: clock, settings: settings)
    }

    /// Reads the clock again. A new day (a rollover, or a new day start)
    /// also rebuilds the reminders, whose plan starts from today, and the
    /// widget snapshot.
    private func refreshNow() {
        let fresh = AppNow(clock: clock)
        guard fresh != now else { return }
        let newDay = fresh.today != now.today || fresh.dayStart != now.dayStart
        now = fresh
        if newDay {
            rebuildRemindersAndWidgets()
        }
    }

    /// Sleeps until the app's day ends, at the next day start, then rolls
    /// over. Restarted (by its task id) for each new day and day start.
    private func waitForRollover() async {
        let clock = self.clock
        let wait = clock.appDay.end(of: clock.today).timeIntervalSince(clock.now)
        if wait > 0 {
            try? await Task.sleep(for: .seconds(wait))
        }
        if !Task.isCancelled {
            refreshNow()
        }
    }

    @ViewBuilder
    private func screen(for section: AppSection) -> some View {
        switch section {
        case .track: TrackView()
        case .trends: TrendsView()
        case .tasks: TaskListView()
        case .settings: SettingsView()
        }
    }
}
