import XCTest
import FitnessContracts
@testable import FitnessApp

@MainActor
final class HistoryTrendsAwardsViewModelTests: XCTestCase {

    private struct StubError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct MockCalorieEstimator: CalorieEstimating {
        func estimateNetActiveKcal(kind: WorkoutKind, durationMinutes: Int, weightKg: Double) -> Double? {
            guard durationMinutes > 0, weightKg > 0 else { return nil }
            return Double(durationMinutes) * 5.0
        }
    }

    private final class MockActivitySource: ActivityDataSource, @unchecked Sendable {
        let sourceKind: ActivitySourceKind = .healthKit
        var snapshot: ActivitySnapshot

        init(snapshot: ActivitySnapshot) {
            self.snapshot = snapshot
        }

        func requestAuthorizationIfNeeded() async {}

        func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot {
            snapshot
        }
    }

    private final class InMemoryStore: LocalStore, Milestone2Store, Milestone3Store, @unchecked Sendable {
        var workouts: [WorkoutEntry] = []
        var checkIns: [LocalDay: DailyCheckIn] = [:]
        var weighIns: [WeighInEntry] = []
        var profile: UserProfile?
        var goals: UserGoals = .default()
        var feedback: [WorkoutFeedback] = []
        var progressionState: ProgressionState = ProgressionState(sets: 3, reps: 8, isPausedForPain: false, painHoldSinceDay: nil)
        var templateHistory: TemplateHistory = TemplateHistory()
        var schemaMetadata: SchemaMetadata?
        var moveGoals: MoveGoals = .default()
        var pauseState: PauseState = .active()
        var securitySettings: AppSecuritySettings = .default()
        var activityHistory: [DailyHistoryRecord] = []
        var awards: [AwardItem] = []
        var summaryPreferences: SummaryPreferences = .default
        var routes: [WorkoutRoute] = []
        var heartRateLogs: [WorkoutHeartRateLog] = []

        var historyReadError: Error?
        var awardsReadError: Error?
        var checkInReadError: Error?
        var summaryPreferencesWriteError: Error?
        var saveHistoryCallCount = 0
        var saveAwardsCallCount = 0

        func loadWorkouts() throws -> [WorkoutEntry] { workouts }
        func saveWorkout(_ entry: WorkoutEntry) throws { workouts.append(entry) }
        func deleteWorkout(id: UUID) throws { workouts.removeAll { $0.id == id } }

        func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn? {
            if let checkInReadError { throw checkInReadError }
            return checkIns[day]
        }
        func loadCheckIns() throws -> [DailyCheckIn] {
            if let checkInReadError { throw checkInReadError }
            return Array(checkIns.values)
        }
        func saveCheckIn(_ checkIn: DailyCheckIn) throws { checkIns[checkIn.day] = checkIn }
        func clearCheckIn(for day: LocalDay) throws { checkIns[day] = nil }

        func loadWeighIns() throws -> [WeighInEntry] { weighIns }
        func saveWeighIn(_ entry: WeighInEntry) throws { weighIns.append(entry) }
        func deleteWeighIn(id: UUID) throws { weighIns.removeAll { $0.id == id } }

        func loadProfile() throws -> UserProfile? { profile }
        func saveProfile(_ profile: UserProfile) throws { self.profile = profile }
        func loadGoals() throws -> UserGoals { goals }
        func saveGoals(_ goals: UserGoals) throws { self.goals = goals }
        func loadFeedback() throws -> [WorkoutFeedback] { feedback }
        func saveFeedback(_ feedback: WorkoutFeedback) throws { self.feedback.append(feedback) }
        func loadProgressionState() throws -> ProgressionState { progressionState }
        func saveProgressionState(_ state: ProgressionState) throws { progressionState = state }
        func loadTemplateHistory() throws -> TemplateHistory { templateHistory }
        func saveTemplateHistory(_ history: TemplateHistory) throws { templateHistory = history }
        func loadSchemaMetadata() throws -> SchemaMetadata? { schemaMetadata }
        func saveSchemaMetadata(_ metadata: SchemaMetadata) throws { schemaMetadata = metadata }

        func loadMoveGoals() throws -> MoveGoals { moveGoals }
        func saveMoveGoals(_ goals: MoveGoals) throws { moveGoals = goals }
        func loadPauseState() throws -> PauseState { pauseState }
        func savePauseState(_ state: PauseState) throws { pauseState = state }
        func loadSecuritySettings() throws -> AppSecuritySettings { securitySettings }
        func saveSecuritySettings(_ settings: AppSecuritySettings) throws { securitySettings = settings }

        func loadActivityHistory() throws -> [DailyHistoryRecord] {
            if let historyReadError { throw historyReadError }
            return activityHistory
        }

        func saveActivityHistory(_ records: [DailyHistoryRecord]) throws {
            saveHistoryCallCount += 1
            activityHistory = records
        }

