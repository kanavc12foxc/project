import XCTest
import SwiftUI
import FitnessContracts
import FitnessData
import FitnessAI
@testable import FitnessApp

@MainActor
final class MoveProgressAndLockTests: XCTestCase {

    // MARK: - Helpers

    private final class MockActivityDataSource: ActivityDataSource, @unchecked Sendable {
        let sourceKind: ActivitySourceKind = .healthKit
        var authorizationRequestCount = 0
        var snapshot: ActivitySnapshot

        init(snapshot: ActivitySnapshot) {
            self.snapshot = snapshot
        }

        func requestAuthorizationIfNeeded() async {
            authorizationRequestCount += 1
        }

        func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot {
            snapshot
        }
    }

    private final class MockBiometricAuthenticator: BiometricAuthenticating, @unchecked Sendable {
        var callCount = 0
        var nextResult: Result<Void, BiometricAuthError>

        init(nextResult: Result<Void, BiometricAuthError> = .success(())) {
            self.nextResult = nextResult
        }

        func authenticate(reason: String) async -> Result<Void, BiometricAuthError> {
            callCount += 1
            return nextResult
        }
    }

    private func makeTodayViewModel(
        today: LocalDay = LocalDay(year: 2026, month: 12, day: 28), // Monday
        store: PreviewLocalStore = PreviewLocalStore(),
        activitySource: MockActivityDataSource? = nil
    ) -> TodayViewModel {
        let source = activitySource ?? MockActivityDataSource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 4200, distanceMeters: 3100, activeEnergyBurnedKcal: nil),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )
        return TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWalkTip),
            store: store,
            activitySource: source,
            milestone2Store: store,
            milestone3Store: store,
            calorieEstimator: CalorieEstimator(),
            todayProvider: { today }
        )
    }

    // MARK: - Calorie Estimator

    func testCalorieEstimatorMatches2024NetMETFormula() {
        let estimator = CalorieEstimator()
        // (3.5 - 1.0) * 3.5 * 80 * 30 / 200 = 105.0 kcal
        XCTAssertEqual(estimator.estimateNetActiveKcal(kind: .strength, durationMinutes: 30, weightKg: 80) ?? -1, 105.0, accuracy: 0.01)
        // (6.0 - 1.0) * 3.5 * 80 * 30 / 200 = 210.0 kcal
        XCTAssertEqual(estimator.estimateNetActiveKcal(kind: .cardio, durationMinutes: 30, weightKg: 80) ?? -1, 210.0, accuracy: 0.01)
        // (8.3 - 1.0) * 3.5 * 80 * 30 / 200 = 306.6 kcal
        XCTAssertEqual(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 30, weightKg: 80) ?? -1, 306.6, accuracy: 0.01)
        // Invalid inputs return nil
        XCTAssertNil(estimator.estimateNetActiveKcal(kind: .walk, durationMinutes: 0, weightKg: 80))
        XCTAssertNil(estimator.estimateNetActiveKcal(kind: .walk, durationMinutes: 30, weightKg: 0))
    }

    // MARK: - Move Progress & HealthKit Lazy Auth

    func testMoveSummaryWithNilHealthKitAndManualWorkoutUsesEstimateAndNeverRequestsAuthOnLoad() async throws {
        let today = LocalDay(year: 2026, month: 12, day: 28) // Monday
        let store = PreviewLocalStore(
            workouts: [WorkoutEntry(day: today, kind: .strength, durationMinutes: 30)],
            weighIns: [],
            profile: UserProfile(age: 30, weightKg: 80)
        )
        let source = MockActivityDataSource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 3000, distanceMeters: 2200, activeEnergyBurnedKcal: nil),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )
        let viewModel = makeTodayViewModel(today: today, store: store, activitySource: source)

        await viewModel.load()

        XCTAssertEqual(source.authorizationRequestCount, 0, "HealthKit permission must not be requested on load")
        XCTAssertNil(viewModel.moveSummary?.healthKitActiveKcal)
        XCTAssertEqual(viewModel.moveSummary?.hasEstimate, true)
        XCTAssertEqual(viewModel.moveSummary?.missingWeightForEstimate, false)
        XCTAssertEqual(viewModel.moveSummary?.manualEstimateKcal ?? 0, 105.0, accuracy: 0.01)
        XCTAssertEqual(viewModel.moveSummary?.totalActiveKcal ?? 0, 105.0, accuracy: 0.01)

        await viewModel.connectHealthKitActiveEnergy()
        XCTAssertEqual(source.authorizationRequestCount, 1, "HealthKit permission requested only when user taps connect")
    }

    func testMoveSummaryFlagsMissingWeightWhenProfileAbsent() async {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let store = PreviewLocalStore(
            workouts: [WorkoutEntry(day: today, kind: .cardio, durationMinutes: 25)],
            weighIns: [],
            profile: nil
        )
        let viewModel = makeTodayViewModel(today: today, store: store)

        await viewModel.load()

        XCTAssertEqual(viewModel.moveSummary?.missingWeightForEstimate, true)
        XCTAssertEqual(viewModel.moveSummary?.hasEstimate, false)
        XCTAssertEqual(viewModel.moveSummary?.manualEstimateKcal, 0)
    }

    func testMoveSummaryDeduplicatesOverlappingAndUntimestampedWorkoutsWhenHealthKitPositive() {
        let today = LocalDay(year: 2026, month: 12, day: 28)
        let baseDate = today.toDate()!
        let hkInterval = DateInterval(start: baseDate.addingTimeInterval(3600), duration: 1800)

        let untimestamped = WorkoutEntry(day: today, kind: .strength, durationMinutes: 30, startTime: nil)
        let overlapping = WorkoutEntry(
            day: today,
            kind: .run,
            durationMinutes: 30,
            startTime: baseDate.addingTimeInterval(3900)
        )
        let separate = WorkoutEntry(
            day: today,
            kind: .walk,
            durationMinutes: 20,
            startTime: baseDate.addingTimeInterval(10800)
        )

        let summary = TodayViewModel.computeMoveSummary(
            for: today,
            moveGoals: .default(),
            pauseState: .active(),
            todayActivity: DailyActivity(
                day: today,
                steps: 5000,
                distanceMeters: 3500,
                activeEnergyBurnedKcal: 200,
                workoutIntervals: [hkInterval]
            ),
            workouts: [untimestamped, overlapping, separate],
            weightKg: 80,
            calorieEstimator: CalorieEstimator()
        )

        XCTAssertEqual(Set(summary.deduplicatedWorkoutIds), Set([untimestamped.id, overlapping.id]))
        // Only `separate` (walk, 20 min, 80 kg) = (3.5 - 1.0) * 3.5 * 80 * 20 / 200 = 70.0 kcal
        XCTAssertEqual(summary.manualEstimateKcal, 70.0, accuracy: 0.01)
        XCTAssertEqual(summary.totalActiveKcal, 270.0, accuracy: 0.01)
    }

    // MARK: - Move Goal & Weekday Overrides & Pause

    func testSaveMoveGoalsAndWeekdayOverridesAndPause() async {
        let monday = LocalDay(year: 2026, month: 12, day: 28)
        let store = PreviewLocalStore()
        let viewModel = makeTodayViewModel(today: monday, store: store)

        await viewModel.load()
        XCTAssertEqual(viewModel.moveSummary?.goalKcal, 400)

        let customGoals = MoveGoals(defaultDailyKcal: 450, weekdayOverrides: [.monday: 550])
        let saved = await viewModel.saveMoveGoals(customGoals)
        XCTAssertTrue(saved)
        XCTAssertEqual(viewModel.moveSummary?.goalKcal, 550)

        let invalidGoals = MoveGoals(defaultDailyKcal: 50, weekdayOverrides: [:])
        let rejected = await viewModel.saveMoveGoals(invalidGoals)
        XCTAssertFalse(rejected)

        let invalidPause = await viewModel.pauseMoveGoal(until: monday.adding(days: -1))
        XCTAssertFalse(invalidPause)

        let paused = await viewModel.pauseMoveGoal(until: monday.adding(days: 2))
        XCTAssertTrue(paused)
        XCTAssertEqual(viewModel.moveSummary?.isPaused, true)

        let resumed = await viewModel.resumeMoveGoal()
        XCTAssertTrue(resumed)
        XCTAssertEqual(viewModel.moveSummary?.isPaused, false)
    }

    // MARK: - Biometric Lock & Out-of-Scope

    func testProfileBiometricLockToggleRequestsAuthOnlyWhenEnabled() async {
        let store = PreviewLocalStore()
        let auth = MockBiometricAuthenticator(nextResult: .failure(.failed("Cancelled")))
        let lockController = AppLockController(isLockEnabled: false, authenticator: auth)
        let viewModel = ProfileGoalsViewModel(
            store: store,
            milestone3Store: store,
            authenticator: auth,
            lockController: lockController
        )

        viewModel.load()
        XCTAssertEqual(auth.callCount, 0)
        XCTAssertFalse(viewModel.isBiometricLockEnabled)

        // Auth fails -> stays OFF
        await viewModel.setBiometricLockEnabled(true)
        XCTAssertEqual(auth.callCount, 1)
        XCTAssertFalse(viewModel.isBiometricLockEnabled)
        XCTAssertNotNil(viewModel.securityErrorMessage)
        XCTAssertFalse(lockController.isLockEnabled)

        // Auth succeeds -> turns ON and persists
        auth.nextResult = .success(())
        await viewModel.setBiometricLockEnabled(true)
        XCTAssertEqual(auth.callCount, 2)
        XCTAssertTrue(viewModel.isBiometricLockEnabled)
        XCTAssertNil(viewModel.securityErrorMessage)
        XCTAssertTrue(lockController.isLockEnabled)
        XCTAssertEqual((try? store.loadSecuritySettings().isBiometricLockEnabled), true)

        // Turning OFF does not require auth
        await viewModel.setBiometricLockEnabled(false)
        XCTAssertEqual(auth.callCount, 2)
        XCTAssertFalse(viewModel.isBiometricLockEnabled)
        XCTAssertFalse(lockController.isLockEnabled)
    }

    func testAppLockControllerLocksOnBackgroundAndUnlocksOnAuth() async {
        let auth = MockBiometricAuthenticator(nextResult: .failure(.failed("Try again")))
        let controller = AppLockController(isLockEnabled: true, authenticator: auth)

        XCTAssertFalse(controller.isUnlocked)
        await controller.unlock()
        XCTAssertFalse(controller.isUnlocked)
        XCTAssertNotNil(controller.errorMessage)

        auth.nextResult = .success(())
        await controller.unlock()
        XCTAssertTrue(controller.isUnlocked)
        XCTAssertNil(controller.errorMessage)

        controller.handleScenePhase(.background)
        XCTAssertFalse(controller.isUnlocked)
    }

    func testLatestWeighInOverridesProfileWeightInProfileAndCalories() async throws {
        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore(workouts: [], weighIns: [])
        try store.saveProfile(
            UserProfile(
                age: 32,
                weightKg: 70.0,
                experienceLevel: .new,
                equipment: .homeNoEquipment,
                movementLimits: [],
                updatedAt: Date(timeIntervalSince1970: 1_000)
            )
        )
        try store.saveWeighIn(
            WeighInEntry(
                day: today,
                weightKg: 80.0,
                enteredUnit: .kg,
                createdAt: Date(timeIntervalSince1970: 2_000)
            )
        )
        try store.saveWorkout(WorkoutEntry(day: today, kind: .walk, durationMinutes: 20))

        let profileVM = ProfileGoalsViewModel(store: store, localStore: store, milestone3Store: store)
        profileVM.load()
        XCTAssertEqual(profileVM.weightText, "80.0")

        let todayVM = TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWalkTip),
            store: store,
            activitySource: MockActivityDataSource(snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: nil),
                previousSevenDays: [],
                sourceKind: .healthKit
            )),
            milestone2Store: store,
            milestone3Store: store,
            calorieEstimator: CalorieEstimator(),
            todayProvider: { today }
        )
        await todayVM.load()
        // Walk (3.5 MET, net 2.5) * 3.5 * 80.0 * 20 / 200 = 70.0 kcal
        XCTAssertEqual(todayVM.moveSummary?.manualEstimateKcal ?? -1, 70.0, accuracy: 0.01)
    }

    func testWorkoutsGalleryHidesDuringAnySafetyHold() throws {
        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore()
        let vm = LogWorkoutViewModel(store: store, milestone2Store: store, todayProvider: { today })

        vm.load()
        XCTAssertEqual(vm.allExercises.count, 39)
        XCTAssertFalse(vm.isAnySafetyHoldActive)

        try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        vm.load()
        XCTAssertTrue(vm.isAnySafetyHoldActive)

        try store.clearCheckIn(for: today)
        try store.saveProgressionState(
            ProgressionState(sets: 2, reps: 8, isPausedForPain: true, painHoldSinceDay: today)
        )
        vm.load()
        XCTAssertTrue(vm.isAnySafetyHoldActive)
    }

    func testWorkoutsEquipmentMultiSelectAndTypeFilterUpdatesPlan() async throws {
        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore(workouts: [], weighIns: [])
        try store.saveProfile(
            UserProfile(
                age: 32,
                weightKg: 70.0,
                experienceLevel: .new,
                equipment: .homeNoEquipment,
                availableEquipment: [.none],
                movementLimits: []
            )
        )
        let tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: MockActivityDataSource(snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500),
                previousSevenDays: [],
                sourceKind: .fake
            )),
            reasonGenerator: DeterministicReasonGenerator(),
            exerciseLibrary: ExerciseLibrary()
        )
        let vm = LogWorkoutViewModel(
            store: store,
            milestone2Store: store,
            tipProvider: tipService,
            todayProvider: { today }
        )
        vm.load()
        await vm.loadTodayPlan()
        XCTAssertEqual(vm.selectedEquipment, [.none])
        XCTAssertTrue(vm.filteredLibraryExercises.allSatisfy { $0.equipment == .none })

        await vm.toggleEquipment(.dumbbells)
        XCTAssertEqual(vm.selectedEquipment, [.dumbbells])
        XCTAssertTrue(vm.todayWorkoutPlan?.exercises.contains(where: { $0.exercise.equipment == .dumbbells }) == true)

        vm.selectedCategory = .yoga
        XCTAssertTrue(vm.filteredLibraryExercises.isEmpty) // Yoga exercises are bodyweight (.none)

        await vm.toggleEquipment(.none)
        XCTAssertEqual(vm.selectedEquipment, [.none])
        XCTAssertEqual(vm.filteredLibraryExercises.count, 6)
        XCTAssertTrue(vm.filteredLibraryExercises.allSatisfy { $0.usesTimer })
    }

    func testProfileSavesDatedWeighInAndKeepsHistoryAndLimitsGenderToManWoman() throws {
        let day1 = LocalDay(year: 2026, month: 12, day: 29)
        let day2 = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore(weighIns: [
            WeighInEntry(day: day1, weightKg: 74.0, enteredUnit: .kg, createdAt: Date(timeIntervalSince1970: 1_000))
        ])
        try store.saveProfile(
            UserProfile(
                age: 32,
                weightKg: 74.0,
                experienceLevel: .new,
                equipment: .homeNoEquipment,
                movementLimits: [],
                gender: .nonBinary,
                updatedAt: Date(timeIntervalSince1970: 2_000)
            )
        )

        let vm = ProfileGoalsViewModel(
            store: store,
            localStore: store,
            milestone3Store: store,
            todayProvider: { day2 }
        )
        vm.load()
        XCTAssertNil(vm.selectedGender, "Saved non-binary/other gender must become unselected")

        vm.selectGender(.woman)
        vm.weightText = "73.5"
        XCTAssertTrue(vm.save())

        let allWeighIns = try store.loadWeighIns()
        XCTAssertEqual(allWeighIns.count, 2, "Old weigh-ins must be preserved when saving a new weight in Profile")
        XCTAssertTrue(allWeighIns.contains(where: { $0.day == day1 && $0.weightKg == 74.0 }))
        XCTAssertTrue(allWeighIns.contains(where: { $0.day == day2 && $0.weightKg == 73.5 }))
    }

    func testWorkoutsLoadsTodayPlanAndHidesDuringSafetyHold() async throws {
        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore()
        let workoutVM = LogWorkoutViewModel(
            store: store,
            milestone2Store: store,
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWorkoutPlanTip),
            todayProvider: { today }
        )
        workoutVM.load()
        await workoutVM.loadTodayPlan()
        XCTAssertNotNil(workoutVM.todayWorkoutPlan)

        try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        workoutVM.load()
        await workoutVM.loadTodayPlan()
        XCTAssertNil(workoutVM.todayWorkoutPlan, "Workout plan in Workouts must hide during safety hold")
    }

    func testTodayViewModelClearsMoveSummaryAndPlanDuringSafetyHolds() async throws {
        let today = LocalDay(year: 2026, month: 12, day: 30)
        let store = PreviewLocalStore(workouts: [], weighIns: [])
        try store.saveProfile(
            UserProfile(
                age: 32,
                weightKg: 70.0,
                experienceLevel: .new,
                equipment: .homeNoEquipment,
                availableEquipment: [.none],
                movementLimits: []
            )
        )
        let activitySource = MockActivityDataSource(
            snapshot: ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 200),
                previousSevenDays: [],
                sourceKind: .healthKit
            )
        )
        let tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: activitySource,
            reasonGenerator: DeterministicReasonGenerator(),
            exerciseLibrary: ExerciseLibrary()
        )
        let viewModel = TodayViewModel(
            tipProvider: tipService,
            store: store,
            activitySource: activitySource,
            milestone2Store: store,
            milestone3Store: store,
            calorieEstimator: CalorieEstimator(),
            todayProvider: { today }
        )

        // Non-hold baseline
        await viewModel.load()
        XCTAssertFalse(viewModel.isSafetyHold)
        XCTAssertNotNil(viewModel.tip?.workoutPlan)
        XCTAssertNotNil(viewModel.moveSummary)

        // Pain check-in hold
        try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        await viewModel.load()
        XCTAssertTrue(viewModel.isSafetyHold)
        XCTAssertNil(viewModel.tip?.workoutPlan)
        XCTAssertNil(viewModel.moveSummary)

        // Pain feedback hold
        try store.clearCheckIn(for: today)
        try store.saveProgressionState(
            ProgressionState(sets: 2, reps: 8, isPausedForPain: true, painHoldSinceDay: today)
        )
        await viewModel.load()
        XCTAssertTrue(viewModel.isSafetyHold)
        XCTAssertNil(viewModel.tip?.workoutPlan)
        XCTAssertNil(viewModel.moveSummary)
    }
}
