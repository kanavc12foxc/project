import Foundation
import FitnessContracts

public final class DailyTipService: DailyTipProviding, Sendable {
    public static let safetyMessage = "If you're experiencing pain, chest symptoms, fainting, feeling unwell, or signs of disordered eating, please pause exercise and talk to a qualified healthcare professional."
    public static let painFeedbackHoldMessage = "You reported pain after your last workout. Progression is paused—please rest and talk to a qualified healthcare professional before restarting workouts."
    public static let movementLimitHoldMessage = "Because you selected \"Other or unsure\" for movement limits, please ask a qualified healthcare or exercise professional before following a workout plan."
    public static let tooHardFloorHoldMessage = "Because 2 sets × 8 reps still felt too hard, pause that exercise and ask a qualified healthcare or exercise professional before continuing."
    public static let noEligibleExercisesMessage = "No exercises in the offline library match all of your movement limits. Please rest and talk to a qualified healthcare or exercise professional for tailored guidance."

    private let store: any LocalStore
    private let milestone2Store: (any Milestone2Store)?
    private let activitySource: any ActivityDataSource
    private let ruleEngine: RuleEngine
    private let reasonGenerator: any ReasonGenerating
    private let templateGenerator: (any TemplateReasonGenerating)?
    private let exerciseLibrary: any ExerciseLibraryProviding
    private let progressionEngine = ProgressionEngine()
    private let calendar: Calendar

    public init(
        store: any LocalStore,
        milestone2Store: (any Milestone2Store)? = nil,
        activitySource: any ActivityDataSource,
        ruleEngine: RuleEngine = RuleEngine(),
        reasonGenerator: any ReasonGenerating,
        templateGenerator: (any TemplateReasonGenerating)? = nil,
        exerciseLibrary: any ExerciseLibraryProviding = ExerciseLibrary(),
        calendar: Calendar = .current
    ) {
        self.store = store
        self.milestone2Store = milestone2Store ?? (store as? any Milestone2Store)
        self.activitySource = activitySource
        self.ruleEngine = ruleEngine
        self.reasonGenerator = reasonGenerator
        self.templateGenerator = templateGenerator
        self.exerciseLibrary = exerciseLibrary
        self.calendar = calendar
    }

    private struct LoadedContext {
        let activity: ActivitySnapshot
        let workouts: [WorkoutEntry]
        let profile: UserProfile?
        let evaluation: RuleEvaluation
        let reasonInput: ReasonInput
        let safetyMessage: String?
        let workoutPlan: WorkoutPlan?
    }

    public func loadDailyTip(for today: LocalDay) async throws -> DailyTip {
        let context = try await loadContext(for: today, includeActivity: true)

        let reason: ReasonOutput
        if let templateGenerator {
            let history = try milestone2Store?.loadTemplateHistory() ?? TemplateHistory()
            let selection = templateGenerator.selectReason(for: context.reasonInput, history: history)
            reason = selection.output
            if !Self.isHoldRule(context.evaluation.rule), let milestone2Store {
                try milestone2Store.saveTemplateHistory(selection.updatedHistory)
            }
        } else {
            reason = await reasonGenerator.generateReason(for: context.reasonInput)
        }

        return makeDailyTip(for: today, context: context, reason: reason)
    }

    public func loadTemplateTip(for today: LocalDay) async throws -> DailyTipLoadResult {
        let context = try await loadContext(for: today, includeActivity: true)

        let reason: ReasonOutput
        if let templateGenerator {
            let history = try milestone2Store?.loadTemplateHistory() ?? TemplateHistory()
            let selection = templateGenerator.selectReason(for: context.reasonInput, history: history)
            reason = selection.output
            if !Self.isHoldRule(context.evaluation.rule), let milestone2Store {
                try milestone2Store.saveTemplateHistory(selection.updatedHistory)
            }
        } else if let safetyMessage = context.safetyMessage {
            reason = ReasonOutput(oneLineReason: safetyMessage, source: .safetyStatic)
        } else {
            reason = ReasonOutput(
                oneLineReason: Self.fallbackReason(for: context.evaluation.rule),
                source: .deterministicFallback
            )
        }

        let tip = makeDailyTip(for: today, context: context, reason: reason)
        return DailyTipLoadResult(
            tip: tip,
            activitySnapshot: context.activity,
            reasonInput: context.reasonInput,
            workouts: context.workouts,
            profile: context.profile
        )
    }

    public func loadWorkoutPlanOnly(for today: LocalDay) async throws -> WorkoutPlan? {
        let context = try await loadContext(for: today, includeActivity: false)
        return context.workoutPlan
    }

