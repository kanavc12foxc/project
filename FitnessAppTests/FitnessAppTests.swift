import XCTest
import FitnessAI
import FitnessContracts
import FitnessData
@testable import FitnessApp

@MainActor
final class FitnessAppTests: XCTestCase {

    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "FitnessAppTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    // MARK: - B2, Tab-Return & App Close/Reopen Pain-Report Tests

    func testFailedPainReportSaveClearsPriorWorkoutTip() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .workout)

        let viewModel = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await viewModel.load()
        XCTAssertEqual(viewModel.tip?.action, .workout)
        XCTAssertNil(viewModel.errorMessage)

        store.shouldFailSaveCheckIn = true
        await viewModel.setSafetyCheckIn(true)

        XCTAssertNil(viewModel.tip, "Failed pain report save must clear prior workout/walk tip")
        XCTAssertNotNil(viewModel.errorMessage, "Failed pain report save must surface errorMessage")
    }

    func testFailedTipReloadAfterPainReportClearsPriorWalkTip() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .walk)

        let viewModel = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await viewModel.load()
        XCTAssertEqual(viewModel.tip?.action, .walk)

        tipProvider.shouldFail = true
        await viewModel.setSafetyCheckIn(true)

        XCTAssertNil(viewModel.tip, "Failed reload after pain report must clear prior walk tip")
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testFailedPainReportSaveDoesNotShowWorkoutOrWalkAfterTabReturn() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .workout)

        let viewModel = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await viewModel.load()
        XCTAssertEqual(viewModel.tip?.action, .workout)

        // Pain report fails to save
        store.shouldFailSaveCheckIn = true
        await viewModel.setSafetyCheckIn(true)
        XCTAssertNil(viewModel.tip)
        XCTAssertNotNil(viewModel.errorMessage)

        // User switches tabs and returns -> TodayView.onAppear calls load()
        await viewModel.load()
        XCTAssertNil(viewModel.tip, "Workout or walk tip must NOT reappear after switching tabs and returning")
        XCTAssertTrue(viewModel.isSafetyCheckInActive)
        XCTAssertNotNil(viewModel.errorMessage)

        // Even if storage recovers on a later return, retrying persists the pain report -> REST (safetyHold)
        store.shouldFailSaveCheckIn = false
        await viewModel.load()
        XCTAssertEqual(viewModel.tip?.action, .rest)
        XCTAssertEqual(viewModel.tip?.matchedRule, .safetyHold)
        XCTAssertTrue(viewModel.isSafetyCheckInActive)
    }

    func testFailedPainReportFollowedByCloseAndReopenDoesNotShowWorkoutOrWalk() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let tomorrow = LocalDay(year: 2026, month: 12, day: 30)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .walk)

        // 1. User opens app, sees WALK tip, then reports pain while storage fails
        let firstLaunchVM = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await firstLaunchVM.load()
        XCTAssertEqual(firstLaunchVM.tip?.action, .walk)

        store.shouldFailSaveCheckIn = true
        await firstLaunchVM.setSafetyCheckIn(true)
        XCTAssertNil(firstLaunchVM.tip)

        // 2. User closes and reopens the app (brand-new TodayViewModel) while storage still fails
        let reopenedVMWhileFailing = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await reopenedVMWhileFailing.load()
        XCTAssertNil(reopenedVMWhileFailing.tip, "Workout or walk tip must NOT appear after reopening the app on the same day")
        XCTAssertTrue(reopenedVMWhileFailing.isSafetyCheckInActive)
        XCTAssertNotNil(reopenedVMWhileFailing.errorMessage)

        // 3. User closes and reopens again once storage recovers -> persists safety hold (REST)
        store.shouldFailSaveCheckIn = false
        let reopenedVMRecovered = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await reopenedVMRecovered.load()
        XCTAssertEqual(reopenedVMRecovered.tip?.action, .rest)
        XCTAssertEqual(reopenedVMRecovered.tip?.matchedRule, .safetyHold)
        XCTAssertTrue(reopenedVMRecovered.isSafetyCheckInActive)

        // 4. Next day with fresh check-in cleared: pending marker from yesterday does not block tomorrow
        let failingTomorrowVM = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { tomorrow }, userDefaults: defaults)
        await failingTomorrowVM.load()
        XCTAssertEqual(failingTomorrowVM.tip?.action, .walk)
    }

    func testFailedClearSafetyCheckInKeepsSafetyActiveAndClearsTip() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        try? store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .workout)

        let viewModel = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)
        await viewModel.load()
        XCTAssertEqual(viewModel.tip?.matchedRule, .safetyHold)
        XCTAssertTrue(viewModel.isSafetyCheckInActive)

        store.shouldFailClearCheckIn = true
        await viewModel.setSafetyCheckIn(false)

        XCTAssertNil(viewModel.tip)
        XCTAssertTrue(viewModel.isSafetyCheckInActive)
        XCTAssertEqual(viewModel.errorMessage, "Could not save your update to check_ins.json. Please try again.")
    }

    func testMissingHealthDataOnSimulatorHealthKitSourceReturnsNilMetrics() async {
        let source = HealthKitActivitySource()
        let snapshot = await source.fetchSnapshot(for: LocalDay(year: 2026, month: 12, day: 29))
        XCTAssertEqual(snapshot.sourceKind, .healthKit)
        XCTAssertEqual(snapshot.previousSevenDays.count, 7)
        XCTAssertNil(snapshot.today.steps)
        XCTAssertNil(snapshot.today.distanceMeters)
    }

    func testStaleInFlightLoadDoesNotOverwritePainReport() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .workout)
        tipProvider.delay = .milliseconds(80)

        let viewModel = TodayViewModel(tipProvider: tipProvider, store: store, todayProvider: { today }, userDefaults: defaults)

        let slowLoad = Task { await viewModel.load() }
        try? await Task.sleep(for: .milliseconds(15))
        tipProvider.delay = nil
        await viewModel.setSafetyCheckIn(true)
        await slowLoad.value

        XCTAssertEqual(viewModel.tip?.action, .rest)
        XCTAssertEqual(viewModel.tip?.matchedRule, .safetyHold)
        XCTAssertTrue(viewModel.isSafetyCheckInActive)
    }

    // MARK: - Day Rollover Tests

    func testLogWorkoutAndWeighInRefreshSelectedDateAcrossMidnight() {
        let store = FailingCheckInStore()
        final class DayBox: @unchecked Sendable {
            var day: LocalDay
            init(_ day: LocalDay) { self.day = day }
        }
        let currentDay = DayBox(LocalDay(year: 2026, month: 12, day: 29))
        let workoutVM = LogWorkoutViewModel(store: store, todayProvider: { currentDay.day })
        let weighInVM = WeeklyWeighInViewModel(store: store, todayProvider: { currentDay.day })

        XCTAssertEqual(LocalDay.from(workoutVM.selectedDate), currentDay.day)
        XCTAssertEqual(LocalDay.from(weighInVM.selectedDate), currentDay.day)

        currentDay.day = LocalDay(year: 2026, month: 12, day: 30)
        workoutVM.load()
        weighInVM.load()

        XCTAssertEqual(LocalDay.from(workoutVM.selectedDate), currentDay.day)
        XCTAssertEqual(LocalDay.from(weighInVM.selectedDate), currentDay.day)
    }

    // MARK: - Weight Parsing & Input-to-Display kg Tests

    func testWeightParsingSupportsDotAndComma() {
        XCTAssertEqual(WeeklyWeighInViewModel.parseWeight("72.5"), 72.5)
        XCTAssertEqual(WeeklyWeighInViewModel.parseWeight("72,5"), 72.5)
        XCTAssertEqual(WeeklyWeighInViewModel.parseWeight("  72,5  "), 72.5)
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight(""))
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight("0"))
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight("-5,5"))
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight("abc"))
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight("72,5.1"))
        XCTAssertNil(WeeklyWeighInViewModel.parseWeight("1,2,3"))
    }

    func testWeighInInputToDisplayedTextStoresAndLabelsKg() throws {
        let store = FailingCheckInStore()
        let viewModel = WeeklyWeighInViewModel(store: store, todayProvider: { LocalDay(year: 2026, month: 12, day: 29) })

        viewModel.weightText = "72,5"
        XCTAssertTrue(viewModel.saveWeighIn())
        XCTAssertNil(viewModel.inlineError)

        let stored = try store.loadWeighIns()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored[0].weightKg, 72.5, accuracy: 0.0001)
        XCTAssertEqual(stored[0].enteredUnit, .kg)

        let displayed = viewModel.formattedWeight(for: viewModel.weighIns[0])
        XCTAssertEqual(displayed, "72.5 kg")

        // Even a legacy entry with enteredUnit == .lb displays its weightKg labeled in kg
        let legacyEntry = WeighInEntry(
            day: LocalDay(year: 2026, month: 12, day: 28),
            weightKg: 80.0,
            enteredUnit: .lb
        )
        XCTAssertEqual(viewModel.formattedWeight(for: legacyEntry), "80.0 kg")
    }

    // MARK: - Milestone 2 Integration & Safety Tests

    func testProfileIncompleteHidesWorkoutPlan() async throws {
        let (defaults, suiteName) = makeDefaults()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessAppTests.\(UUID().uuidString)", isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today })
        try SchemaMigrator(store: store).migrateIfNeeded()
        let templateGenerator = TemplateReasonGenerator()
        let tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: FakeActivityDataSource(preset: .normal),
            reasonGenerator: templateGenerator,
            templateGenerator: templateGenerator
        )

        let viewModel = TodayViewModel(tipProvider: tipService, store: store, todayProvider: { today }, userDefaults: defaults)
        await viewModel.load()

        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.tip?.action, .workout)
        XCTAssertEqual(viewModel.tip?.isProfileComplete, false)
        XCTAssertNil(viewModel.tip?.workoutPlan)
        XCTAssertEqual(viewModel.tip?.reason.source, .template)
        XCTAssertEqual(viewModel.tip?.disclaimer, DailyTip.defaultDisclaimer)
    }

    func testOtherOrUnsureMovementLimitHidesWorkoutPlan() async throws {
        let (defaults, suiteName) = makeDefaults()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessAppTests.\(UUID().uuidString)", isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today })
        try SchemaMigrator(store: store).migrateIfNeeded()

        let profileVM = ProfileGoalsViewModel(store: store)
        profileVM.ageText = "34"
        profileVM.weightText = "72,5"
        profileVM.toggleMovementLimit(.otherOrUnsure)
        XCTAssertTrue(profileVM.save())

        let templateGenerator = TemplateReasonGenerator()
        let tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: FakeActivityDataSource(preset: .normal),
            reasonGenerator: templateGenerator,
            templateGenerator: templateGenerator
        )

        let todayVM = TodayViewModel(tipProvider: tipService, store: store, todayProvider: { today }, userDefaults: defaults)
        await todayVM.load()

        XCTAssertEqual(todayVM.tip?.action, .rest)
        XCTAssertEqual(todayVM.tip?.matchedRule, .movementLimitHold)
        XCTAssertNotNil(todayVM.tip?.safetyMessage)
        XCTAssertNil(todayVM.tip?.workoutPlan)
    }

    func testPainFeedbackPausesProgressionAcrossRestartAndExplicitClearResumesWithoutAutoIncrement() async throws {
        let (defaults, suiteName) = makeDefaults()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessAppTests.\(UUID().uuidString)", isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let threeDaysAgo = today.adding(days: -3)
        let fourDaysAgo = today.adding(days: -4)

        func makeStore() -> LocalJSONStore {
            LocalJSONStore(directoryURL: tempDir, todayProvider: { today })
        }

        func makeLogVM(store: LocalJSONStore, selectedDay: LocalDay) -> LogWorkoutViewModel {
            let progressionEngine = ProgressionEngine()
            return LogWorkoutViewModel(
                store: store,
                milestone2Store: store,
                todayProvider: { selectedDay },
                applyFeedbackHandler: { workoutId, rating, day in
                    try AppContainer.persistFeedbackAndProgression(
                        workoutId: workoutId,
                        rating: rating,
                        day: day,
                        store: store,
                        progressionEngine: progressionEngine
                    )
                },
                clearPainHoldHandler: {
                    let current = try store.loadProgressionState()
                    let next = progressionEngine.clearPainHold(from: current)
                    try store.saveProgressionState(next)
                    return next
                },
                acceptSuggestionHandler: {
                    let current = try store.loadProgressionState()
                    let next = progressionEngine.acceptSuggestion(from: current)
                    try store.saveProgressionState(next)
                    return next
                }
            )
        }

        func makeTodayVM(store: LocalJSONStore) -> TodayViewModel {
            let templateGenerator = TemplateReasonGenerator()
            let progressionEngine = ProgressionEngine()
            let tipService = DailyTipService(
                store: store,
                milestone2Store: store,
                activitySource: FakeActivityDataSource(preset: .normal),
                reasonGenerator: templateGenerator,
                templateGenerator: templateGenerator
            )
            return TodayViewModel(
                tipProvider: tipService,
                store: store,
                todayProvider: { today },
                userDefaults: defaults,
                clearPainHoldHandler: {
                    let current = try store.loadProgressionState()
                    let next = progressionEngine.clearPainHold(from: current)
                    try store.saveProgressionState(next)
                    return next
                }
            )
        }

        // 1. Save complete profile with weeklyWorkoutTarget = 3 so 2 prior workouts don't hit weekly target.
        let initialStore = makeStore()
        try SchemaMigrator(store: initialStore).migrateIfNeeded()
        try initialStore.saveProfile(UserProfile(age: 32, weightKg: 70.0, movementLimits: [.knee]))
        try initialStore.saveGoals(UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 7000))

        // 2. First workout (4 days ago) rated Too Easy -> suggests 2x9; user confirms -> 2x9.
        let logVM = makeLogVM(store: initialStore, selectedDay: today)
        logVM.selectedDate = fourDaysAgo.toDate()!
        logVM.durationText = "30"
        logVM.selectedFeedback = .tooEasy
        XCTAssertTrue(logVM.saveWorkout())
        XCTAssertEqual(logVM.progressionState.sets, 2)
        XCTAssertEqual(logVM.progressionState.reps, 8)
        XCTAssertEqual(logVM.progressionState.pendingSuggestion, ProgressionSuggestion(sets: 2, reps: 9))
        XCTAssertTrue(logVM.acceptProgressionSuggestion())
        XCTAssertEqual(logVM.progressionState.sets, 2)
        XCTAssertEqual(logVM.progressionState.reps, 9)
        XCTAssertFalse(logVM.progressionState.isPausedForPain)

        // 3. Second workout (3 days ago) rated Pain -> pauses progression at 2x9.
        logVM.selectedDate = threeDaysAgo.toDate()!
        logVM.durationText = "25"
        logVM.selectedFeedback = .pain
        XCTAssertTrue(logVM.saveWorkout())
        XCTAssertTrue(logVM.progressionState.isPausedForPain)
        XCTAssertEqual(logVM.progressionState.sets, 2)
        XCTAssertEqual(logVM.progressionState.reps, 9)

        // 4. Simulate app restart with fresh ViewModels reading from the same directory.
        let restartedStore = makeStore()
        let restartedLogVM = makeLogVM(store: restartedStore, selectedDay: today)
        restartedLogVM.load()
        XCTAssertTrue(restartedLogVM.progressionState.isPausedForPain)
        XCTAssertEqual(restartedLogVM.progressionState.sets, 2)
        XCTAssertEqual(restartedLogVM.progressionState.reps, 9)

        let restartedTodayVM = makeTodayVM(store: restartedStore)
        await restartedTodayVM.load()
        XCTAssertEqual(restartedTodayVM.tip?.action, .rest)
        XCTAssertEqual(restartedTodayVM.tip?.matchedRule, .painFeedbackHold)
        XCTAssertTrue(restartedTodayVM.tip?.isProgressionPausedForPain ?? false)
        XCTAssertNotNil(restartedTodayVM.tip?.safetyMessage)
        XCTAssertNil(restartedTodayVM.tip?.workoutPlan)

        // 5. Explicit pain clear resumes workout plan at 2x9 without auto-incrementing.
        await restartedTodayVM.clearPainHold()
        XCTAssertEqual(restartedTodayVM.tip?.action, .workout)
        XCTAssertEqual(restartedTodayVM.tip?.matchedRule, .noRecentWorkout)
        XCTAssertFalse(restartedTodayVM.tip?.isProgressionPausedForPain ?? true)
        XCTAssertNil(restartedTodayVM.tip?.safetyMessage)
        let plan = try XCTUnwrap(restartedTodayVM.tip?.workoutPlan)
        XCTAssertFalse(plan.exercises.isEmpty)
        XCTAssertTrue(plan.exercises.allSatisfy { $0.sets == 2 && $0.reps == 9 })
        XCTAssertFalse(plan.exercises.contains { $0.exercise.excludedBy.contains(.knee) })
    }

    func testProfileGoalsViewModelValidationAndDecimalCommaPersistence() throws {
        let store = FailingCheckInStore()
        let viewModel = ProfileGoalsViewModel(store: store)
        viewModel.load()

        // Missing profile never invents age or weight
        XCTAssertEqual(viewModel.ageText, "")
        XCTAssertEqual(viewModel.weightText, "")
        XCTAssertFalse(viewModel.isProfileComplete)
        XCTAssertEqual(viewModel.weeklyWorkoutTarget, 2)
        XCTAssertEqual(viewModel.dailyStepGoalText, "7000")

        // Validation errors surface FitnessError descriptions
        viewModel.ageText = "17"
        viewModel.weightText = "72,5"
        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.inlineError, FitnessError.invalidAge(age: 17).localizedDescription)

        viewModel.ageText = "34"
        viewModel.weightText = "0"
        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.inlineError, FitnessError.invalidWeight(weightKg: 0).localizedDescription)

        viewModel.weightText = "72,5"
        viewModel.dailyStepGoalText = "999"
        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.inlineError, FitnessError.invalidDailyStepGoal(steps: 999).localizedDescription)

        // Valid save persists across reload
        viewModel.dailyStepGoalText = "8,500"
        viewModel.incrementWeeklyTarget()
        viewModel.toggleMovementLimit(.lowerBack)
        viewModel.selectGender(.woman)
        XCTAssertTrue(viewModel.save())
        XCTAssertNil(viewModel.inlineError)
        XCTAssertTrue(viewModel.isProfileComplete)

        let reloadedVM = ProfileGoalsViewModel(store: store)
        reloadedVM.load()
        XCTAssertTrue(reloadedVM.isProfileComplete)
        XCTAssertEqual(reloadedVM.ageText, "34")
        XCTAssertEqual(reloadedVM.weightText, "72.5")
        XCTAssertEqual(reloadedVM.weeklyWorkoutTarget, 3)
        XCTAssertEqual(reloadedVM.dailyStepGoalText, "8500")
        XCTAssertEqual(reloadedVM.selectedMovementLimits, [.lowerBack])
        XCTAssertEqual(reloadedVM.selectedGender, .woman)
    }

    func testMigrationFailurePreventsPlanDisplay() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let store = FailingCheckInStore()
        let tipProvider = StubDailyTipProvider(store: store, defaultAction: .workout)
        let migrationError = FitnessError.migrationFailed(detail: "Corrupt workouts.json").localizedDescription

        let viewModel = TodayViewModel(
            tipProvider: tipProvider,
            store: store,
            todayProvider: { today },
            userDefaults: defaults,
            migrationErrorMessage: migrationError
        )
        await viewModel.load()

        XCTAssertNil(viewModel.tip)
        XCTAssertEqual(viewModel.errorMessage, migrationError)
    }

    func testAppContainerUsesOnDeviceAdviceGeneratorAndInitializesAllViewModels() {
        let container = AppContainer()
        XCTAssertTrue(container.reasonGenerator is OnDeviceAdviceGenerator)
        XCTAssertTrue(container.templateGenerator is TemplateReasonGenerator)
        XCTAssertIdentical(container.makeProfileGoalsViewModel(), container.profileGoalsViewModel)
        XCTAssertIdentical(container.makeTodayViewModel(), container.todayViewModel)
        XCTAssertIdentical(container.makeLogWorkoutViewModel(), container.logWorkoutViewModel)
        XCTAssertIdentical(container.makeWeeklyWeighInViewModel(), container.weeklyWeighInViewModel)
    }

    func testPainFeedbackPersistenceFailsClosedWhenProgressionOrFeedbackSaveFails() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = LocalDay(year: 2026, month: 12, day: 29)
        let twoDaysAgo = today.adding(days: -2)
        let store = FailingCheckInStore()
        try store.saveProfile(UserProfile(age: 30, weightKg: 70.0, movementLimits: []))
        try store.saveGoals(UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000))

        let progressionEngine = ProgressionEngine()
        let templateGenerator = TemplateReasonGenerator()
        let tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: FakeActivityDataSource(preset: .normal),
            reasonGenerator: templateGenerator,
            templateGenerator: templateGenerator
        )

        let logVM = LogWorkoutViewModel(
            store: store,
            milestone2Store: store,
            todayProvider: { today },
            applyFeedbackHandler: { workoutId, rating, day in
                try AppContainer.persistFeedbackAndProgression(
                    workoutId: workoutId,
                    rating: rating,
                    day: day,
                    store: store,
                    progressionEngine: progressionEngine
                )
            }
        )

        // Case 1: progression_state write fails on Pain feedback -> must not record Pain feedback cleanly or succeed.
        store.shouldFailSaveProgressionState = true
        logVM.selectedDate = twoDaysAgo.toDate()!
        logVM.durationText = "20"
        logVM.selectedFeedback = .pain
        XCTAssertFalse(logVM.saveWorkout())
        XCTAssertNotNil(logVM.inlineError)
        XCTAssertTrue(store.feedback.isEmpty, "Failed progression write must happen before saving feedback")
        XCTAssertFalse(store.progressionState.isPausedForPain)

        // Case 2: progression_state write succeeds (isPausedForPain == true), then feedback write fails -> Today stays fail-closed (REST / painFeedbackHold).
        store.shouldFailSaveProgressionState = false
        store.shouldFailSaveFeedback = true
        let latestWorkout = try XCTUnwrap(store.workouts.first)
        XCTAssertFalse(logVM.submitFeedback(.pain, for: latestWorkout))
        XCTAssertNotNil(logVM.inlineError)
        XCTAssertTrue(store.progressionState.isPausedForPain)
        XCTAssertTrue(store.feedback.isEmpty)

        let todayVM = TodayViewModel(tipProvider: tipService, store: store, todayProvider: { today }, userDefaults: defaults)
        await todayVM.load()
        XCTAssertEqual(todayVM.tip?.action, .rest)
        XCTAssertEqual(todayVM.tip?.matchedRule, .painFeedbackHold)
        XCTAssertNil(todayVM.tip?.workoutPlan)
    }

    func testExperienceLevelStartingPrescriptionAndPreservingExistingProgress() throws {
        let store = FailingCheckInStore()
        let vm = ProfileGoalsViewModel(store: store)
        vm.ageText = "28"
        vm.weightText = "65.0"

        vm.selectedExperience = .some
        XCTAssertTrue(vm.save())
        XCTAssertEqual(store.progressionState.sets, 2)
        XCTAssertEqual(store.progressionState.reps, 10)

        vm.selectedExperience = .regular
        XCTAssertTrue(vm.save())
        XCTAssertEqual(store.progressionState.sets, 2)
        XCTAssertEqual(store.progressionState.reps, 12)

        vm.selectedExperience = .other
        vm.experienceOtherText = "Walked casually"
        XCTAssertTrue(vm.save())
        XCTAssertEqual(store.progressionState.sets, 2)
        XCTAssertEqual(store.progressionState.reps, 8)

        // Once workout feedback exists, saving profile preserves progression.
        let existingProgress = ProgressionState(sets: 3, reps: 11, isPausedForPain: false, painHoldSinceDay: nil)
        store.progressionState = existingProgress
        store.feedback = [WorkoutFeedback(workoutId: UUID(), day: LocalDay(year: 2026, month: 12, day: 29), rating: .justRight)]
        vm.selectedExperience = .new
        XCTAssertTrue(vm.save())
        XCTAssertEqual(store.progressionState, existingProgress)
    }

    func testLogWorkoutViewModelManualPickAndClearTooHardPause() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FitnessAppTooHardVM-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = LocalJSONStore(directoryURL: dir, todayProvider: { today })
        let engine = ProgressionEngine()

        let logVM = LogWorkoutViewModel(
            store: store,
            milestone2Store: store,
            todayProvider: { today },
            applyFeedbackHandler: { workoutId, rating, day in
                try AppContainer.persistFeedbackAndProgression(
                    workoutId: workoutId,
                    rating: rating,
                    day: day,
                    store: store,
                    progressionEngine: engine
                )
            },
            clearTooHardHoldHandler: {
                let next = engine.clearTooHardHold(from: try store.loadProgressionState())
                try store.saveProgressionState(next)
                return next
            },
            setManualProgressionHandler: { sets, reps in
                let next = engine.setManualPrescription(sets: sets, reps: reps, on: try store.loadProgressionState())
                try store.saveProgressionState(next)
                return next
            }
        )

        // TooHard at 2x8 pauses progression and blocks manual pick
        logVM.durationText = "20"
        logVM.selectedFeedback = .tooHard
        XCTAssertTrue(logVM.saveWorkout())
        XCTAssertTrue(logVM.progressionState.isPausedForTooHard)
        XCTAssertFalse(logVM.setManualPrescription(sets: 2, reps: 10))
        XCTAssertEqual(logVM.progressionState.reps, 8)

        // Clearing too-hard pause allows manual pick
        XCTAssertTrue(logVM.clearTooHardPause())
        XCTAssertFalse(logVM.progressionState.isPausedForTooHard)
        XCTAssertTrue(logVM.setManualPrescription(sets: 2, reps: 10))
        XCTAssertEqual(logVM.progressionState.sets, 2)
        XCTAssertEqual(logVM.progressionState.reps, 10)
    }
}

