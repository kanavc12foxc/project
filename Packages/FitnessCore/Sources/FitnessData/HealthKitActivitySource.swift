#if canImport(HealthKit)
import Foundation
import HealthKit
import FitnessContracts

public final class HealthKitActivitySource: ActivityDataSource, @unchecked Sendable {
    public let sourceKind: ActivitySourceKind = .healthKit
    private let healthStore: HKHealthStore
    private let calendar: Calendar
    private let authLock = NSLock()
    private var didRequestAuth = false
    private var didRequestActiveEnergyAuth = false

    public init(healthStore: HKHealthStore = HKHealthStore(), calendar: Calendar = .current) {
        self.healthStore = healthStore
        self.calendar = calendar
    }

    public func requestAuthorizationIfNeeded() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let shouldRequest = authLock.withLock { () -> Bool in
            if didRequestAuth { return false }
            didRequestAuth = true
            return true
        }
        guard shouldRequest else { return }
        let readTypes: Set<HKObjectType> = [
            HKQuantityType(.stepCount),
            HKQuantityType(.distanceWalkingRunning)
        ]
        try? await healthStore.requestAuthorization(toShare: [], read: readTypes)
    }

    public func requestActiveEnergyAuthorizationIfNeeded() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let shouldRequest = authLock.withLock { () -> Bool in
            if didRequestActiveEnergyAuth { return false }
            didRequestActiveEnergyAuth = true
            return true
        }
        guard shouldRequest else { return }
        let readTypes: Set<HKObjectType> = [
            HKQuantityType(.activeEnergyBurned),
            HKWorkoutType.workoutType()
        ]
        try? await healthStore.requestAuthorization(toShare: [], read: readTypes)
    }

    public func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot {
        let prevDays = (-7 ... -1).map { today.adding(days: $0, calendar: calendar) }
        guard HKHealthStore.isHealthDataAvailable() else {
            return emptySnapshot(today: today, prevDays: prevDays)
        }

        let allDays = prevDays + [today]
        guard let firstDay = allDays.first,
              let startDate = firstDay.toDate(calendar: calendar),
              let endDate = today.adding(days: 1, calendar: calendar).toDate(calendar: calendar) else {
            return emptySnapshot(today: today, prevDays: prevDays)
        }

        async let stepsByDay = fetchDailyCumulativeSums(
            identifier: .stepCount,
            unit: .count(),
            startDate: startDate,
            endDate: endDate
        )
        async let distanceByDay = fetchDailyCumulativeSums(
            identifier: .distanceWalkingRunning,
            unit: .meter(),
            startDate: startDate,
            endDate: endDate
        )
        async let activeEnergyByDay = fetchDailyCumulativeSums(
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            startDate: startDate,
            endDate: endDate
        )
        async let workoutIntervalsByDay = fetchWorkoutIntervals(
            startDate: startDate,
            endDate: endDate
        )

        let (stepsMap, distanceMap, activeEnergyMap, intervalsMap) = await (
            stepsByDay,
            distanceByDay,
            activeEnergyByDay,
            workoutIntervalsByDay
        )

        let previous = prevDays.map { day in
            DailyActivity(
                day: day,
                steps: stepsMap[day].map { Int($0.rounded()) },
                distanceMeters: distanceMap[day],
                activeEnergyBurnedKcal: activeEnergyMap[day],
                workoutIntervals: intervalsMap[day] ?? []
            )
        }
        let todayActivity = DailyActivity(
            day: today,
            steps: stepsMap[today].map { Int($0.rounded()) },
            distanceMeters: distanceMap[today],
            activeEnergyBurnedKcal: activeEnergyMap[today],
            workoutIntervals: intervalsMap[today] ?? []
        )

        return ActivitySnapshot(
            today: todayActivity,
            previousSevenDays: previous,
            sourceKind: .healthKit
        )
    }

    private func emptySnapshot(today: LocalDay, prevDays: [LocalDay]) -> ActivitySnapshot {
        ActivitySnapshot(
            today: DailyActivity(day: today, steps: nil, distanceMeters: nil),
            previousSevenDays: prevDays.map { DailyActivity(day: $0, steps: nil, distanceMeters: nil) },
            sourceKind: .healthKit
        )
    }

    private func fetchDailyCumulativeSums(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        startDate: Date,
        endDate: Date
    ) async -> [LocalDay: Double] {
        let quantityType = HKQuantityType(identifier)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let anchorDate = calendar.startOfDay(for: startDate)
        let interval = DateComponents(day: 1)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: anchorDate,
                intervalComponents: interval
            )
            query.initialResultsHandler = { [calendar] _, results, _ in
                guard let results else {
                    continuation.resume(returning: [:])
                    return
                }
                var map: [LocalDay: Double] = [:]
                results.enumerateStatistics(from: startDate, to: endDate) { statistics, _ in
                    if let sum = statistics.sumQuantity() {
                        let day = LocalDay.from(statistics.startDate, calendar: calendar)
                        map[day] = sum.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: map)
            }
            healthStore.execute(query)
        }
    }

    private func fetchWorkoutIntervals(
        startDate: Date,
        endDate: Date
    ) async -> [LocalDay: [DateInterval]] {
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKWorkoutType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { [calendar] _, samples, _ in
                guard let workouts = samples as? [HKWorkout] else {
                    continuation.resume(returning: [:])
                    return
                }
                var map: [LocalDay: [DateInterval]] = [:]
                for workout in workouts {
                    let interval = DateInterval(start: workout.startDate, end: workout.endDate)
                    let startDay = LocalDay.from(workout.startDate, calendar: calendar)
                    let endDay = LocalDay.from(workout.endDate, calendar: calendar)
                    var cursor = startDay
                    while cursor <= endDay {
                        map[cursor, default: []].append(interval)
                        let next = cursor.adding(days: 1, calendar: calendar)
                        if next == cursor { break }
                        cursor = next
                    }
                }
                continuation.resume(returning: map)
            }
            healthStore.execute(query)
        }
    }
}
#endif
