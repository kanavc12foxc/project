import Foundation
import FitnessAI
import FitnessContracts
import FitnessData

@MainActor
final class AppContainer {
    let store: LocalJSONStore
    let milestone3Store: any Milestone3Store
    let calorieEstimator: any CalorieEstimating
    let activitySource: any ActivityDataSource
    let reasonGenerator: any ReasonGenerating
    let templateGenerator: any TemplateReasonGenerating
    let progressionEngine: ProgressionEngine
    let tipService: DailyTipService
    let appLockController: AppLockController
    let migrationErrorMessage: String?

    let todayViewModel: TodayViewModel
    let historyViewModel: HistoryViewModel
    let logWorkoutViewModel: LogWorkoutViewModel
    let weeklyWeighInViewModel: WeeklyWeighInViewModel
    let profileGoalsViewModel: ProfileGoalsViewModel

    init() {
        let store = LocalJSONStore()
        self.store = store
        self.milestone3Store = store
        let calorieEstimator = CalorieEstimator()
        self.calorieEstimator = calorieEstimator

        var capturedMigrationError: String?
        do {
            try SchemaMigrator(store: store).migrateIfNeeded()
        } catch {
            capturedMigrationError = error.localizedDescription
        }
        self.migrationErrorMessage = capturedMigrationError

        let securitySettings = (try? store.loadSecuritySettings()) ?? .default()
        let appLockController = AppLockController(
            isLockEnabled: securitySettings.isBiometricLockEnabled
        )
        self.appLockController = appLockController

        #if targetEnvironment(simulator)
        let activitySource = FakeActivityDataSource(preset: .normal)
        #else
        let activitySource = HealthKitActivitySource()
        #endif
        self.activitySource = activitySource

        let templateGenerator = TemplateReasonGenerator()
        let onDeviceAdviceGenerator = OnDeviceAdviceGenerator(
            client: AppleFoundationModelsClient(),
            fallback: templateGenerator,
            safetyGuard: SafetyGuard(),
            historyStore: store
        )
        self.reasonGenerator = onDeviceAdviceGenerator
        self.templateGenerator = templateGenerator

        let progressionEngine = ProgressionEngine()
        self.progressionEngine = progressionEngine

        self.tipService = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: activitySource,
            reasonGenerator: onDeviceAdviceGenerator,
            templateGenerator: templateGenerator
        )

        let clearPainHoldHandler: @Sendable () throws -> ProgressionState = {
            let current = try store.loadProgressionState()
            let next = progressionEngine.clearPainHold(from: current)
            try store.saveProgressionState(next)
            return next
        }

        let clearTooHardHoldHandler: @Sendable () throws -> ProgressionState = {
            let current = try store.loadProgressionState()
            let next = progressionEngine.clearTooHardHold(from: current)
            try store.saveProgressionState(next)
            return next
        }

        let acceptSuggestionHandler: @Sendable () throws -> ProgressionState = {
            let current = try store.loadProgressionState()
            let next = progressionEngine.acceptSuggestion(from: current)
            try store.saveProgressionState(next)
            return next
        }

        let dismissSuggestionHandler: @Sendable () throws -> ProgressionState = {
            let current = try store.loadProgressionState()
            let next = progressionEngine.dismissSuggestion(from: current)
            try store.saveProgressionState(next)
            return next
        }

        let setManualProgressionHandler: @Sendable (Int, Int) throws -> ProgressionState = { sets, reps in
            let current = try store.loadProgressionState()
            let next = progressionEngine.setManualPrescription(sets: sets, reps: reps, on: current)
            try store.saveProgressionState(next)
            return next
        }

        let applyFeedbackHandler: @Sendable (UUID, WorkoutFeedbackRating, LocalDay) throws -> ProgressionState = { workoutId, rating, day in
            try Self.persistFeedbackAndProgression(
                workoutId: workoutId,
                rating: rating,
                day: day,
                store: store,
                progressionEngine: progressionEngine
            )
        }

        self.todayViewModel = TodayViewModel(
            tipProvider: tipService,
            store: store,
            activitySource: activitySource,
            milestone2Store: store,
            milestone3Store: store,
            reasonGenerator: reasonGenerator,
            calorieEstimator: calorieEstimator,
            migrationErrorMessage: capturedMigrationError,
            clearPainHoldHandler: clearPainHoldHandler,
            onConnectActiveEnergy: {
                await activitySource.requestActiveEnergyAuthorizationIfNeeded()
            }
        )
        self.historyViewModel = HistoryViewModel(
            store: store,
            milestone2Store: store,
            milestone3Store: store,
            activitySource: activitySource,
            calorieEstimator: calorieEstimator
        )
        self.logWorkoutViewModel = LogWorkoutViewModel(
            store: store,
            milestone2Store: store,
            tipProvider: tipService,
            applyFeedbackHandler: applyFeedbackHandler,
            clearPainHoldHandler: clearPainHoldHandler,
            clearTooHardHoldHandler: clearTooHardHoldHandler,
            acceptSuggestionHandler: acceptSuggestionHandler,
            dismissSuggestionHandler: dismissSuggestionHandler,
            setManualProgressionHandler: setManualProgressionHandler
        )
        self.weeklyWeighInViewModel = WeeklyWeighInViewModel(store: store)
        self.profileGoalsViewModel = ProfileGoalsViewModel(
            store: store,
            milestone3Store: store,
            lockController: appLockController
        )
    }

    func makeTodayViewModel() -> TodayViewModel {
        todayViewModel
    }

    func makeHistoryViewModel() -> HistoryViewModel {
        historyViewModel
    }

    func makeLogWorkoutViewModel() -> LogWorkoutViewModel {
        logWorkoutViewModel
    }

    func makeWeeklyWeighInViewModel() -> WeeklyWeighInViewModel {
        weeklyWeighInViewModel
    }

    func makeProfileGoalsViewModel() -> ProfileGoalsViewModel {
        profileGoalsViewModel
    }

    nonisolated static func persistFeedbackAndProgression(
        workoutId: UUID,
        rating: WorkoutFeedbackRating,
        day: LocalDay,
        store: any Milestone2Store,
        progressionEngine: ProgressionEngine
    ) throws -> ProgressionState {
        let current = try store.loadProgressionState()
        let next = progressionEngine.apply(feedback: rating, on: day, to: current)
        // Save progression state before feedback so a failure never records
        // pain feedback while leaving progression unpaused (fail closed).
        try store.saveProgressionState(next)
        let feedback = WorkoutFeedback(workoutId: workoutId, day: day, rating: rating)
        try store.saveFeedback(feedback)
        return next
    }
}
