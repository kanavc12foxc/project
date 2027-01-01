import Foundation
import FitnessContracts

public enum StepComparisonCalculator {
    public static func summarize(activity: ActivitySnapshot) -> StepSummary {
        let nonNilSteps = activity.previousSevenDays.compactMap(\.steps)
        let sampleCount = nonNilSteps.count

        let averageSteps: Int?
        if sampleCount > 0 {
            let total = nonNilSteps.reduce(0, +)
            averageSteps = Int((Double(total) / Double(sampleCount)).rounded())
        } else {
            averageSteps = nil
        }

        let todaySteps = activity.today.steps
        let comparison: StepComparison

        if let todaySteps {
            if let averageSteps {
                let delta = todaySteps - averageSteps
                if averageSteps == 0 {
                    if todaySteps == 0 {
                        comparison = .nearAverage(deltaSteps: 0, percentDiff: 0)
                    } else if delta > 0 {
                        comparison = .aboveAverage(deltaSteps: delta, percentDiff: nil)
                    } else {
                        comparison = .belowAverage(deltaSteps: delta, percentDiff: nil)
                    }
                } else {
                    let ratio = Double(delta) / Double(averageSteps)
                    let percentDiff = Int((ratio * 100.0).rounded())
                    if abs(ratio) <= 0.10 {
                        comparison = .nearAverage(deltaSteps: delta, percentDiff: percentDiff)
                    } else if delta < 0 {
                        comparison = .belowAverage(deltaSteps: delta, percentDiff: percentDiff)
                    } else {
                        comparison = .aboveAverage(deltaSteps: delta, percentDiff: percentDiff)
                    }
                }
            } else {
                comparison = .missingAverage
            }
        } else {
            comparison = .missingToday
        }

        return StepSummary(
            todaySteps: todaySteps,
            todayDistanceMeters: activity.today.distanceMeters,
            sevenDayAverageSteps: averageSteps,
            sevenDaySampleCount: sampleCount,
            comparison: comparison
        )
    }

    public static func allowedNumbers(from summary: StepSummary) -> Set<Int> {
        var numbers: Set<Int> = [1, 2, 7, summary.sevenDaySampleCount]

        if let todaySteps = summary.todaySteps {
            numbers.insert(todaySteps)
        }
        if let average = summary.sevenDayAverageSteps {
            numbers.insert(average)
        }

        switch summary.comparison {
        case .missingToday, .missingAverage:
            break
        case .nearAverage(let delta, let percent),
             .belowAverage(let delta, let percent),
             .aboveAverage(let delta, let percent):
            numbers.insert(delta)
            numbers.insert(abs(delta))
            if let percent {
                numbers.insert(percent)
                numbers.insert(abs(percent))
            }
        }

        return numbers
    }
}
