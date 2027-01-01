import Foundation
import FitnessContracts

public struct PeriodLogSummary: Sendable, Equatable {
    public let period: HistoryPeriod
    public let range: ClosedRange<LocalDay>
    public let totalActiveKcal: Double
    public let totalGoalKcal: Int
    public let totalSteps: Int?
    public let totalDistanceMeters: Double?
    public let workoutCount: Int
    public let hasEstimate: Bool
    public let pausedDaysCount: Int
    public let records: [DailyHistoryRecord]
    public let workouts: [WorkoutEntry]

    public var isEmpty: Bool {
        records.isEmpty && workouts.isEmpty
    }

    public init(
        period: HistoryPeriod,
        range: ClosedRange<LocalDay>,
        totalActiveKcal: Double,
        totalGoalKcal: Int,
        totalSteps: Int?,
        totalDistanceMeters: Double?,
        workoutCount: Int,
        hasEstimate: Bool,
        pausedDaysCount: Int,
        records: [DailyHistoryRecord],
        workouts: [WorkoutEntry]
    ) {
        self.period = period
        self.range = range
        self.totalActiveKcal = totalActiveKcal
        self.totalGoalKcal = totalGoalKcal
        self.totalSteps = totalSteps
        self.totalDistanceMeters = totalDistanceMeters
        self.workoutCount = workoutCount
        self.hasEstimate = hasEstimate
        self.pausedDaysCount = pausedDaysCount
        self.records = records
        self.workouts = workouts
    }
}

public struct TrendBarPoint: Sendable, Equatable, Identifiable {
    public var id: String { day.isoString }
    public let day: LocalDay
    public let label: String
    public let value: Double?
    public let isPaused: Bool

    public init(day: LocalDay, label: String, value: Double?, isPaused: Bool) {
        self.day = day
        self.label = label
        self.value = value
        self.isPaused = isPaused
    }
}

public struct TrendSection: Sendable, Equatable {
    public let comparison: TrendComparison
    public let sentence: String
    public let currentBars: [TrendBarPoint]
    public let previousBars: [TrendBarPoint]
    public let currentSampleCount: Int
    public let previousSampleCount: Int

    public init(
        comparison: TrendComparison,
        sentence: String,
        currentBars: [TrendBarPoint],
        previousBars: [TrendBarPoint],
        currentSampleCount: Int,
        previousSampleCount: Int
    ) {
        self.comparison = comparison
        self.sentence = sentence
        self.currentBars = currentBars
        self.previousBars = previousBars
        self.currentSampleCount = currentSampleCount
        self.previousSampleCount = previousSampleCount
    }
}

public struct TrendsReport: Sendable, Equatable {
    public let periodDays: Int
    public let activeKcal: TrendSection
    public let steps: TrendSection

    public init(periodDays: Int, activeKcal: TrendSection, steps: TrendSection) {
        self.periodDays = periodDays
        self.activeKcal = activeKcal
        self.steps = steps
    }
}

/// Deterministic local engine for activity history merging, period log aggregation,
/// 7/30-day trends, and rest- and pain-safe text milestones.
public struct HistoryTrendsAwardsEngine: Sendable {
    private let calendar: Calendar
    private let moveSummaryCalculator: MoveSummaryCalculator
    private let ruleEngine: RuleEngine

    public init(
        calendar: Calendar = .current,
        calorieEstimator: any CalorieEstimating = CalorieEstimator()
    ) {
        self.calendar = calendar
        self.moveSummaryCalculator = MoveSummaryCalculator(
            calorieEstimator: calorieEstimator,
            calendar: calendar
        )
        self.ruleEngine = RuleEngine(calendar: calendar)
    }