        func loadAwards() throws -> [AwardItem] {
            if let awardsReadError { throw awardsReadError }
            return awards
        }

        func saveAwards(_ awards: [AwardItem]) throws {
            saveAwardsCallCount += 1
            self.awards = awards
        }

        func loadSummaryPreferences() throws -> SummaryPreferences { summaryPreferences }
        func saveSummaryPreferences(_ prefs: SummaryPreferences) throws {
            if let summaryPreferencesWriteError { throw summaryPreferencesWriteError }
            summaryPreferences = prefs
        }
        func loadRoutes() throws -> [WorkoutRoute] { routes }
        func saveRoute(_ route: WorkoutRoute) throws { routes.append(route) }
        func loadHeartRateLogs() throws -> [WorkoutHeartRateLog] { heartRateLogs }
        func saveHeartRateLog(_ log: WorkoutHeartRateLog) throws { heartRateLogs.append(log) }
    }

    func testPeriodSwitchingAndSteppingBlockedPastToday() async {
        let today = LocalDay(year: 2026, month: 12, day: 28) // Monday
        let yesterday = today.adding(days: -1) // Sunday (prior week)
        let store = InMemoryStore()
        store.workouts = [
            WorkoutEntry(day: today, kind: .walk, durationMinutes: 30),
            WorkoutEntry(day: yesterday, kind: .strength, durationMinutes: 20)
        ]
        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 6000, distanceMeters: 4200, activeEnergyBurnedKcal: 250),
                previousSevenDays: [
                    DailyActivity(day: yesterday, steps: 4000, distanceMeters: 2800, activeEnergyBurnedKcal: 180)
                ],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()

        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.selectedPeriod, .week)
        XCTAssertFalse(vm.canStepForward, "Cannot step forward past today")
        XCTAssertEqual(vm.periodSummary?.workoutCount, 1)
        XCTAssertEqual(vm.periodSummary?.totalSteps, 6000)

        vm.stepBackward()
        XCTAssertTrue(vm.canStepForward)
        XCTAssertEqual(vm.periodSummary?.workoutCount, 1)
        XCTAssertEqual(vm.periodSummary?.totalSteps, 4000)

        vm.stepForward()
        XCTAssertFalse(vm.canStepForward)

        vm.selectPeriod(.month)
        XCTAssertEqual(vm.periodSummary?.workoutCount, 2)
        XCTAssertEqual(vm.periodSummary?.totalSteps, 10000)

        vm.selectPeriod(.day)
        XCTAssertEqual(vm.periodSummary?.workoutCount, 1)
    }

    func testPainDaysFromCheckInFeedbackAndProgressionPreventAward() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let d1 = today.adding(days: -2)
        let d2 = today.adding(days: -1)
        let w1 = WorkoutEntry(day: d1, kind: .walk, durationMinutes: 20)
        let w2 = WorkoutEntry(day: d2, kind: .strength, durationMinutes: 20)
        let w3 = WorkoutEntry(day: today, kind: .cardio, durationMinutes: 20)

        let store = InMemoryStore()
        store.workouts = [w1, w2, w3]
        store.checkIns[d1] = DailyCheckIn(day: d1, status: .painOrUnwell)
        store.feedback = [WorkoutFeedback(workoutId: w2.id, day: d2, rating: .pain)]
        store.progressionState = ProgressionState(
            sets: 3,
            reps: 8,
            isPausedForPain: true,
            painHoldSinceDay: today
        )

        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 2000, distanceMeters: 1500, activeEnergyBurnedKcal: 100),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()

        let firstWorkout = vm.awards.first { $0.id == "first_workout" }
        XCTAssertNotNil(firstWorkout)
        XCTAssertNil(firstWorkout?.earnedOn, "Pain days from check-in, feedback, and progression must not earn milestones")
    }

    func testCorruptHistorySurfacesErrorAndNeverOverwritesFiles() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let store = InMemoryStore()
        store.historyReadError = StubError(message: "Corrupt activity_history.json")
        store.awards = [AwardItem(id: "first_workout", title: "First workout", detail: "Detail", earnedOn: today)]

        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 200),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()

        XCTAssertEqual(vm.errorMessage, "Corrupt activity_history.json")
        XCTAssertEqual(store.saveHistoryCallCount, 0)
        XCTAssertEqual(store.saveAwardsCallCount, 0)
    }

    func testTrendsPeriodToggleSwitchesBetween7And30Days() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let store = InMemoryStore()
        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 220),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()
        XCTAssertEqual(vm.trendsReport?.periodDays, 7)

        vm.selectTrendsPeriodDays(30)
        XCTAssertEqual(vm.trendsReport?.periodDays, 30)
    }

    func testTodayViewModelSavesSummaryPreferencesPreservingShowWeighIn() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let store = InMemoryStore()
        store.summaryPreferences = SummaryPreferences(
            showMoveProgress: true,
            showDailyTip: true,
            showSteps: true,
            showWeeklyWorkouts: true,
            showTrends: true,
            showAwards: true,
            showWeighIn: false
        )

        let vm = TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWalkTip),
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()
        XCTAssertFalse(vm.summaryPreferences.showWeighIn)

        var updated = vm.summaryPreferences
        updated.showSteps = false
        updated.showTrends = false
        let saved = await vm.saveSummaryPreferences(updated)

        XCTAssertTrue(saved)
        XCTAssertFalse(store.summaryPreferences.showSteps)
        XCTAssertFalse(store.summaryPreferences.showTrends)
        XCTAssertFalse(store.summaryPreferences.showWeighIn, "showWeighIn must remain untouched")
    }

    func testDeletingWorkoutOlderThanSevenDaysUpdatesWorkoutCount() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let oldDay = today.adding(days: -12)
        let store = InMemoryStore()
        store.activityHistory = [
            DailyHistoryRecord(
                day: oldDay,
                activeKcal: 210,
                goalKcal: 300,
                isPaused: false,
                steps: 4500,
                distanceMeters: 3000,
                workoutCount: 1,
                hasEstimate: false
            )
        ]
        // Workout was deleted from store.workouts; only history record remains with stale workoutCount: 1.
        store.workouts = []

        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 220),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()

        XCTAssertNil(vm.errorMessage)
        let updatedOldRecord = store.activityHistory.first { $0.day == oldDay }
        XCTAssertEqual(updatedOldRecord?.workoutCount, 0)

        // Also verify when activitySource is nil (snapshot == nil path).
        store.activityHistory = [
            DailyHistoryRecord(
                day: oldDay,
                activeKcal: 210,
                goalKcal: 300,
                isPaused: false,
                steps: 4500,
                distanceMeters: 3000,
                workoutCount: 2,
                hasEstimate: false
            )
        ]
        let vmWithoutSource = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: nil,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vmWithoutSource.load()

        XCTAssertNil(vmWithoutSource.errorMessage)
        XCTAssertEqual(store.activityHistory.first { $0.day == oldDay }?.workoutCount, 0)
    }

    func testCorruptCheckInFailsClosedWithoutWritingHistoryOrAwards() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let store = InMemoryStore()
        store.checkInReadError = StubError(message: "Corrupt check_ins.json")
        store.workouts = [WorkoutEntry(day: today, kind: .walk, durationMinutes: 20)]

        let source = MockActivitySource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 220),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )

        let vm = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: source,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()

        XCTAssertEqual(vm.errorMessage, "Corrupt check_ins.json")
        XCTAssertEqual(store.saveHistoryCallCount, 0)
        XCTAssertEqual(store.saveAwardsCallCount, 0)
    }

    func testTodayViewModelSaveSummaryPreferencesFailureAndLoadErrorClearsTrendsAndAwards() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let yesterday = today.adding(days: -1)
        let store = InMemoryStore()
        store.activityHistory = [
            DailyHistoryRecord(day: yesterday, activeKcal: 180, goalKcal: 300, isPaused: false, steps: 4000, distanceMeters: 2800, workoutCount: 1, hasEstimate: false),
            DailyHistoryRecord(day: today, activeKcal: 240, goalKcal: 300, isPaused: false, steps: 5000, distanceMeters: 3500, workoutCount: 1, hasEstimate: false)
        ]
        store.awards = [AwardItem(id: "first_workout", title: "First workout", detail: "Detail", earnedOn: today)]

        let vm = TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWalkTip),
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            calorieEstimator: MockCalorieEstimator(),
            todayProvider: { today }
        )

        await vm.load()
        XCTAssertNotNil(vm.recentTrendsSentence)
        XCTAssertEqual(vm.awards.count, 1)

        // Saving summary preferences fails and returns false (used by CustomSummarySheet to show inline error).
        store.summaryPreferencesWriteError = StubError(message: "Disk full")
        var updated = vm.summaryPreferences
        updated.showSteps = false
        let saved = await vm.saveSummaryPreferences(updated)
        XCTAssertFalse(saved)
        XCTAssertEqual(vm.errorMessage, "Disk full")
        XCTAssertTrue(vm.summaryPreferences.showSteps)

        // Instantiate CustomSummarySheet with failing handler to verify type/signature compilation.
        _ = CustomSummarySheet(initialPreferences: vm.summaryPreferences) { prefs in
            await vm.saveSummaryPreferences(prefs)
        }

        // Subsequent load error must clear stale trends sentence and awards.
        store.historyReadError = StubError(message: "Corrupt activity_history.json")
        await vm.load()
        XCTAssertNil(vm.recentTrendsSentence)
        XCTAssertTrue(vm.awards.isEmpty)
    }
}
