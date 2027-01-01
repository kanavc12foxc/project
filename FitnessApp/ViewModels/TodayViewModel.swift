import Foundation
import SwiftUI
import FitnessContracts
import FitnessData

@MainActor
@Observable
public final class TodayViewModel {
    public typealias ClearPainHoldHandler = @Sendable () throws -> ProgressionState

    private static let pendingPainReportDayKey = "fitness.pendingPainReportDay"

    private let tipProvider: any DailyTipProviding
    private let store: any LocalStore
    private let activitySource: (any ActivityDataSource)?
    private let milestone2Store: (any Milestone2Store)?
    private let milestone3Store: (any Milestone3Store)?
    private let reasonGenerator: (any ReasonGenerating)?
    private let calorieEstimator: any CalorieEstimating
    private let todayProvider: @Sendable () -> LocalDay
    private let userDefaults: UserDefaults
    public let migrationErrorMessage: String?
    private let clearPainHoldHandler: ClearPainHoldHandler?
    private let onConnectActiveEnergy: (@Sendable () async -> Void)?
    private var loadGeneration = 0
    private var reasonTask: Task<Void, Never>?
    private var cachedReason: (key: ReasonCacheKey, output: ReasonOutput)?
    private var lastActivitySnapshot: ActivitySnapshot?
    private var lastWorkouts: [WorkoutEntry]?
    private var lastProfile: UserProfile?

    private struct ReasonCacheKey: Equatable {
        let day: LocalDay
        let matchedRule: MatchedRule
        let stepSummary: StepSummary
        let isProfileComplete: Bool?
        let weeklyWorkoutsCompleted: Int?
        let weeklyWorkoutTarget: Int?
        let dailyStepGoal: Int?
    }

    private struct MoveLoadResult: Sendable {
        let summary: DailyMoveSummary
        let goals: MoveGoals
        let pause: PauseState
    }

    public private(set) var tip: DailyTip?
    public private(set) var moveSummary: DailyMoveSummary?
    public private(set) var moveGoals: MoveGoals = .default()
    public private(set) var pauseState: PauseState = .active()
    public private(set) var summaryPreferences: SummaryPreferences = .default
    public private(set) var recentTrendsSentence: String?
    public private(set) var awards: [AwardItem] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public private(set) var isSafetyCheckInActive = false
    public var isSafetyHold: Bool { tip?.safetyMessage != nil }