// MARK: - Test Doubles

private final class FailingCheckInStore: LocalStore, Milestone2Store, @unchecked Sendable {
    var shouldFailSaveCheckIn = false
    var shouldFailClearCheckIn = false
    var shouldFailSaveFeedback = false
    var shouldFailSaveProgressionState = false
    var checkIn: DailyCheckIn?
    var workouts: [WorkoutEntry] = []
    var weighIns: [WeighInEntry] = []
    var profile: UserProfile?
    var goals: UserGoals = .default()
    var feedback: [WorkoutFeedback] = []
    var progressionState: ProgressionState = .initial()
    var templateHistory: TemplateHistory = TemplateHistory()
    var schemaMetadata: SchemaMetadata?

    func loadWorkouts() throws -> [WorkoutEntry] { workouts }
    func saveWorkout(_ entry: WorkoutEntry) throws { workouts.append(entry) }
    func deleteWorkout(id: UUID) throws { workouts.removeAll { $0.id == id } }

    func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn? {
        checkIn?.day == day ? checkIn : nil
    }

    func loadCheckIns() throws -> [DailyCheckIn] {
        checkIn.map { [$0] } ?? []
    }

    func saveCheckIn(_ checkIn: DailyCheckIn) throws {
        if shouldFailSaveCheckIn {
            throw FitnessError.storageWriteFailed(fileName: "check_ins.json", detail: "Simulated disk error")
        }
        self.checkIn = checkIn
    }

