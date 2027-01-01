import Foundation
import FitnessContracts

public final class PreviewLocalStore: LocalStore, Milestone2Store, Milestone3Store, @unchecked Sendable {
    private var workouts: [WorkoutEntry]
    private var checkIns: [LocalDay: DailyCheckIn]
    private var weighIns: [WeighInEntry]
    private var profile: UserProfile?
    private var goals: UserGoals
    private var feedback: [WorkoutFeedback]
    private var progressionState: ProgressionState
    private var templateHistory: TemplateHistory
    private var schemaMetadata: SchemaMetadata?
    private var moveGoals: MoveGoals
    private var pauseState: PauseState
    private var securitySettings: AppSecuritySettings
    private var activityHistory: [DailyHistoryRecord]
    private var awards: [AwardItem]
    private var summaryPreferences: SummaryPreferences
    private var routes: [WorkoutRoute]
    private var heartRateLogs: [WorkoutHeartRateLog]

    public init(
        workouts: [WorkoutEntry] = [
            WorkoutEntry(day: LocalDay.from(Date()).adding(days: -1), kind: .strength, durationMinutes: 45),
            WorkoutEntry(day: LocalDay.from(Date()).adding(days: -3), kind: .cardio, durationMinutes: 30)
        ],
        checkIns: [LocalDay: DailyCheckIn] = [:],
        weighIns: [WeighInEntry] = [
            WeighInEntry(day: LocalDay.from(Date()).adding(days: -2), weightKg: 74.5, enteredUnit: .kg)
        ],
        profile: UserProfile? = nil,
        goals: UserGoals = .default(),
        feedback: [WorkoutFeedback] = [],
        progressionState: ProgressionState = .initial(),
        templateHistory: TemplateHistory = TemplateHistory(),
        schemaMetadata: SchemaMetadata? = SchemaMetadata(schemaVersion: 3, migratedAt: Date()),
        moveGoals: MoveGoals = .default(),
        pauseState: PauseState = .active(),
        securitySettings: AppSecuritySettings = .default(),
        activityHistory: [DailyHistoryRecord] = [],
        awards: [AwardItem] = [],
        summaryPreferences: SummaryPreferences = .default,
        routes: [WorkoutRoute] = [],
        heartRateLogs: [WorkoutHeartRateLog] = []
    ) {
        self.workouts = workouts
        self.checkIns = checkIns
        self.weighIns = weighIns
        self.profile = profile
        self.goals = goals
        self.feedback = feedback
        self.progressionState = progressionState
        self.templateHistory = templateHistory
        self.schemaMetadata = schemaMetadata
        self.moveGoals = moveGoals
        self.pauseState = pauseState
        self.securitySettings = securitySettings
        self.activityHistory = activityHistory
        self.awards = awards
        self.summaryPreferences = summaryPreferences
        self.routes = routes
        self.heartRateLogs = heartRateLogs
    }

    public func loadWorkouts() throws -> [WorkoutEntry] { workouts }
    public func saveWorkout(_ entry: WorkoutEntry) throws { workouts.append(entry) }
    public func deleteWorkout(id: UUID) throws { workouts.removeAll { $0.id == id } }

    public func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn? { checkIns[day] }
    public func saveCheckIn(_ checkIn: DailyCheckIn) throws { checkIns[checkIn.day] = checkIn }
    public func clearCheckIn(for day: LocalDay) throws { checkIns.removeValue(forKey: day) }

    public func loadWeighIns() throws -> [WeighInEntry] { weighIns }
    public func saveWeighIn(_ entry: WeighInEntry) throws { weighIns.append(entry) }
    public func deleteWeighIn(id: UUID) throws { weighIns.removeAll { $0.id == id } }

    public func loadProfile() throws -> UserProfile? { profile }
    public func saveProfile(_ profile: UserProfile) throws { self.profile = profile }

    public func loadGoals() throws -> UserGoals { goals }
    public func saveGoals(_ goals: UserGoals) throws { self.goals = goals }

    public func loadFeedback() throws -> [WorkoutFeedback] { feedback }
    public func saveFeedback(_ feedback: WorkoutFeedback) throws { self.feedback.append(feedback) }

    public func loadProgressionState() throws -> ProgressionState { progressionState }
    public func saveProgressionState(_ state: ProgressionState) throws { progressionState = state }

    public func loadTemplateHistory() throws -> TemplateHistory { templateHistory }
    public func saveTemplateHistory(_ history: TemplateHistory) throws { templateHistory = history }

    public func loadSchemaMetadata() throws -> SchemaMetadata? { schemaMetadata }
    public func saveSchemaMetadata(_ metadata: SchemaMetadata) throws { schemaMetadata = metadata }

    public func loadMoveGoals() throws -> MoveGoals { moveGoals }
    public func saveMoveGoals(_ goals: MoveGoals) throws { moveGoals = goals }

    public func loadPauseState() throws -> PauseState { pauseState }
    public func savePauseState(_ state: PauseState) throws { pauseState = state }

    public func loadSecuritySettings() throws -> AppSecuritySettings { securitySettings }
    public func saveSecuritySettings(_ settings: AppSecuritySettings) throws { securitySettings = settings }

    public func loadActivityHistory() throws -> [DailyHistoryRecord] { activityHistory }
    public func saveActivityHistory(_ records: [DailyHistoryRecord]) throws { activityHistory = records }

    public func loadAwards() throws -> [AwardItem] { awards }
    public func saveAwards(_ awards: [AwardItem]) throws { self.awards = awards }

    public func loadSummaryPreferences() throws -> SummaryPreferences { summaryPreferences }
    public func saveSummaryPreferences(_ prefs: SummaryPreferences) throws { summaryPreferences = prefs }