    public init(
        tipProvider: any DailyTipProviding,
        store: any LocalStore,
        activitySource: (any ActivityDataSource)? = nil,
        milestone2Store: (any Milestone2Store)? = nil,
        milestone3Store: (any Milestone3Store)? = nil,
        reasonGenerator: (any ReasonGenerating)? = nil,
        calorieEstimator: any CalorieEstimating = CalorieEstimator(),
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) },
        userDefaults: UserDefaults = .standard,
        migrationErrorMessage: String? = nil,
        clearPainHoldHandler: ClearPainHoldHandler? = nil,
        onConnectActiveEnergy: (@Sendable () async -> Void)? = nil
    ) {
        self.tipProvider = tipProvider
        self.store = store
        self.activitySource = activitySource
        self.milestone2Store = milestone2Store
        self.milestone3Store = milestone3Store
        self.reasonGenerator = reasonGenerator
        self.calorieEstimator = calorieEstimator
        self.todayProvider = todayProvider
        self.userDefaults = userDefaults
        self.migrationErrorMessage = migrationErrorMessage
        self.clearPainHoldHandler = clearPainHoldHandler
        self.onConnectActiveEnergy = onConnectActiveEnergy
    }

    public func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        reasonTask?.cancel()
        reasonTask = nil
        isLoading = true
        errorMessage = nil
        let today = todayProvider()

        let hasPendingPainReport = reconcilePendingPainReport(for: today)

        if let migrationErrorMessage {
            guard generation == loadGeneration else { return }
            tip = nil
            if hasPendingPainReport {
                isSafetyCheckInActive = true
            }
            errorMessage = migrationErrorMessage
            isLoading = false
            return
        }

        do {
            if hasPendingPainReport {
                try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
                userDefaults.removeObject(forKey: Self.pendingPainReportDayKey)
            }
            let checkIn = try store.loadCheckIn(for: today)
            let tipResult = try await tipProvider.loadTemplateTip(for: today)
            let loadedTip = tipResult.tip
            let loadedPreferences = (try milestone3Store?.loadSummaryPreferences()) ?? .default
            let moveResult: MoveLoadResult?
            let loadedTrends: TrendsReport?
            let loadedAwards: [AwardItem]
            if loadedTip.safetyMessage != nil {
                moveResult = nil
                loadedTrends = nil
                loadedAwards = []
            } else {
                moveResult = try await loadMoveSummary(
                    for: today,
                    activitySnapshot: tipResult.activitySnapshot,
                    workouts: tipResult.activitySnapshot == nil ? nil : tipResult.workouts,
                    profile: tipResult.activitySnapshot == nil ? nil : tipResult.profile
                )
                if let milestone3Store {
                    let trendsAndAwards = try await Task.detached(priority: .userInitiated) {
                        let history = try milestone3Store.loadActivityHistory()
                        let trends = HistoryTrendsAwardsEngine().computeTrends(
                            records: history,
                            today: today,
                            periodDays: 7
                        )
                        let awards = try milestone3Store.loadAwards()
                        return (trends, awards)
                    }.value
                    loadedTrends = trendsAndAwards.0
                    loadedAwards = trendsAndAwards.1
                } else {
                    loadedTrends = nil
                    loadedAwards = []
                }
            }
            guard generation == loadGeneration else { return }
            lastActivitySnapshot = tipResult.activitySnapshot
            lastWorkouts = tipResult.activitySnapshot == nil ? nil : tipResult.workouts
            lastProfile = tipResult.activitySnapshot == nil ? nil : tipResult.profile
            let safetyCheckInActive = (checkIn?.status == .painOrUnwell)
            isSafetyCheckInActive = safetyCheckInActive
            if let moveResult {
                moveGoals = moveResult.goals
                pauseState = moveResult.pause
                moveSummary = moveResult.summary
            } else {
                moveSummary = nil
            }
            summaryPreferences = loadedPreferences
            recentTrendsSentence = loadedTrends?.activeKcal.sentence
            awards = loadedAwards

            let cacheKey = ReasonCacheKey(
                day: today,
                matchedRule: loadedTip.matchedRule,
                stepSummary: loadedTip.stepSummary,
                isProfileComplete: tipResult.reasonInput?.isProfileComplete,
                weeklyWorkoutsCompleted: tipResult.reasonInput?.weeklyWorkoutsCompleted,
                weeklyWorkoutTarget: tipResult.reasonInput?.weeklyWorkoutTarget,
                dailyStepGoal: tipResult.reasonInput?.dailyStepGoal
            )
            let isHoldRule = loadedTip.safetyMessage != nil
            if !isHoldRule,
               !safetyCheckInActive,
               let cachedReason,
               cachedReason.key == cacheKey {
                tip = Self.replacingReason(in: loadedTip, with: cachedReason.output)
            } else {
                tip = loadedTip
                if let reasonGenerator,
                   !isHoldRule,
                   !safetyCheckInActive,
                   let reasonInput = tipResult.reasonInput {
                    reasonTask = Task { [weak self] in
                        let refined = await reasonGenerator.generateReason(for: reasonInput)
                        guard !Task.isCancelled, let self else { return }
                        guard generation == self.loadGeneration,
                              !self.isSafetyHold,
                              !self.isSafetyCheckInActive else { return }
                        self.cachedReason = (key: cacheKey, output: refined)
                        if let currentTip = self.tip,
                           currentTip.day == loadedTip.day,
                           currentTip.matchedRule == loadedTip.matchedRule {
                            self.tip = Self.replacingReason(in: currentTip, with: refined)
                        }
                    }
                }
            }
        } catch {
            guard generation == loadGeneration else { return }
            tip = nil
            moveSummary = nil
            recentTrendsSentence = nil
            awards = []
            if hasPendingPainReport {
                isSafetyCheckInActive = true
            }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    public func connectHealthKitActiveEnergy() async {
        if let onConnectActiveEnergy {
            await onConnectActiveEnergy()
        } else {
            await activitySource?.requestAuthorizationIfNeeded()
        }
        await load()
    }

    @discardableResult
    public func saveMoveGoals(_ goals: MoveGoals) async -> Bool {
        guard let milestone3Store else { return false }
        guard MoveGoals.allowedRange.contains(goals.defaultDailyKcal),
              goals.weekdayOverrides.values.allSatisfy({ MoveGoals.allowedRange.contains($0) }) else {
            errorMessage = FitnessError.invalidMoveGoal(kcal: goals.defaultDailyKcal).localizedDescription
            return false
        }
        do {
            try milestone3Store.saveMoveGoals(goals)
            moveGoals = goals
            await refreshMoveSummaryOnly()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func pauseMoveGoal(until untilDay: LocalDay?) async -> Bool {
        guard let milestone3Store else { return false }
        let today = todayProvider()
        if let untilDay, untilDay < today {
            errorMessage = FitnessError.invalidPauseRange.localizedDescription
            return false
        }
        let next = PauseState(isPaused: true, pausedFromDay: today, pausedUntilDay: untilDay)
        do {
            try milestone3Store.savePauseState(next)
            pauseState = next
            await refreshMoveSummaryOnly()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func resumeMoveGoal() async -> Bool {
        guard let milestone3Store else { return false }
        let next = PauseState.active()
        do {
            try milestone3Store.savePauseState(next)
            pauseState = next
            await refreshMoveSummaryOnly()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func saveSummaryPreferences(_ preferences: SummaryPreferences) async -> Bool {
        guard let milestone3Store else { return false }
        do {
            try milestone3Store.saveSummaryPreferences(preferences)
            summaryPreferences = preferences
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func refreshMoveSummaryOnly() async {
        guard !isSafetyHold, !isSafetyCheckInActive else { return }
        let today = todayProvider()
        do {
            let snapshot: ActivitySnapshot?
            if let lastActivitySnapshot, lastActivitySnapshot.today.day == today {
                snapshot = lastActivitySnapshot
            } else {
                snapshot = await activitySource?.fetchSnapshot(for: today)
                lastActivitySnapshot = snapshot
            }
            let workouts = try lastWorkouts ?? store.loadWorkouts()
            let profile = try lastProfile ?? milestone2Store?.loadProfile()
            if let moveResult = try await loadMoveSummary(
                for: today,
                activitySnapshot: snapshot,
                workouts: workouts,
                profile: profile
            ) {
                moveGoals = moveResult.goals
                pauseState = moveResult.pause
                moveSummary = moveResult.summary
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadMoveSummary(
        for today: LocalDay,
        activitySnapshot: ActivitySnapshot?,
        workouts: [WorkoutEntry]?,
        profile: UserProfile?
    ) async throws -> MoveLoadResult? {
        guard let milestone3Store else { return nil }
        let store = self.store
        let milestone2Store = self.milestone2Store
        let calorieEstimator = self.calorieEstimator
        let resolvedSnapshot: ActivitySnapshot?
        if let activitySnapshot {
            resolvedSnapshot = activitySnapshot
        } else {
            resolvedSnapshot = await activitySource?.fetchSnapshot(for: today)
        }
        let todayActivity = resolvedSnapshot?.today

        return try await Task.detached(priority: .userInitiated) {
            let goals = try milestone3Store.loadMoveGoals()
            let pause = try milestone3Store.loadPauseState()
            let resolvedWorkouts = try workouts ?? store.loadWorkouts()
            let resolvedProfile = try profile ?? milestone2Store?.loadProfile()
            let latestWeighIn = try store.loadWeighIns().max { lhs, rhs in
                if lhs.day != rhs.day { return lhs.day < rhs.day }
                return lhs.createdAt < rhs.createdAt
            }
            let effectiveWeightKg: Double?
            if let latestWeighIn, let resolvedProfile {
                effectiveWeightKg = latestWeighIn.createdAt >= resolvedProfile.updatedAt ? latestWeighIn.weightKg : resolvedProfile.weightKg
            } else {
                effectiveWeightKg = latestWeighIn?.weightKg ?? resolvedProfile?.weightKg
            }

            let summary = Self.computeMoveSummary(
                for: today,
                moveGoals: goals,
                pauseState: pause,
                todayActivity: todayActivity,
                workouts: resolvedWorkouts,
                weightKg: effectiveWeightKg,
                calorieEstimator: calorieEstimator
            )
            return MoveLoadResult(summary: summary, goals: goals, pause: pause)
        }.value
    }

    private static func replacingReason(in tip: DailyTip, with reason: ReasonOutput) -> DailyTip {
        DailyTip(
            day: tip.day,
            action: tip.action,
            matchedRule: tip.matchedRule,
            safetyMessage: tip.safetyMessage,
            reason: reason,
            stepSummary: tip.stepSummary,
            workedOutToday: tip.workedOutToday,
            workedOutYesterday: tip.workedOutYesterday,
            workedOutTwoDaysAgo: tip.workedOutTwoDaysAgo,
            activitySource: tip.activitySource,
            workoutPlan: tip.workoutPlan,
            weeklyWorkoutsCompleted: tip.weeklyWorkoutsCompleted,
            weeklyWorkoutTarget: tip.weeklyWorkoutTarget,
            dailyStepGoal: tip.dailyStepGoal,
            isProfileComplete: tip.isProfileComplete,
            isProgressionPausedForPain: tip.isProgressionPausedForPain,
            disclaimer: tip.disclaimer
        )
    }

    nonisolated public static func computeMoveSummary(
        for today: LocalDay,
        moveGoals: MoveGoals,
        pauseState: PauseState,
        todayActivity: DailyActivity?,
        workouts: [WorkoutEntry],
        weightKg: Double?,
        calorieEstimator: any CalorieEstimating
    ) -> DailyMoveSummary {
        let profile: UserProfile? = weightKg.flatMap { weight in
            guard weight.isFinite, weight > 0 else { return nil }
            return UserProfile(
                age: 30,
                weightKg: weight,
                experienceLevel: .new,
                equipment: .homeNoEquipment,
                movementLimits: []
            )
        }
        return MoveSummaryCalculator(calorieEstimator: calorieEstimator).calculate(
            day: today,
            activity: todayActivity,
            workouts: workouts,
            profile: profile,
            moveGoals: moveGoals,
            pauseState: pauseState
        )
    }

    public func toggleSafetyCheckIn() async {
        await setSafetyCheckIn(!isSafetyCheckInActive)
    }

    public func setSafetyCheckIn(_ active: Bool) async {
        if let migrationErrorMessage {
            tip = nil
            errorMessage = migrationErrorMessage
            return
        }

        let today = todayProvider()
        loadGeneration += 1
        do {
            if active {
                // Persist fallback marker before disk write so closing/reopening the app
                // after a failed save never falls back to a workout or walk tip today.
                userDefaults.set(today.isoString, forKey: Self.pendingPainReportDayKey)
                isSafetyCheckInActive = true
                try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
                userDefaults.removeObject(forKey: Self.pendingPainReportDayKey)
            } else {
                try store.clearCheckIn(for: today)
                userDefaults.removeObject(forKey: Self.pendingPainReportDayKey)
            }
            await load()
        } catch {
            tip = nil
            if active {
                isSafetyCheckInActive = true
            }
            errorMessage = error.localizedDescription
        }
    }

    public func clearPainHold() async {
        if let migrationErrorMessage {
            tip = nil
            errorMessage = migrationErrorMessage
            return
        }

        loadGeneration += 1
        do {
            _ = try clearPainHoldHandler?()
            await load()
        } catch {
            tip = nil
            errorMessage = error.localizedDescription
        }
    }

    private func reconcilePendingPainReport(for today: LocalDay) -> Bool {
        guard let storedDay = userDefaults.string(forKey: Self.pendingPainReportDayKey) else {
            return false
        }
        if storedDay == today.isoString {
            return true
        }
        // Yesterday's unpersisted pain report does not carry onto today.
        userDefaults.removeObject(forKey: Self.pendingPainReportDayKey)
        return false
    }
}
