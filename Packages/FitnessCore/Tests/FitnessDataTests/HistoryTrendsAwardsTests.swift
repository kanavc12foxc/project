import Foundation
import Testing
@testable import FitnessContracts
@testable import FitnessData

@Suite("Milestone 3 Stage 4 History, Trends & Awards Engine Tests")
struct HistoryTrendsAwardsTests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        return cal
    }

    private let today = LocalDay(year: 2026, month: 12, day: 30) // Wednesday

    private var engine: HistoryTrendsAwardsEngine {
        HistoryTrendsAwardsEngine(calendar: calendar)
    }

    private func makeRecord(
        day: LocalDay,
        activeKcal: Double = 300,
        goalKcal: Int = 400,
        isPaused: Bool = false,
        steps: Int? = 6000,
        distanceMeters: Double? = 4500,
        workoutCount: Int = 0,
        hasEstimate: Bool = false
    ) -> DailyHistoryRecord {
        DailyHistoryRecord(
            day: day,
            activeKcal: activeKcal,
            goalKcal: goalKcal,
            isPaused: isPaused,
            steps: steps,
            distanceMeters: distanceMeters,
            workoutCount: workoutCount,
            hasEstimate: hasEstimate
        )
    }

    // MARK: - 1. upsertHistory

    @Test("upsertHistory merges 8-day snapshot, preserves >7d records, non-nil past fields, stored goal/pause, and refreshes today")
    func upsertHistoryMergeAndPreservation() {
        let oldDay = today.adding(days: -14, calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let twoDaysAgo = today.adding(days: -2, calendar: calendar)

        let existing: [DailyHistoryRecord] = [
            makeRecord(day: oldDay, activeKcal: 510, goalKcal: 450, isPaused: false, steps: 9200, distanceMeters: 7000, workoutCount: 1, hasEstimate: false),
            makeRecord(day: yesterday, activeKcal: 200, goalKcal: 350, isPaused: true, steps: 4200, distanceMeters: 3100, workoutCount: 0, hasEstimate: false),
            makeRecord(day: twoDaysAgo, activeKcal: 180, goalKcal: 400, isPaused: false, steps: 3000, distanceMeters: 2200, workoutCount: 0, hasEstimate: false)
        ]

        let snapshot = ActivitySnapshot(
            today: DailyActivity(
                day: today,
                steps: 5500,
                distanceMeters: 4100,
                activeEnergyBurnedKcal: 220,
                workoutIntervals: [
                    DateInterval(start: Date(timeIntervalSince1970: 1_798_632_000), duration: 1800)
                ]
            ),
            previousSevenDays: [
                // Yesterday has nil steps/distance in snapshot: must preserve existing non-nil values and stored goal/pause
                DailyActivity(day: yesterday, steps: nil, distanceMeters: nil, activeEnergyBurnedKcal: nil),
                // Two days ago has updated steps
                DailyActivity(day: twoDaysAgo, steps: 5000, distanceMeters: 3800, activeEnergyBurnedKcal: 260)
            ],
            sourceKind: .healthKit
        )

        let overlappingWorkout = WorkoutEntry(
            day: today,
            kind: .run,
            durationMinutes: 30,
            startTime: Date(timeIntervalSince1970: 1_798_632_600) // overlaps HK interval -> deduplicated
        )
        let manualWorkout = WorkoutEntry(
            day: today,
            kind: .strength,
            durationMinutes: 30,
            startTime: Date(timeIntervalSince1970: 1_798_640_000) // separate -> estimated
        )

        let profile = UserProfile(age: 30, weightKg: 70)
        let moveGoals = MoveGoals(defaultDailyKcal: 450, weekdayOverrides: [.wednesday: 500])
        let pauseState = PauseState.active()

        let merged = engine.upsertHistory(
            existing: existing,
            snapshot: snapshot,
            workouts: [overlappingWorkout, manualWorkout],
            profile: profile,
            moveGoals: moveGoals,
            pauseState: pauseState,
            today: today
        )

        #expect(merged.count == 4)
        // >7d preserved untouched
        #expect(merged.first { $0.day == oldDay } == existing[0])

        // Yesterday preserves non-nil steps/distance and stored goalKcal=350, isPaused=true, activeKcal=200
        let yesterdayRecord = merged.first { $0.day == yesterday }
        #expect(yesterdayRecord?.steps == 4200)
        #expect(yesterdayRecord?.distanceMeters == 3100)
        #expect(yesterdayRecord?.goalKcal == 350)
        #expect(yesterdayRecord?.isPaused == true)
        #expect(yesterdayRecord?.activeKcal == 200)

        // Two days ago updated
        let twoDaysAgoRecord = merged.first { $0.day == twoDaysAgo }
        #expect(twoDaysAgoRecord?.steps == 5000)
        #expect(twoDaysAgoRecord?.activeKcal == 260)

        // Today refreshed via MoveSummaryCalculator: 220 HK + manual strength estimate (> 0), deduplicated run
        let todayRecord = merged.first { $0.day == today }
        #expect(todayRecord?.goalKcal == 500)
        #expect(todayRecord?.workoutCount == 2)
        #expect(todayRecord?.hasEstimate == true)
        #expect((todayRecord?.activeKcal ?? 0) > 220)

        // Missing weight -> manual estimate is 0
        let mergedNoWeight = engine.upsertHistory(
            existing: [],
            snapshot: snapshot,
            workouts: [manualWorkout],
            profile: nil,
            moveGoals: moveGoals,
            pauseState: pauseState,
            today: today
        )
        let todayNoWeight = mergedNoWeight.first { $0.day == today }
        #expect(todayNoWeight?.activeKcal == 220)
        #expect(todayNoWeight?.hasEstimate == false)
    }

    // MARK: - 2. recomputeWorkoutCountsOnly

    @Test("recomputeWorkoutCountsOnly updates workoutCount without wiping stored activeKcal")
    func recomputeWorkoutCountsOnlyPreservesKcal() {
        let oldDay = today.adding(days: -15, calendar: calendar)
        let existing = [
            makeRecord(day: oldDay, activeKcal: 620, steps: 8000, workoutCount: 2, hasEstimate: false),
            makeRecord(day: today, activeKcal: 340, steps: 5000, workoutCount: 1, hasEstimate: false)
        ]

        // User deleted workouts on oldDay; only today has 1 workout left
        let remainingWorkouts = [
            WorkoutEntry(day: today, kind: .walk, durationMinutes: 25)
        ]

        let updated = engine.recomputeWorkoutCountsOnly(existing: existing, workouts: remainingWorkouts)
        #expect(updated.count == 2)
        #expect(updated[0].day == oldDay)
        #expect(updated[0].workoutCount == 0)
        #expect(updated[0].activeKcal == 620)
        #expect(updated[0].steps == 8000)
        #expect(updated[1].day == today)
        #expect(updated[1].workoutCount == 1)
    }

    // MARK: - 3. aggregateLog

    @Test("aggregateLog supports .day, Mon-Sun .week, .month, and empty periods")
    func aggregateLogPeriods() {
        // 2026-12-30 is Wednesday -> Mon-Sun week is 2026-12-28 ... 2027-01-03
        let mon = LocalDay(year: 2026, month: 12, day: 28)
        let wed = LocalDay(year: 2026, month: 12, day: 30)
        let sunJan3 = LocalDay(year: 2027, month: 1, day: 3)
        let earlierDec = LocalDay(year: 2026, month: 12, day: 5)

        let records = [
            makeRecord(day: earlierDec, activeKcal: 300, goalKcal: 400, steps: 4000, distanceMeters: 3000, workoutCount: 1, hasEstimate: false),
            makeRecord(day: mon, activeKcal: 450, goalKcal: 400, isPaused: false, steps: 7000, distanceMeters: 5000, workoutCount: 1, hasEstimate: true),
            makeRecord(day: wed, activeKcal: 200, goalKcal: 400, isPaused: true, steps: nil, distanceMeters: nil, workoutCount: 0, hasEstimate: false),
            makeRecord(day: sunJan3, activeKcal: 500, goalKcal: 400, isPaused: false, steps: 8000, distanceMeters: 6000, workoutCount: 1, hasEstimate: false)
        ]
        let workouts = [
            WorkoutEntry(day: earlierDec, kind: .run, durationMinutes: 30),
            WorkoutEntry(day: mon, kind: .strength, durationMinutes: 40),
            WorkoutEntry(day: sunJan3, kind: .cycle, durationMinutes: 45)
        ]

        let daySummary = engine.aggregateLog(records: records, workouts: workouts, period: .day, containing: mon)
        #expect(daySummary.totalActiveKcal == 450)
        #expect(daySummary.totalSteps == 7000)
        #expect(daySummary.totalDistanceMeters == 5000)
        #expect(daySummary.workoutCount == 1)
        #expect(daySummary.hasEstimate == true)

        let weekSummary = engine.aggregateLog(records: records, workouts: workouts, period: .week, containing: wed)
        #expect(weekSummary.range == mon...sunJan3)
        #expect(weekSummary.totalActiveKcal == 1150)
        #expect(weekSummary.totalSteps == 15000)
        #expect(weekSummary.totalDistanceMeters == 11000)
        #expect(weekSummary.workoutCount == 2)
        #expect(weekSummary.pausedDaysCount == 1)

        let monthSummary = engine.aggregateLog(records: records, workouts: workouts, period: .month, containing: wed)
        #expect(monthSummary.range == LocalDay(year: 2026, month: 12, day: 1)...LocalDay(year: 2026, month: 12, day: 31))
        #expect(monthSummary.totalActiveKcal == 950) // earlierDec + mon + wed (excludes Jan 3)
        #expect(monthSummary.workoutCount == 2)

        let emptySummary = engine.aggregateLog(records: records, workouts: workouts, period: .month, containing: LocalDay(year: 2026, month: 10, day: 15))
        #expect(emptySummary.isEmpty == true)
        #expect(emptySummary.totalActiveKcal == 0)
        #expect(emptySummary.totalSteps == nil)
        #expect(emptySummary.totalDistanceMeters == nil)
        #expect(emptySummary.workoutCount == 0)
    }

    // MARK: - 4. computeTrends

    @Test("computeTrends handles 7d/30d, partial samples, paused exclusion, zero prior avg, and finite numbers")
    func computeTrendsBehavior() {
        // 3 active days in current 7d window, 1 paused day, 0 prior days
        let records = [
            makeRecord(day: today, activeKcal: 400, isPaused: false, steps: 8000),
            makeRecord(day: today.adding(days: -1, calendar: calendar), activeKcal: 500, isPaused: false, steps: 7000),
            makeRecord(day: today.adding(days: -2, calendar: calendar), activeKcal: 300, isPaused: false, steps: 6000),
            makeRecord(day: today.adding(days: -3, calendar: calendar), activeKcal: 999, isPaused: true, steps: nil)
        ]

        let report7 = engine.computeTrends(records: records, today: today, periodDays: 7)
        #expect(report7.periodDays == 7)
        #expect(report7.activeKcal.currentBars.count == 7)
        #expect(report7.activeKcal.previousBars.count == 7)
        // Paused day excluded from activeKcal average: (400 + 500 + 300) / 3 = 400
        #expect(report7.activeKcal.currentSampleCount == 3)
        #expect(report7.activeKcal.comparison.currentAverage == 400)
        #expect(report7.activeKcal.comparison.deltaPercent == nil)
        #expect(report7.activeKcal.sentence.contains("based on 3 of 7 days"))
        #expect(report7.steps.currentSampleCount == 3)
        #expect(report7.steps.comparison.currentAverage == 7000)
        #expect(report7.steps.comparison.deltaPercent == nil)

        // Zero prior average -> deltaPercent == nil (never NaN/Inf)
        let zeroPriorRecords = records + [
            makeRecord(day: today.adding(days: -8, calendar: calendar), activeKcal: 0, isPaused: false, steps: 0)
        ]
        let zeroPriorReport = engine.computeTrends(records: zeroPriorRecords, today: today, periodDays: 7)
        #expect(zeroPriorReport.activeKcal.comparison.deltaPercent == nil)
        #expect(zeroPriorReport.steps.comparison.deltaPercent == nil)
        #expect(zeroPriorReport.activeKcal.comparison.currentAverage.isFinite)

        // 30d comparison with non-zero prior
        let priorRecords = [
            makeRecord(day: today.adding(days: -35, calendar: calendar), activeKcal: 200, isPaused: false, steps: 3500)
        ]
        let report30 = engine.computeTrends(records: records + priorRecords, today: today, periodDays: 30)
        #expect(report30.periodDays == 30)
        #expect(report30.activeKcal.currentBars.count == 30)
        #expect(report30.activeKcal.previousBars.count == 30)
        #expect(report30.activeKcal.comparison.deltaPercent == 100.0)
        #expect(report30.steps.comparison.deltaPercent == 100.0)
    }

    // MARK: - 5. evaluateAwards

    @Test("evaluateAwards excludes pain days/.pain workouts, respects paused/rest days, checks 29 vs 30 days, and preserves earliest earnedOn")
    func evaluateAwardsSafetyAndIdempotence() {
        let painDay = LocalDay(year: 2026, month: 12, day: 1)
        let pausedGoalDay = LocalDay(year: 2026, month: 12, day: 2)
        let safeGoalDay = LocalDay(year: 2026, month: 12, day: 3)

        let painWorkout = WorkoutEntry(day: painDay, kind: .run, durationMinutes: 20)
        let ratedPainWorkoutDay = LocalDay(year: 2026, month: 12, day: 4)
        let ratedPainWorkout = WorkoutEntry(day: ratedPainWorkoutDay, kind: .strength, durationMinutes: 25)
        let feedback = [
            WorkoutFeedback(workoutId: ratedPainWorkout.id, day: ratedPainWorkoutDay, rating: .pain)
        ]

        // Week of Dec 7 (Mon) - Dec 13 (Sun): 2 distinct non-pain workout days + paused days -> meets target 2
        let monW1 = LocalDay(year: 2026, month: 12, day: 7)
        let thuW1 = LocalDay(year: 2026, month: 12, day: 10)
        let safeWorkouts = [
            WorkoutEntry(day: monW1, kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: thuW1, kind: .walk, durationMinutes: 30)
        ]

        // 29 active non-pain days -> active_days_30 must NOT unlock
        var records29: [DailyHistoryRecord] = [
            makeRecord(day: painDay, activeKcal: 500, goalKcal: 400, isPaused: false, steps: 8000, workoutCount: 1),
            makeRecord(day: pausedGoalDay, activeKcal: 500, goalKcal: 400, isPaused: true, steps: 8000, workoutCount: 0),
            makeRecord(day: safeGoalDay, activeKcal: 420, goalKcal: 400, isPaused: false, steps: 7000, workoutCount: 0)
        ]
        // Add 27 more active days (excluding painDay and ratedPainWorkoutDay, and pausedGoalDay + safeGoalDay + monW1 + thuW1)
        var added = 0
        var cursor = LocalDay(year: 2026, month: 11, day: 1)
        while added < 25 {
            records29.append(makeRecord(day: cursor, activeKcal: 250, goalKcal: 400, isPaused: false, steps: 5000, workoutCount: 0))
            added += 1
            cursor = cursor.adding(days: 1, calendar: calendar)
        }
        // Total non-pain active days: pausedGoalDay (1) + safeGoalDay (2) + monW1 (3) + thuW1 (4) + 25 = 29

        let goals = UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000)
        let awards29 = engine.evaluateAwards(
            records: records29,
            workouts: [painWorkout, ratedPainWorkout] + safeWorkouts,
            feedback: feedback,
            painDays: [painDay],
            goals: goals,
            existingAwards: []
        )

        #expect(awards29.first { $0.id == "first_workout" }?.earnedOn == monW1)
        #expect(awards29.first { $0.id == "first_move_goal" }?.earnedOn == safeGoalDay)
        #expect(awards29.first { $0.id == "consistent_week" }?.earnedOn == thuW1)
        #expect(awards29.first { $0.id == "active_days_30" }?.earnedOn == nil)

        // Add 30th active day -> active_days_30 unlocks
        let day30 = LocalDay(year: 2026, month: 12, day: 20)
        let records30 = records29 + [
            makeRecord(day: day30, activeKcal: 100, goalKcal: 400, isPaused: false, steps: 2000, workoutCount: 0)
        ]
        // Idempotent earliest earnedOn preserved for non-pain day
        let earlierMoveGoalEarned = LocalDay(year: 2026, month: 10, day: 1)
        let existingAwardsWithMoveGoal = [
            AwardItem(id: "first_move_goal", title: "First move goal", detail: "Old", earnedOn: earlierMoveGoalEarned)
        ]

        let awards30 = engine.evaluateAwards(
            records: records30,
            workouts: [painWorkout, ratedPainWorkout] + safeWorkouts,
            feedback: feedback,
            painDays: [painDay],
            goals: goals,
            existingAwards: existingAwardsWithMoveGoal
        )

        #expect(awards30.first { $0.id == "active_days_30" }?.earnedOn == day30)
        // Idempotent earliest earnedOn preserved
        #expect(awards30.first { $0.id == "first_move_goal" }?.earnedOn == earlierMoveGoalEarned)
    }

    @Test("upsertHistory leaves history empty for an all-missing snapshot")
    func upsertHistoryAllMissingSnapshotLeavesEmpty() {
        let previousDays = (1...7).map { offset in
            DailyActivity(
                day: today.adding(days: -offset, calendar: calendar),
                steps: nil,
                distanceMeters: nil,
                activeEnergyBurnedKcal: nil
            )
        }
        let snapshot = ActivitySnapshot(
            today: DailyActivity(day: today, steps: nil, distanceMeters: nil, activeEnergyBurnedKcal: nil),
            previousSevenDays: previousDays,
            sourceKind: .healthKit
        )

        let merged = engine.upsertHistory(
            existing: [],
            snapshot: snapshot,
            workouts: [],
            profile: UserProfile(age: 30, weightKg: 70),
            moveGoals: MoveGoals(defaultDailyKcal: 450),
            pauseState: PauseState.active(),
            today: today
        )

        #expect(merged.isEmpty)
    }

    @Test("upsertHistory clears hasEstimate and activeKcal when a -7...-1 manual workout is deleted")
    func upsertHistoryDeletedPastManualWorkoutClearsEstimate() {
        let twoDaysAgo = today.adding(days: -2, calendar: calendar)
        let priorEstimated = makeRecord(
            day: twoDaysAgo,
            activeKcal: 245,
            goalKcal: 400,
            isPaused: false,
            steps: 4000,
            distanceMeters: 3000,
            workoutCount: 1,
            hasEstimate: true
        )
        let snapshot = ActivitySnapshot(
            today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500, activeEnergyBurnedKcal: 200),
            previousSevenDays: [
                DailyActivity(day: twoDaysAgo, steps: 4000, distanceMeters: 3000, activeEnergyBurnedKcal: nil)
            ],
            sourceKind: .healthKit
        )

        let merged = engine.upsertHistory(
            existing: [priorEstimated],
            snapshot: snapshot,
            workouts: [],
            profile: UserProfile(age: 30, weightKg: 70),
            moveGoals: MoveGoals(defaultDailyKcal: 400),
            pauseState: PauseState.active(),
            today: today
        )

        let updatedPast = merged.first { $0.day == twoDaysAgo }
        #expect(updatedPast?.activeKcal == 0)
        #expect(updatedPast?.hasEstimate == false)
        #expect(updatedPast?.workoutCount == 0)
    }

    @Test("computeTrends discloses partial prior baseline sample count alongside current partial sample count")
    func computeTrendsPartialPriorBaselineLabeling() {
        let records = [
            makeRecord(day: today, activeKcal: 400, isPaused: false, steps: 8000),
            makeRecord(day: today.adding(days: -1, calendar: calendar), activeKcal: 500, isPaused: false, steps: 7000),
            makeRecord(day: today.adding(days: -35, calendar: calendar), activeKcal: 225, isPaused: false, steps: 3750),
            makeRecord(day: today.adding(days: -36, calendar: calendar), activeKcal: 225, isPaused: false, steps: 3750)
        ]

        let report30 = engine.computeTrends(records: records, today: today, periodDays: 30)
        #expect(report30.activeKcal.currentSampleCount == 2)
        #expect(report30.activeKcal.previousSampleCount == 2)
        #expect(report30.activeKcal.sentence.contains("based on 2 of 30 days"))
        #expect(report30.activeKcal.sentence.contains("prior 2 of 30 days"))
        #expect(report30.steps.sentence.contains("prior 2 of 30 days"))
    }

    @Test("evaluateAwards revokes or updates earnedOn when prior earned day retroactively becomes pain or loses workout")
    func evaluateAwardsRetroactivePainRevokesOrUpdates() {
        let day1 = LocalDay(year: 2026, month: 12, day: 1)
        let day2 = LocalDay(year: 2026, month: 12, day: 3)
        let workout1 = WorkoutEntry(day: day1, kind: .run, durationMinutes: 25)
        let workout2 = WorkoutEntry(day: day2, kind: .walk, durationMinutes: 30)

        let existingAwards = [
            AwardItem(id: "first_workout", title: "First workout", detail: "Old", earnedOn: day1),
            AwardItem(id: "first_move_goal", title: "First move goal", detail: "Old", earnedOn: day1),
            AwardItem(id: "consistent_week", title: "Consistent week", detail: "Old", earnedOn: day1)
        ]

        let records = [
            makeRecord(day: day1, activeKcal: 450, goalKcal: 400, isPaused: false, steps: 6000, workoutCount: 1),
            makeRecord(day: day2, activeKcal: 430, goalKcal: 400, isPaused: false, steps: 6000, workoutCount: 1)
        ]

        // Retroactively mark day1's workout as pain -> day1 enters allPainDays
        let updatedWithPain = engine.evaluateAwards(
            records: records,
            workouts: [workout1, workout2],
            feedback: [WorkoutFeedback(workoutId: workout1.id, day: day1, rating: .pain)],
            painDays: [],
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            existingAwards: existingAwards
        )

        #expect(updatedWithPain.first { $0.id == "first_workout" }?.earnedOn == day2)
        #expect(updatedWithPain.first { $0.id == "first_move_goal" }?.earnedOn == day2)
        #expect(updatedWithPain.first { $0.id == "consistent_week" }?.earnedOn == nil)

        // If all workouts are removed and day1 is a pain day, first_workout is revoked (nil)
        let revoked = engine.evaluateAwards(
            records: records,
            workouts: [],
            feedback: [],
            painDays: [day1],
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            existingAwards: existingAwards
        )

        #expect(revoked.first { $0.id == "first_workout" }?.earnedOn == nil)
        #expect(revoked.first { $0.id == "first_move_goal" }?.earnedOn == day2)
    }
}