    public func loadRoutes() throws -> [WorkoutRoute] { routes }
    public func saveRoute(_ route: WorkoutRoute) throws { routes.append(route) }

    public func loadHeartRateLogs() throws -> [WorkoutHeartRateLog] { heartRateLogs }
    public func saveHeartRateLog(_ log: WorkoutHeartRateLog) throws { heartRateLogs.append(log) }
}

public struct PreviewDailyTipProvider: DailyTipProviding {
    public let tip: DailyTip

    public init(tip: DailyTip = PreviewDailyTipProvider.sampleWalkTip) {
        self.tip = tip
    }

    public func loadDailyTip(for today: LocalDay) async throws -> DailyTip {
        tip
    }

    public static var sampleWalkTip: DailyTip {
        DailyTip(
            day: LocalDay.from(Date()),
            action: .walk,
            matchedRule: .singleRecentWorkout,
            safetyMessage: nil,
            reason: ReasonOutput(
                oneLineReason: "Take a walk today after 1 recent workout. Today: 4200 steps, 1800 below 6000 (7-day avg).",
                source: .template
            ),
            stepSummary: StepSummary(
                todaySteps: 4200,
                todayDistanceMeters: 3150,
                sevenDayAverageSteps: 6000,
                sevenDaySampleCount: 7,
                comparison: .belowAverage(deltaSteps: -1800, percentDiff: -30)
            ),
            workedOutToday: false,
            workedOutYesterday: true,
            workedOutTwoDaysAgo: false,
            activitySource: .fake,
            weeklyWorkoutsCompleted: 1,
            weeklyWorkoutTarget: 2,
            dailyStepGoal: 7000,
            isProfileComplete: true
        )
    }

    public static var sampleWorkoutPlanTip: DailyTip {
        let today = LocalDay.from(Date())
        let sampleExercises = [
            PrescribedExercise(
                exercise: ExerciseItem(
                    id: "gluteBridge",
                    name: "Glute Bridge",
                    sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/49/glute-bridge/")!,
                    shortCue: "Lie back with knees bent, squeeze glutes to lift hips, lower with control.",
                    excludedBy: [],
                    exclusionReason: nil
                ),
                sets: 2,
                reps: 8
            ),
            PrescribedExercise(
                exercise: ExerciseItem(
                    id: "standingCalfRaisesWall",
                    name: "Standing Calf Raises - Wall",
                    sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/73/standing-calf-raises-wall/")!,
                    shortCue: "Hands on wall, rise onto balls of feet, pause, lower heels slowly.",
                    excludedBy: [],
                    exclusionReason: nil
                ),
                sets: 2,
                reps: 8
            )
        ]
        return DailyTip(
            day: today,
            action: .workout,
            matchedRule: .noRecentWorkout,
            safetyMessage: nil,
            reason: ReasonOutput(
                oneLineReason: "Workout today after 2 days without a workout. Today: 5400 steps, near 6000 (7-day avg).",
                source: .template
            ),
            stepSummary: StepSummary(
                todaySteps: 5400,
                todayDistanceMeters: 4050,
                sevenDayAverageSteps: 6000,
                sevenDaySampleCount: 7,
                comparison: .nearAverage(deltaSteps: -600, percentDiff: -10)
            ),
            workedOutToday: false,
            workedOutYesterday: false,
            workedOutTwoDaysAgo: false,
            activitySource: .fake,
            workoutPlan: WorkoutPlan(
                day: today,
                exercises: sampleExercises,
                targetRIRLabel: "2-3 RIR",
                sourceNote: "ACSM 2026 & ACE beginner bodyweight guidance (2-3 sets, 8-15 reps, 2-3 RIR)"
            ),
            weeklyWorkoutsCompleted: 0,
            weeklyWorkoutTarget: 2,
            dailyStepGoal: 7000,
            isProfileComplete: true
        )
    }

    public static var sampleProfileIncompleteTip: DailyTip {
        DailyTip(
            day: LocalDay.from(Date()),
            action: .workout,
            matchedRule: .noRecentWorkout,
            safetyMessage: nil,
            reason: ReasonOutput(
                oneLineReason: "Workout day after 2 rest days; finish your profile for a plan. Today's steps are unavailable.",
                source: .template
            ),
            stepSummary: StepSummary(
                todaySteps: nil,
                todayDistanceMeters: nil,
                sevenDayAverageSteps: nil,
                sevenDaySampleCount: 0,
                comparison: .missingToday
            ),
            workedOutToday: false,
            workedOutYesterday: false,
            workedOutTwoDaysAgo: false,
            activitySource: .fake,
            workoutPlan: nil,
            weeklyWorkoutsCompleted: 0,
            weeklyWorkoutTarget: 2,
            dailyStepGoal: 7000,
            isProfileComplete: false
        )
    }

    public static var sampleSafetyTip: DailyTip {
        DailyTip(
            day: LocalDay.from(Date()),
            action: .rest,
            matchedRule: .safetyHold,
            safetyMessage: "Take a rest day and talk to a qualified healthcare professional before resuming activity.",
            reason: ReasonOutput(
                oneLineReason: "Safety check-in active.",
                source: .safetyStatic
            ),
            stepSummary: StepSummary(
                todaySteps: 1200,
                todayDistanceMeters: 900,
                sevenDayAverageSteps: 6000,
                sevenDaySampleCount: 7,
                comparison: .belowAverage(deltaSteps: -4800, percentDiff: -80)
            ),
            workedOutToday: false,
            workedOutYesterday: false,
            workedOutTwoDaysAgo: false,
            activitySource: .fake
        )
    }
}