    private func loadContext(for today: LocalDay, includeActivity: Bool) async throws -> LoadedContext {
        let activity: ActivitySnapshot
        if includeActivity {
            await activitySource.requestAuthorizationIfNeeded()
            activity = await activitySource.fetchSnapshot(for: today)
        } else {
            activity = ActivitySnapshot(
                today: DailyActivity(day: today, steps: nil, distanceMeters: nil),
                previousSevenDays: [],
                sourceKind: activitySource.sourceKind
            )
        }

        let checkIn = try store.loadCheckIn(for: today)
        let workouts = try store.loadWorkouts()

        let profile = try milestone2Store?.loadProfile()
        let goals = try milestone2Store?.loadGoals() ?? .default()
        let progressionState = try milestone2Store?.loadProgressionState() ?? .initial()

        let eligibleExercises: [ExerciseItem]
        if let profile {
            eligibleExercises = exerciseLibrary.eligibleExercises(
                excluding: profile.movementLimits,
                availableEquipment: profile.availableEquipment
            )
        } else {
            eligibleExercises = []
        }

        let evaluation = ruleEngine.evaluate(
            today: today,
            checkIn: checkIn,
            workouts: workouts,
            activity: activity,
            profile: profile,
            goals: goals,
            progressionState: progressionState,
            eligibleExercises: eligibleExercises
        )

        let reasonInput = ReasonInput(
            day: today,
            action: evaluation.action,
            matchedRule: evaluation.rule,
            workedOutYesterday: evaluation.workedOutYesterday,
            workedOutTwoDaysAgo: evaluation.workedOutTwoDaysAgo,
            stepSummary: evaluation.stepSummary,
            allowedNumbers: evaluation.allowedNumbers,
            weeklyWorkoutsCompleted: evaluation.weeklyWorkoutsCompleted,
            weeklyWorkoutTarget: evaluation.weeklyWorkoutTarget,
            dailyStepGoal: evaluation.dailyStepGoal,
            isProfileComplete: evaluation.isProfileComplete
        )

        let safetyMessage = Self.safetyMessage(for: evaluation.rule)

        let workoutPlan: WorkoutPlan?
        if evaluation.action == .workout && evaluation.isProfileComplete && !eligibleExercises.isEmpty {
            workoutPlan = progressionEngine.buildWorkoutPlan(
                for: today,
                exercises: Self.selectPlanExercises(
                    from: eligibleExercises,
                    focus: profile?.workoutFocus ?? .fullBodyStrength,
                    minutesPerSession: profile?.minutesPerSession
                ),
                state: progressionState
            )
        } else {
            workoutPlan = nil
        }

        return LoadedContext(
            activity: activity,
            workouts: workouts,
            profile: profile,
            evaluation: evaluation,
            reasonInput: reasonInput,
            safetyMessage: safetyMessage,
            workoutPlan: workoutPlan
        )
    }

    private func makeDailyTip(for today: LocalDay, context: LoadedContext, reason: ReasonOutput) -> DailyTip {
        DailyTip(
            day: today,
            action: context.evaluation.action,
            matchedRule: context.evaluation.rule,
            safetyMessage: context.safetyMessage,
            reason: reason,
            stepSummary: context.evaluation.stepSummary,
            workedOutToday: context.evaluation.workedOutToday,
            workedOutYesterday: context.evaluation.workedOutYesterday,
            workedOutTwoDaysAgo: context.evaluation.workedOutTwoDaysAgo,
            activitySource: context.activity.sourceKind,
            workoutPlan: context.workoutPlan,
            weeklyWorkoutsCompleted: context.evaluation.weeklyWorkoutsCompleted,
            weeklyWorkoutTarget: context.evaluation.weeklyWorkoutTarget,
            dailyStepGoal: context.evaluation.dailyStepGoal,
            isProfileComplete: context.evaluation.isProfileComplete,
            isProgressionPausedForPain: context.evaluation.isProgressionPausedForPain,
            disclaimer: DailyTip.defaultDisclaimer
        )
    }

    private static func fallbackReason(for rule: MatchedRule) -> String {
        switch rule {
        case .twoConsecutiveWorkoutDays:
            return "You worked out two days in a row, so take a rest day today."
        case .workedOutToday:
            return "You already logged a workout today; take it easy for the rest of the day."
        case .weeklyTargetMet:
            return "You have met your weekly workout target; an easy walk is a great option today."
        case .noRecentWorkout:
            return "You haven't logged a recent workout, so today is a good day for a workout."
        case .singleRecentWorkout:
            return "You worked out recently; keep momentum with an easy walk today."
        case .safetyHold:
            return safetyMessage
        case .painFeedbackHold:
            return painFeedbackHoldMessage
        case .movementLimitHold:
            return movementLimitHoldMessage
        case .tooHardFloorHold:
            return tooHardFloorHoldMessage
        case .noEligibleExercises:
            return noEligibleExercisesMessage
        }
    }

    private static func selectPlanExercises(
        from eligible: [ExerciseItem],
        focus: WorkoutFocus,
        minutesPerSession: Int?
    ) -> [ExerciseItem] {
        let limit = WorkoutPlanSelector.targetExerciseCount(minutesPerSession: minutesPerSession)
        return WorkoutPlanSelector.selectExercises(
            from: eligible,
            focus: focus,
            limit: limit,
            preferEquipmentStrength: true
        )
    }

    private static func isHoldRule(_ rule: MatchedRule) -> Bool {
        switch rule {
        case .safetyHold, .painFeedbackHold, .movementLimitHold, .tooHardFloorHold, .noEligibleExercises:
            return true
        case .twoConsecutiveWorkoutDays, .workedOutToday, .weeklyTargetMet, .noRecentWorkout, .singleRecentWorkout:
            return false
        }
    }

    private static func safetyMessage(for rule: MatchedRule) -> String? {
        switch rule {
        case .safetyHold:
            return Self.safetyMessage
        case .painFeedbackHold:
            return painFeedbackHoldMessage
        case .movementLimitHold:
            return movementLimitHoldMessage
        case .tooHardFloorHold:
            return tooHardFloorHoldMessage
        case .noEligibleExercises:
            return noEligibleExercisesMessage
        case .twoConsecutiveWorkoutDays, .workedOutToday, .weeklyTargetMet, .noRecentWorkout, .singleRecentWorkout:
            return nil
        }
    }
}
