import Foundation
import FitnessContracts

public struct RuleEvaluation: Sendable, Equatable {
    public let action: RecommendationAction
    public let rule: MatchedRule
    public let stepSummary: StepSummary
    public let workedOutToday: Bool
    public let workedOutYesterday: Bool
    public let workedOutTwoDaysAgo: Bool
    public let weeklyWorkoutsCompleted: Int
    public let weeklyWorkoutTarget: Int
    public let dailyStepGoal: Int
    public let isProfileComplete: Bool
    public let isProgressionPausedForPain: Bool
    public let shouldBuildWorkoutPlan: Bool
    public let allowedNumbers: Set<Int>

    public init(
        action: RecommendationAction,
        rule: MatchedRule,
        stepSummary: StepSummary,
        workedOutToday: Bool,
        workedOutYesterday: Bool,
        workedOutTwoDaysAgo: Bool,
        weeklyWorkoutsCompleted: Int,
        weeklyWorkoutTarget: Int,
        dailyStepGoal: Int,
        isProfileComplete: Bool,
        isProgressionPausedForPain: Bool,
        shouldBuildWorkoutPlan: Bool,
        allowedNumbers: Set<Int>
    ) {
        self.action = action
        self.rule = rule
        self.stepSummary = stepSummary
        self.workedOutToday = workedOutToday
        self.workedOutYesterday = workedOutYesterday
        self.workedOutTwoDaysAgo = workedOutTwoDaysAgo
        self.weeklyWorkoutsCompleted = weeklyWorkoutsCompleted
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.dailyStepGoal = dailyStepGoal
        self.isProfileComplete = isProfileComplete
        self.isProgressionPausedForPain = isProgressionPausedForPain
        self.shouldBuildWorkoutPlan = shouldBuildWorkoutPlan
        self.allowedNumbers = allowedNumbers
    }
}

public struct RuleEngine: Sendable {
    public static let guidedPlanNote = "Guided plan"
    public static let guidedWorkoutCooldownSeconds: TimeInterval = 24 * 60 * 60

    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public static func guidedWorkoutCooldownUntil(
        workouts: [WorkoutEntry],
        now: Date = Date()
    ) -> Date? {
        let active = workouts.compactMap { entry -> Date? in
            guard entry.otherNote == guidedPlanNote else { return nil }
            let elapsed = now.timeIntervalSince(entry.createdAt)
            guard elapsed >= 0 && elapsed < guidedWorkoutCooldownSeconds else { return nil }
            return entry.createdAt.addingTimeInterval(guidedWorkoutCooldownSeconds)
        }
        return active.max()
    }

    /// Returns the Monday-through-Sunday local week containing `today`, independent of locale `firstWeekday`.
    public func monSunWeekRange(containing today: LocalDay) -> ClosedRange<LocalDay> {
        var noonComponents = DateComponents()
        noonComponents.year = today.year
        noonComponents.month = today.month
        noonComponents.day = today.day
        noonComponents.hour = 12

        let referenceDate = calendar.date(from: noonComponents) ?? today.toDate(calendar: calendar) ?? Date()
        let weekday = calendar.component(.weekday, from: referenceDate) // 1 = Sun, 2 = Mon, ..., 7 = Sat
        let daysSinceMonday = (weekday + 5) % 7
        let weekStart = today.adding(days: -daysSinceMonday, calendar: calendar)
        let weekEnd = weekStart.adding(days: 6, calendar: calendar)
        return weekStart...weekEnd
    }

    public func distinctWorkoutDaysInWeek(workouts: [WorkoutEntry], containing today: LocalDay) -> Int {
        let weekRange = monSunWeekRange(containing: today)
        let distinctDays = Set(workouts.map(\.day)).filter { weekRange.contains($0) }
        return distinctDays.count
    }