    /// Merges the 8-day `ActivitySnapshot` (`-7...0`) into `existing` without erasing older records.
    public func upsertHistory(
        existing: [DailyHistoryRecord],
        snapshot: ActivitySnapshot,
        workouts: [WorkoutEntry],
        profile: UserProfile?,
        moveGoals: MoveGoals,
        pauseState: PauseState,
        today: LocalDay
    ) -> [DailyHistoryRecord] {
        var byDay = Dictionary(existing.map { ($0.day, $0) }, uniquingKeysWith: { _, latest in latest })
        let workoutsByDay = Dictionary(grouping: workouts, by: \.day)

        for activity in snapshot.previousSevenDays where activity.day != today {
            let dayWorkouts = workoutsByDay[activity.day] ?? []
            let prior = byDay[activity.day]
            if prior == nil,
               dayWorkouts.isEmpty,
               !pauseState.isPaused(on: activity.day),
               activity.steps == nil,
               activity.distanceMeters == nil,
               activity.activeEnergyBurnedKcal == nil {
                continue
            }

            let summary = moveSummaryCalculator.calculate(
                day: activity.day,
                activity: activity,
                workouts: dayWorkouts,
                profile: profile,
                moveGoals: moveGoals,
                pauseState: pauseState
            )

            let activeKcal: Double
            let hasEstimate: Bool
            if activity.activeEnergyBurnedKcal != nil || !dayWorkouts.isEmpty {
                activeKcal = summary.totalActiveKcal
                hasEstimate = summary.hasEstimate
            } else if let prior, !prior.hasEstimate {
                activeKcal = prior.activeKcal
                hasEstimate = false
            } else {
                activeKcal = 0
                hasEstimate = false
            }

            byDay[activity.day] = DailyHistoryRecord(
                day: activity.day,
                activeKcal: activeKcal,
                goalKcal: prior?.goalKcal ?? summary.goalKcal,
                isPaused: prior?.isPaused ?? summary.isPaused,
                steps: activity.steps ?? prior?.steps,
                distanceMeters: activity.distanceMeters ?? prior?.distanceMeters,
                workoutCount: dayWorkouts.count,
                hasEstimate: hasEstimate
            )
        }

        let todayWorkouts = workoutsByDay[today] ?? []
        let todayActivity: DailyActivity? = (snapshot.today.day == today)
            ? snapshot.today
            : snapshot.previousSevenDays.first(where: { $0.day == today })
        let priorToday = byDay[today]

        if priorToday != nil ||
            !todayWorkouts.isEmpty ||
            pauseState.isPaused(on: today) ||
            todayActivity?.steps != nil ||
            todayActivity?.distanceMeters != nil ||
            todayActivity?.activeEnergyBurnedKcal != nil {
            let todaySummary = moveSummaryCalculator.calculate(
                day: today,
                activity: todayActivity,
                workouts: todayWorkouts,
                profile: profile,
                moveGoals: moveGoals,
                pauseState: pauseState
            )

            byDay[today] = DailyHistoryRecord(
                day: today,
                activeKcal: todaySummary.totalActiveKcal,
                goalKcal: todaySummary.goalKcal,
                isPaused: todaySummary.isPaused,
                steps: todayActivity?.steps ?? priorToday?.steps,
                distanceMeters: todayActivity?.distanceMeters ?? priorToday?.distanceMeters,
                workoutCount: todayWorkouts.count,
                hasEstimate: todaySummary.hasEstimate
            )
        }

        return byDay.values.sorted { $0.day < $1.day }
    }

    /// Recomputes `workoutCount` for existing history records without wiping stored HealthKit `activeKcal`.
    public func recomputeWorkoutCountsOnly(
        existing: [DailyHistoryRecord],
        workouts: [WorkoutEntry]
    ) -> [DailyHistoryRecord] {
        let workoutsByDay = Dictionary(grouping: workouts, by: \.day)
        return existing
            .map { record in
                DailyHistoryRecord(
                    day: record.day,
                    activeKcal: record.activeKcal,
                    goalKcal: record.goalKcal,
                    isPaused: record.isPaused,
                    steps: record.steps,
                    distanceMeters: record.distanceMeters,
                    workoutCount: workoutsByDay[record.day]?.count ?? 0,
                    hasEstimate: record.hasEstimate
                )
            }
            .sorted { $0.day < $1.day }
    }