    func clearCheckIn(for day: LocalDay) throws {
        if shouldFailClearCheckIn {
            throw FitnessError.storageWriteFailed(fileName: "check_ins.json", detail: "Simulated disk error")
        }
        if checkIn?.day == day { checkIn = nil }
    }

    func loadWeighIns() throws -> [WeighInEntry] { weighIns }
    func saveWeighIn(_ entry: WeighInEntry) throws { weighIns.append(entry) }
    func deleteWeighIn(id: UUID) throws { weighIns.removeAll { $0.id == id } }

    func loadProfile() throws -> UserProfile? { profile }
    func saveProfile(_ profile: UserProfile) throws { self.profile = profile }
    func loadGoals() throws -> UserGoals { goals }
    func saveGoals(_ goals: UserGoals) throws { self.goals = goals }
    func loadFeedback() throws -> [WorkoutFeedback] { feedback }
    func saveFeedback(_ feedback: WorkoutFeedback) throws {
        if shouldFailSaveFeedback {
            throw FitnessError.storageWriteFailed(fileName: "workout_feedback.json", detail: "Simulated disk error")
        }
        self.feedback.append(feedback)
    }
    func loadProgressionState() throws -> ProgressionState { progressionState }
    func saveProgressionState(_ state: ProgressionState) throws {
        if shouldFailSaveProgressionState {
            throw FitnessError.storageWriteFailed(fileName: "progression_state.json", detail: "Simulated disk error")
        }
        progressionState = state
    }
    func loadTemplateHistory() throws -> TemplateHistory { templateHistory }
    func saveTemplateHistory(_ history: TemplateHistory) throws { templateHistory = history }
    func loadSchemaMetadata() throws -> SchemaMetadata? { schemaMetadata }
    func saveSchemaMetadata(_ metadata: SchemaMetadata) throws { schemaMetadata = metadata }
}

