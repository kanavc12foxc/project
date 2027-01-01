import Foundation
import FitnessContracts

public struct FakeActivityDataSource: ActivityDataSource, Sendable {
    public enum Preset: Sendable {
        case normal
        case aboveAverage
        case belowAverage
        case partialHistory
        case allMissing
    }

    public let sourceKind: ActivitySourceKind = .fake
    private let preset: Preset
    private let activeEnergyBurnedKcal: Double?
    private let workoutIntervals: [DateInterval]
    private let calendar: Calendar

    public init(
        preset: Preset = .normal,
        activeEnergyBurnedKcal: Double? = nil,
        workoutIntervals: [DateInterval] = [],
        calendar: Calendar = .current
    ) {
        self.preset = preset
        self.activeEnergyBurnedKcal = activeEnergyBurnedKcal
        self.workoutIntervals = workoutIntervals
        self.calendar = calendar
    }

    public func requestAuthorizationIfNeeded() async {}

    public func requestActiveEnergyAuthorizationIfNeeded() async {}

    public func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot {
        let prevDays = (-7 ... -1).map { today.adding(days: $0, calendar: calendar) }

        switch preset {
        case .normal:
            let steps = [6000, 5800, 6200, 5900, 6100, 6000, 6000]
            let previous = zip(prevDays, steps).map { day, count in
                DailyActivity(day: day, steps: count, distanceMeters: Double(count) * 0.75)
            }
            return ActivitySnapshot(
                today: DailyActivity(
                    day: today,
                    steps: 6150,
                    distanceMeters: 4612.5,
                    activeEnergyBurnedKcal: activeEnergyBurnedKcal,
                    workoutIntervals: workoutIntervals
                ),
                previousSevenDays: previous,
                sourceKind: .fake
            )

        case .aboveAverage:
            let steps = [5000, 5200, 4800, 5100, 4900, 5000, 5000]
            let previous = zip(prevDays, steps).map { day, count in
                DailyActivity(day: day, steps: count, distanceMeters: Double(count) * 0.75)
            }
            return ActivitySnapshot(
                today: DailyActivity(day: today, steps: 8200, distanceMeters: 6150.0),
                previousSevenDays: previous,
                sourceKind: .fake
            )

        case .belowAverage:
            let steps = [7000, 7200, 6800, 7100, 6900, 7000, 7000]
            let previous = zip(prevDays, steps).map { day, count in
                DailyActivity(day: day, steps: count, distanceMeters: Double(count) * 0.75)
            }
            return ActivitySnapshot(
                today: DailyActivity(day: today, steps: 3200, distanceMeters: 2400.0),
                previousSevenDays: previous,
                sourceKind: .fake
            )

        case .partialHistory:
            let steps: [Int?] = [nil, 5500, nil, 6000, nil, nil, 6500]
            let previous = zip(prevDays, steps).map { day, count in
                DailyActivity(day: day, steps: count, distanceMeters: count.map { Double($0) * 0.75 })
            }
            return ActivitySnapshot(
                today: DailyActivity(day: today, steps: 5800, distanceMeters: 4350.0),
                previousSevenDays: previous,
                sourceKind: .fake
            )

        case .allMissing:
            let previous = prevDays.map { day in
                DailyActivity(day: day, steps: nil, distanceMeters: nil)
            }
            return ActivitySnapshot(
                today: DailyActivity(day: today, steps: nil, distanceMeters: nil),
                previousSevenDays: previous,
                sourceKind: .fake
            )
        }
    }
}
