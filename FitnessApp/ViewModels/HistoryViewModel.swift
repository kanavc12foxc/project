import Foundation
import SwiftUI
import FitnessContracts
import FitnessData

@MainActor
@Observable
public final class HistoryViewModel {
    private let store: any LocalStore
    private let milestone2Store: (any Milestone2Store)?
    private let milestone3Store: any Milestone3Store
    private let activitySource: (any ActivityDataSource)?
    private let engine: HistoryTrendsAwardsEngine
    private let calendar: Calendar
    private let todayProvider: @Sendable () -> LocalDay

    public private(set) var selectedPeriod: HistoryPeriod = .week
    public private(set) var anchorDay: LocalDay
    public private(set) var trendsPeriodDays: Int = 7

    public private(set) var historyRecords: [DailyHistoryRecord] = []
    public private(set) var workouts: [WorkoutEntry] = []
    public private(set) var periodSummary: PeriodLogSummary?
    public private(set) var trendsReport: TrendsReport?
    public private(set) var awards: [AwardItem] = []

    public private(set) var isLoading = false
    public private(set) var errorMessage: String?

    public init(
        store: any LocalStore,
        milestone2Store: (any Milestone2Store)? = nil,
        milestone3Store: any Milestone3Store,
        activitySource: (any ActivityDataSource)? = nil,
        calorieEstimator: any CalorieEstimating = CalorieEstimator(),
        calendar: Calendar = .current,
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) }
    ) {
        self.store = store
        self.milestone2Store = milestone2Store
        self.milestone3Store = milestone3Store
        self.activitySource = activitySource
        self.engine = HistoryTrendsAwardsEngine(
            calendar: calendar,
            calorieEstimator: calorieEstimator
        )
        self.calendar = calendar
        self.todayProvider = todayProvider
        self.anchorDay = todayProvider()
    }

    public var canStepForward: Bool {
        let today = todayProvider()
        switch selectedPeriod {
        case .day:
            return anchorDay.adding(days: 1, calendar: calendar) <= today
        case .week:
            if let summary = periodSummary {
                return summary.range.upperBound < today
            }
            return anchorDay.adding(days: 7, calendar: calendar) <= today
        case .month:
            return nextMonthAnchor(from: anchorDay) <= today
        }
    }

    public var periodTitle: String {
        guard let summary = periodSummary else {
            return anchorDay.isoString
        }
        switch selectedPeriod {
        case .day:
            return formatDay(summary.range.lowerBound)
        case .week:
            return "\(formatShortDay(summary.range.lowerBound)) – \(formatShortDay(summary.range.upperBound))"
        case .month:
            return formatMonth(summary.range.lowerBound)
        }
    }

    public func load() async {
        isLoading = true
        errorMessage = nil
        let today = todayProvider()
        if anchorDay > today {
            anchorDay = today
        }

        do {
            // Read existing persisted files first; if any JSON is corrupt, throw before any write.
            let existingHistory = try milestone3Store.loadActivityHistory()
            let existingAwards = try milestone3Store.loadAwards()
            let loadedWorkouts = try store.loadWorkouts()
            let goals = try milestone2Store?.loadGoals() ?? .default()
            let profile = try milestone2Store?.loadProfile()
            let moveGoals = try milestone3Store.loadMoveGoals()
            let pauseState = try milestone3Store.loadPauseState()
            let feedback = try milestone2Store?.loadFeedback() ?? []
            let progressionState = try milestone2Store?.loadProgressionState()

            let snapshot: ActivitySnapshot?
            if let activitySource {
                snapshot = await activitySource.fetchSnapshot(for: today)
            } else {
                snapshot = nil
            }

            let updatedHistory: [DailyHistoryRecord]
            if let snapshot {
                let upserted = engine.upsertHistory(
                    existing: existingHistory,
                    snapshot: snapshot,
                    workouts: loadedWorkouts,
                    profile: profile,
                    moveGoals: moveGoals,
                    pauseState: pauseState,
                    today: today
                )
                updatedHistory = engine.recomputeWorkoutCountsOnly(
                    existing: upserted,
                    workouts: loadedWorkouts
                )
            } else if !existingHistory.isEmpty {
                updatedHistory = engine.recomputeWorkoutCountsOnly(
                    existing: existingHistory,
                    workouts: loadedWorkouts
                )
            } else {
                updatedHistory = []
            }

            var painDays = Set<LocalDay>()
            if let painHoldDay = progressionState?.painHoldSinceDay {
                painDays.insert(painHoldDay)
            }
            for item in feedback where item.rating == .pain {
                painDays.insert(item.day)
            }

            for checkIn in try store.loadCheckIns() where checkIn.status == .painOrUnwell {
                painDays.insert(checkIn.day)
            }

            let updatedAwards = engine.evaluateAwards(
                records: updatedHistory,
                workouts: loadedWorkouts,
                feedback: feedback,
                painDays: painDays,
                goals: goals,
                existingAwards: existingAwards
            )

            if (snapshot != nil || !existingHistory.isEmpty) && updatedHistory != existingHistory {
                try milestone3Store.saveActivityHistory(updatedHistory)
            }
            if updatedAwards != existingAwards {
                try milestone3Store.saveAwards(updatedAwards)
            }

            historyRecords = updatedHistory
            workouts = loadedWorkouts
            awards = updatedAwards
            recomputePeriodSummary()
            recomputeTrendsReport(today: today)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    public func selectPeriod(_ period: HistoryPeriod) {
        selectedPeriod = period
        let today = todayProvider()
        if anchorDay > today {
            anchorDay = today
        }
        recomputePeriodSummary()
    }

    public func stepBackward() {
        switch selectedPeriod {
        case .day:
            anchorDay = anchorDay.adding(days: -1, calendar: calendar)
        case .week:
            anchorDay = anchorDay.adding(days: -7, calendar: calendar)
        case .month:
            if let date = anchorDay.toDate(calendar: calendar),
               let shifted = calendar.date(byAdding: .month, value: -1, to: date) {
                anchorDay = LocalDay.from(shifted, calendar: calendar)
            }
        }
        recomputePeriodSummary()
    }

    public func stepForward() {
        guard canStepForward else { return }
        let today = todayProvider()
        let nextDay: LocalDay
        switch selectedPeriod {
        case .day:
            nextDay = anchorDay.adding(days: 1, calendar: calendar)
        case .week:
            nextDay = anchorDay.adding(days: 7, calendar: calendar)
        case .month:
            nextDay = nextMonthAnchor(from: anchorDay)
        }
        anchorDay = min(nextDay, today)
        recomputePeriodSummary()
    }

    public func selectTrendsPeriodDays(_ days: Int) {
        trendsPeriodDays = (days == 30) ? 30 : 7
        recomputeTrendsReport(today: todayProvider())
    }

    private func recomputePeriodSummary() {
        periodSummary = engine.aggregateLog(
            records: historyRecords,
            workouts: workouts,
            period: selectedPeriod,
            containing: anchorDay
        )
    }

    private func recomputeTrendsReport(today: LocalDay) {
        trendsReport = engine.computeTrends(
            records: historyRecords,
            today: today,
            periodDays: trendsPeriodDays
        )
    }

    private func nextMonthAnchor(from day: LocalDay) -> LocalDay {
        let firstOfCurrent = LocalDay(year: day.year, month: day.month, day: 1)
        guard let date = firstOfCurrent.toDate(calendar: calendar),
              let next = calendar.date(byAdding: .month, value: 1, to: date) else {
            return day
        }
        return LocalDay.from(next, calendar: calendar)
    }

    private static func makeFormatter(calendar: Calendar, dateFormat: String? = nil, dateStyle: DateFormatter.Style = .none) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        if let dateFormat {
            formatter.dateFormat = dateFormat
        } else {
            formatter.dateStyle = dateStyle
            formatter.timeStyle = .none
        }
        return formatter
    }

    private static let cachedMediumFormatter = makeFormatter(calendar: Calendar(identifier: .gregorian), dateStyle: .medium)
    private static let cachedShortFormatter = makeFormatter(calendar: Calendar(identifier: .gregorian), dateFormat: "MMM d")
    private static let cachedMonthFormatter = makeFormatter(calendar: Calendar(identifier: .gregorian), dateFormat: "MMMM yyyy")

    private func formatDay(_ day: LocalDay) -> String {
        guard let date = day.toDate(calendar: calendar) else { return day.isoString }
        let formatter = calendar == Self.cachedMediumFormatter.calendar
            ? Self.cachedMediumFormatter
            : Self.makeFormatter(calendar: calendar, dateStyle: .medium)
        return formatter.string(from: date)
    }

    private func formatShortDay(_ day: LocalDay) -> String {
        guard let date = day.toDate(calendar: calendar) else { return day.isoString }
        let formatter = calendar == Self.cachedShortFormatter.calendar
            ? Self.cachedShortFormatter
            : Self.makeFormatter(calendar: calendar, dateFormat: "MMM d")
        return formatter.string(from: date)
    }

    private func formatMonth(_ day: LocalDay) -> String {
        guard let date = day.toDate(calendar: calendar) else { return day.isoString }
        let formatter = calendar == Self.cachedMonthFormatter.calendar
            ? Self.cachedMonthFormatter
            : Self.makeFormatter(calendar: calendar, dateFormat: "MMMM yyyy")
        return formatter.string(from: date)
    }
}