private final class StubDailyTipProvider: DailyTipProviding, @unchecked Sendable {
    private let store: FailingCheckInStore
    private let defaultAction: RecommendationAction
    var shouldFail = false
    var delay: Duration?

    init(store: FailingCheckInStore, defaultAction: RecommendationAction) {
        self.store = store
        self.defaultAction = defaultAction
    }

    func loadDailyTip(for today: LocalDay) async throws -> DailyTip {
        if let delay {
            try await Task.sleep(for: delay)
        }
        if shouldFail {
            throw FitnessError.storageReadFailed(fileName: "workouts.json", detail: "Simulated read failure")
        }
        if try store.loadCheckIn(for: today)?.status == .painOrUnwell {
            return DailyTip(
                day: today,
                action: .rest,
                matchedRule: .safetyHold,
                safetyMessage: "Talk to a professional.",
                reason: ReasonOutput(oneLineReason: "Rest today.", source: .safetyStatic),
                stepSummary: StepSummary(todaySteps: 5000, todayDistanceMeters: 3800, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .nearAverage(deltaSteps: 0, percentDiff: 0)),
                workedOutToday: false,
                workedOutYesterday: false,
                workedOutTwoDaysAgo: false,
                activitySource: .fake
            )
        }
        let rule: MatchedRule = defaultAction == .walk ? .singleRecentWorkout : .noRecentWorkout
        return DailyTip(
            day: today,
            action: defaultAction,
            matchedRule: rule,
            safetyMessage: nil,
            reason: ReasonOutput(oneLineReason: "Deterministic reason.", source: .deterministicFallback),
            stepSummary: StepSummary(todaySteps: 5000, todayDistanceMeters: 3800, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .nearAverage(deltaSteps: 0, percentDiff: 0)),
            workedOutToday: false,
            workedOutYesterday: defaultAction == .walk,
            workedOutTwoDaysAgo: false,
            activitySource: .fake
        )
    }
}