    /// Aggregates stored daily history records and workouts for `.day`, `.week` (Mon–Sun), or `.month`.
    public func aggregateLog(
        records: [DailyHistoryRecord],
        workouts: [WorkoutEntry],
        period: HistoryPeriod,
        containing day: LocalDay
    ) -> PeriodLogSummary {
        let range = periodRange(for: period, containing: day)
        let periodRecords = records
            .filter { range.contains($0.day) }
            .sorted { $0.day < $1.day }
        let periodWorkouts = workouts
            .filter { range.contains($0.day) }
            .sorted {
                if $0.day != $1.day { return $0.day < $1.day }
                return $0.createdAt < $1.createdAt
            }

        let totalActiveKcal = periodRecords.reduce(0.0) { $0 + $1.activeKcal }
        let totalGoalKcal = periodRecords.reduce(0) { $0 + $1.goalKcal }
        let stepValues = periodRecords.compactMap(\.steps)
        let distanceValues = periodRecords.compactMap(\.distanceMeters)
        let totalSteps = stepValues.isEmpty ? nil : stepValues.reduce(0, +)
        let totalDistanceMeters = distanceValues.isEmpty ? nil : distanceValues.reduce(0.0, +)
        let recordWorkouts = periodRecords.reduce(0) { $0 + $1.workoutCount }
        let workoutCount = max(periodWorkouts.count, recordWorkouts)
        let hasEstimate = periodRecords.contains(where: \.hasEstimate)
        let pausedDaysCount = periodRecords.filter(\.isPaused).count

        return PeriodLogSummary(
            period: period,
            range: range,
            totalActiveKcal: totalActiveKcal,
            totalGoalKcal: totalGoalKcal,
            totalSteps: totalSteps,
            totalDistanceMeters: totalDistanceMeters,
            workoutCount: workoutCount,
            hasEstimate: hasEstimate,
            pausedDaysCount: pausedDaysCount,
            records: periodRecords,
            workouts: periodWorkouts
        )
    }

    /// Computes 7-day or 30-day trend comparisons, aligned bar points, and neutral template sentences.
    public func computeTrends(
        records: [DailyHistoryRecord],
        today: LocalDay,
        periodDays: Int
    ) -> TrendsReport {
        let windowDays = (periodDays == 30) ? 30 : 7
        let byDay = Dictionary(records.map { ($0.day, $0) }, uniquingKeysWith: { _, latest in latest })

        let allDays = consecutiveDays(endingAt: today, count: 2 * windowDays)
        let previousDays = Array(allDays.prefix(windowDays))
        let currentDays = Array(allDays.suffix(windowDays))

        let activeKcalSection = buildTrendSection(
            metricLabel: "Active calories",
            unitLabel: "kcal",
            periodDays: windowDays,
            currentDays: currentDays,
            previousDays: previousDays,
            byDay: byDay
        ) { record in
            record.isPaused ? nil : record.activeKcal
        }

        let stepsSection = buildTrendSection(
            metricLabel: "Steps",
            unitLabel: "per day",
            periodDays: windowDays,
            currentDays: currentDays,
            previousDays: previousDays,
            byDay: byDay
        ) { record in
            record.steps.map(Double.init)
        }

        return TrendsReport(
            periodDays: windowDays,
            activeKcal: activeKcalSection,
            steps: stepsSection
        )
    }