    public func evaluate(
        today: LocalDay,
        checkIn: DailyCheckIn?,
        workouts: [WorkoutEntry],
        activity: ActivitySnapshot,
        profile: UserProfile?,
        goals: UserGoals,
        progressionState: ProgressionState,
        eligibleExercises: [ExerciseItem],
        now: Date = Date()
    ) -> RuleEvaluation {
        let yesterday = today.adding(days: -1, calendar: calendar)
        let twoDaysAgo = today.adding(days: -2, calendar: calendar)

        let workoutDays = Set(workouts.map(\.day))
        let workedOutToday = workoutDays.contains(today)
        let workedOutYesterday = workoutDays.contains(yesterday)
        let workedOutTwoDaysAgo = workoutDays.contains(twoDaysAgo)
        let inGuidedWorkoutCooldown = Self.guidedWorkoutCooldownUntil(workouts: workouts, now: now) != nil

        let weeklyWorkoutsCompleted = distinctWorkoutDaysInWeek(workouts: workouts, containing: today)
        let isProfileComplete = (profile != nil)

        let stepSummary = StepComparisonCalculator.summarize(activity: activity)
        var allowedNumbers = StepComparisonCalculator.allowedNumbers(from: stepSummary)
        allowedNumbers.insert(weeklyWorkoutsCompleted)
        allowedNumbers.insert(goals.weeklyWorkoutTarget)
        allowedNumbers.insert(goals.dailyStepGoal)

        let action: RecommendationAction
        let rule: MatchedRule
        let shouldBuildWorkoutPlan: Bool

        // Priority 1: Today's painOrUnwell check-in
        if let checkIn, checkIn.day == today, checkIn.status == .painOrUnwell {
            action = .rest
            rule = .safetyHold
            shouldBuildWorkoutPlan = false
        // Priority 2: Unresolved pain feedback hold
        } else if progressionState.isPausedForPain {
            action = .rest
            rule = .painFeedbackHold
            shouldBuildWorkoutPlan = false
        // Priority 3: otherOrUnsure movement limit hold
        } else if profile?.movementLimits.contains(.otherOrUnsure) == true {
            action = .rest
            rule = .movementLimitHold
            shouldBuildWorkoutPlan = false
        // Priority 4: Too hard at 2x8 floor hold
        } else if progressionState.isPausedForTooHard {
            action = .rest
            rule = .tooHardFloorHold
            shouldBuildWorkoutPlan = false
        // Priority 5: Two consecutive workout days -> rest
        } else if workedOutYesterday && workedOutTwoDaysAgo {
            action = .rest
            rule = .twoConsecutiveWorkoutDays
            shouldBuildWorkoutPlan = false
        // Priority 6: Workout already logged today or guided workout within last 24h -> no second workout
        } else if workedOutToday || inGuidedWorkoutCooldown {
            action = .rest
            rule = .workedOutToday
            shouldBuildWorkoutPlan = false
        // Priority 7: Weekly workout target met -> walk
        } else if weeklyWorkoutsCompleted >= goals.weeklyWorkoutTarget {
            action = .walk
            rule = .weeklyTargetMet
            shouldBuildWorkoutPlan = false
        // Priority 8: No recent workout + incomplete profile -> workout prompt without plan
        } else if !workedOutYesterday && !workedOutTwoDaysAgo && !isProfileComplete {
            action = .workout
            rule = .noRecentWorkout
            shouldBuildWorkoutPlan = false
        // Priority 9: No recent workout + no eligible exercises -> rest hold
        } else if !workedOutYesterday && !workedOutTwoDaysAgo && eligibleExercises.isEmpty {
            action = .rest
            rule = .noEligibleExercises
            shouldBuildWorkoutPlan = false
        // Priority 10: No recent workout + complete profile + eligible exercises -> workout with plan
        } else if !workedOutYesterday && !workedOutTwoDaysAgo {
            action = .workout
            rule = .noRecentWorkout
            shouldBuildWorkoutPlan = true
        // Priority 11: Single recent workout -> walk
        } else {
            action = .walk
            rule = .singleRecentWorkout
            shouldBuildWorkoutPlan = false
        }

        return RuleEvaluation(
            action: action,
            rule: rule,
            stepSummary: stepSummary,
            workedOutToday: workedOutToday,
            workedOutYesterday: workedOutYesterday,
            workedOutTwoDaysAgo: workedOutTwoDaysAgo,
            weeklyWorkoutsCompleted: weeklyWorkoutsCompleted,
            weeklyWorkoutTarget: goals.weeklyWorkoutTarget,
            dailyStepGoal: goals.dailyStepGoal,
            isProfileComplete: isProfileComplete,
            isProgressionPausedForPain: progressionState.isPausedForPain,
            shouldBuildWorkoutPlan: shouldBuildWorkoutPlan,
            allowedNumbers: allowedNumbers
        )
    }

    /// Milestone 1 backward-compatible overload.
    public func evaluate(
        today: LocalDay,
        checkIn: DailyCheckIn?,
        workouts: [WorkoutEntry],
        activity: ActivitySnapshot
    ) -> (
        action: RecommendationAction,
        rule: MatchedRule,
        stepSummary: StepSummary,
        workedOutToday: Bool,
        workedOutYesterday: Bool,
        workedOutTwoDaysAgo: Bool,
        allowedNumbers: Set<Int>
    ) {
        let eval = evaluate(
            today: today,
            checkIn: checkIn,
            workouts: workouts,
            activity: activity,
            profile: nil,
            goals: .default(),
            progressionState: .initial(),
            eligibleExercises: []
        )
        return (
            action: eval.action,
            rule: eval.rule,
            stepSummary: eval.stepSummary,
            workedOutToday: eval.workedOutToday,
            workedOutYesterday: eval.workedOutYesterday,
            workedOutTwoDaysAgo: eval.workedOutTwoDaysAgo,
            allowedNumbers: eval.allowedNumbers
        )
    }
}