    /// Evaluates the 4 canonical rest- and pain-safe text milestones idempotently.
    public func evaluateAwards(
        records: [DailyHistoryRecord],
        workouts: [WorkoutEntry],
        feedback: [WorkoutFeedback],
        painDays: Set<LocalDay>,
        goals: UserGoals,
        existingAwards: [AwardItem]
    ) -> [AwardItem] {
        let painFeedbacks = feedback.filter { $0.rating == .pain }
        let painWorkoutIds = Set(painFeedbacks.map(\.workoutId))
        let allPainDays = painDays.union(painFeedbacks.map(\.day))

        let safeWorkouts = workouts.filter { workout in
            !allPainDays.contains(workout.day) && !painWorkoutIds.contains(workout.id)
        }

        // 1. first_workout
        let firstWorkoutEarnedOn = safeWorkouts.map(\.day).min()

        // 2. first_move_goal
        let firstMoveGoalEarnedOn = records
            .filter { record in
                !record.isPaused &&
                !allPainDays.contains(record.day) &&
                record.goalKcal > 0 &&
                record.activeKcal >= Double(record.goalKcal)
            }
            .map(\.day)
            .min()

        // 3. consistent_week (Mon–Sun week meeting weeklyWorkoutTarget on distinct non-pain days)
        let target = max(1, goals.weeklyWorkoutTarget)
        var workoutDaysByWeek: [LocalDay: Set<LocalDay>] = [:]
        for workout in safeWorkouts {
            let weekStart = ruleEngine.monSunWeekRange(containing: workout.day).lowerBound
            workoutDaysByWeek[weekStart, default: []].insert(workout.day)
        }
        let consistentWeekEarnedOn: LocalDay? = workoutDaysByWeek.values
            .compactMap { distinctDays -> LocalDay? in
                let sorted = distinctDays.sorted()
                guard sorted.count >= target else { return nil }
                return sorted[target - 1]
            }
            .min()

        // 4. active_days_30 (cumulative 30 distinct non-pain active days)
        var activeDays = Set<LocalDay>()
        for record in records where !allPainDays.contains(record.day) {
            if record.workoutCount > 0 || record.activeKcal > 0 || (record.steps ?? 0) > 0 {
                activeDays.insert(record.day)
            }
        }
        for workout in safeWorkouts {
            activeDays.insert(workout.day)
        }
        let sortedActiveDays = activeDays.sorted()
        let activeDays30EarnedOn: LocalDay? = sortedActiveDays.count >= 30 ? sortedActiveDays[29] : nil

        let existingById = Dictionary(existingAwards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let safeWorkoutDays = Set(safeWorkouts.map(\.day))
        func preservedEarnedOn(for id: String) -> LocalDay? {
            guard let priorDay = existingById[id]?.earnedOn,
                  !allPainDays.contains(priorDay) else {
                return nil
            }
            if id == "first_workout" && !safeWorkoutDays.contains(priorDay) {
                return nil
            }
            return priorDay
        }

        let definitions: [(id: String, title: String, detail: String, earnedOn: LocalDay?)] = [
            (
                "first_workout",
                "First workout",
                "Logged a workout on a healthy day.",
                earliest(preservedEarnedOn(for: "first_workout"), firstWorkoutEarnedOn)
            ),
            (
                "first_move_goal",
                "First move goal",
                "Reached your daily move goal on a non-paused day.",
                earliest(preservedEarnedOn(for: "first_move_goal"), firstMoveGoalEarnedOn)
            ),
            (
                "consistent_week",
                "Consistent week",
                "Met your weekly workout target in a Monday–Sunday week.",
                earliest(preservedEarnedOn(for: "consistent_week"), consistentWeekEarnedOn)
            ),
            (
                "active_days_30",
                "30 active days",
                "Recorded 30 cumulative active days over time.",
                earliest(preservedEarnedOn(for: "active_days_30"), activeDays30EarnedOn)
            )
        ]

        return definitions.map { def in
            AwardItem(id: def.id, title: def.title, detail: def.detail, earnedOn: def.earnedOn)
        }
    }

    // MARK: - Helpers

    private func periodRange(for period: HistoryPeriod, containing day: LocalDay) -> ClosedRange<LocalDay> {
        switch period {
        case .day:
            return day...day
        case .week:
            return ruleEngine.monSunWeekRange(containing: day)
        case .month:
            let firstDay = LocalDay(year: day.year, month: day.month, day: 1)
            guard let firstDate = firstDay.toDate(calendar: calendar),
                  let dayRange = calendar.range(of: .day, in: .month, for: firstDate) else {
                return day...day
            }
            let lastDay = LocalDay(year: day.year, month: day.month, day: dayRange.upperBound - 1)
            return firstDay...lastDay
        }
    }

    private func buildTrendSection(
        metricLabel: String,
        unitLabel: String,
        periodDays: Int,
        currentDays: [LocalDay],
        previousDays: [LocalDay],
        byDay: [LocalDay: DailyHistoryRecord],
        extractor: (DailyHistoryRecord) -> Double?
    ) -> TrendSection {
        let currentBars = currentDays.map { day -> TrendBarPoint in
            let record = byDay[day]
            return TrendBarPoint(
                day: day,
                label: shortLabel(for: day),
                value: record.flatMap(extractor),
                isPaused: record?.isPaused ?? false
            )
        }
        let previousBars = previousDays.map { day -> TrendBarPoint in
            let record = byDay[day]
            return TrendBarPoint(
                day: day,
                label: shortLabel(for: day),
                value: record.flatMap(extractor),
                isPaused: record?.isPaused ?? false
            )
        }

        let currentValues = currentBars.compactMap(\.value)
        let previousValues = previousBars.compactMap(\.value)

        let currentAvg = currentValues.isEmpty ? 0.0 : currentValues.reduce(0.0, +) / Double(currentValues.count)
        let previousAvg = previousValues.isEmpty ? 0.0 : previousValues.reduce(0.0, +) / Double(previousValues.count)

        let deltaPercent: Double?
        if !previousValues.isEmpty && previousAvg > 0 {
            let raw = ((currentAvg - previousAvg) / previousAvg) * 100.0
            deltaPercent = raw.isFinite ? raw : nil
        } else {
            deltaPercent = nil
        }

        let comparison = TrendComparison(
            metricLabel: metricLabel,
            currentAverage: currentAvg,
            previousAverage: previousAvg,
            deltaPercent: deltaPercent,
            periodDays: periodDays
        )

        let sentence = formatTrendSentence(
            metricLabel: metricLabel,
            unitLabel: unitLabel,
            periodDays: periodDays,
            currentSampleCount: currentValues.count,
            previousSampleCount: previousValues.count,
            currentAvg: currentAvg,
            previousAvg: previousAvg,
            deltaPercent: deltaPercent
        )

        return TrendSection(
            comparison: comparison,
            sentence: sentence,
            currentBars: currentBars,
            previousBars: previousBars,
            currentSampleCount: currentValues.count,
            previousSampleCount: previousValues.count
        )
    }

    private func formatTrendSentence(
        metricLabel: String,
        unitLabel: String,
        periodDays: Int,
        currentSampleCount: Int,
        previousSampleCount: Int,
        currentAvg: Double,
        previousAvg: Double,
        deltaPercent: Double?
    ) -> String {
        if currentSampleCount == 0 {
            return "No \(metricLabel.lowercased()) data recorded in the last \(periodDays) days."
        }

        let currentText = "\(Int(currentAvg.rounded()))"
        let sampleSuffix = currentSampleCount < periodDays
            ? " (based on \(currentSampleCount) of \(periodDays) days)"
            : ""

        guard let deltaPercent else {
            return "\(metricLabel) averaged \(currentText) \(unitLabel) over the last \(periodDays) days\(sampleSuffix), with no prior \(periodDays)-day baseline yet."
        }

        let previousText = "\(Int(previousAvg.rounded()))"
        let roundedAbsDelta = Int(abs(deltaPercent).rounded())
        let comparisonPhrase: String
        if roundedAbsDelta < 1 {
            comparisonPhrase = "similar to"
        } else if deltaPercent > 0 {
            comparisonPhrase = "\(roundedAbsDelta)% higher than"
        } else {
            comparisonPhrase = "\(roundedAbsDelta)% lower than"
        }

        let previousWindowLabel = (previousSampleCount > 0 && previousSampleCount < periodDays)
            ? "prior \(previousSampleCount) of \(periodDays) days"
            : "prior \(periodDays) days"

        return "\(metricLabel) averaged \(currentText) \(unitLabel) over the last \(periodDays) days\(sampleSuffix), \(comparisonPhrase) the \(previousWindowLabel) (\(previousText) \(unitLabel))."
    }

    private func consecutiveDays(endingAt endDay: LocalDay, count: Int) -> [LocalDay] {
        guard count > 0, let endDate = endDay.toDate(calendar: calendar) else {
            return []
        }
        var days: [LocalDay] = []
        days.reserveCapacity(count)
        for offset in (0..<count).reversed() {
            if let date = calendar.date(byAdding: .day, value: -offset, to: endDate) {
                days.append(LocalDay.from(date, calendar: calendar))
            } else {
                days.append(endDay.adding(days: -offset, calendar: calendar))
            }
        }
        return days
    }

    private func shortLabel(for day: LocalDay) -> String {
        "\(day.month)/\(day.day)"
    }

    private func earliest(_ lhs: LocalDay?, _ rhs: LocalDay?) -> LocalDay? {
        switch (lhs, rhs) {
        case let (l?, r?): return min(l, r)
        case let (l?, nil): return l
        case let (nil, r?): return r
        case (nil, nil): return nil
        }
    }
}
