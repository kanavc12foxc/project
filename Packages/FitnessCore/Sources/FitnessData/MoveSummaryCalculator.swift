import Foundation
import FitnessContracts

public struct MoveSummaryCalculator: Sendable {
    private let calorieEstimator: any CalorieEstimating
    private let calendar: Calendar

    public init(
        calorieEstimator: any CalorieEstimating = CalorieEstimator(),
        calendar: Calendar = .current
    ) {
        self.calorieEstimator = calorieEstimator
        self.calendar = calendar
    }

    public func calculate(
        day: LocalDay,
        activity: DailyActivity?,
        workouts: [WorkoutEntry],
        profile: UserProfile?,
        moveGoals: MoveGoals,
        pauseState: PauseState
    ) -> DailyMoveSummary {
        let goalKcal = moveGoals.goal(for: day, calendar: calendar)
        let healthKitActiveKcal = activity?.activeEnergyBurnedKcal
        let hkIntervals = activity?.workoutIntervals ?? []
        let hasHealthKitEnergy = (healthKitActiveKcal ?? 0) > 0
        let weightKg = profile?.weightKg ?? 0

        var manualEstimateKcal = 0.0
        var missingWeightForEstimate = false
        var deduplicatedWorkoutIds: [UUID] = []

        for workout in workouts where workout.day == day {
            if isDeduplicated(workout: workout, hkIntervals: hkIntervals, hasHealthKitEnergy: hasHealthKitEnergy) {
                deduplicatedWorkoutIds.append(workout.id)
                continue
            }

            if let estimated = calorieEstimator.estimateNetActiveKcal(
                kind: workout.kind,
                durationMinutes: workout.durationMinutes,
                weightKg: weightKg
            ) {
                manualEstimateKcal += estimated
            } else if workout.durationMinutes > 0 {
                missingWeightForEstimate = true
            }
        }

        let totalActiveKcal = (healthKitActiveKcal ?? 0) + manualEstimateKcal

        return DailyMoveSummary(
            day: day,
            goalKcal: goalKcal,
            healthKitActiveKcal: healthKitActiveKcal,
            manualEstimateKcal: manualEstimateKcal,
            totalActiveKcal: totalActiveKcal,
            isPaused: pauseState.isPaused(on: day),
            hasEstimate: manualEstimateKcal > 0,
            missingWeightForEstimate: missingWeightForEstimate,
            deduplicatedWorkoutIds: deduplicatedWorkoutIds
        )
    }

    private func isDeduplicated(
        workout: WorkoutEntry,
        hkIntervals: [DateInterval],
        hasHealthKitEnergy: Bool
    ) -> Bool {
        if let startTime = workout.startTime {
            let durationSeconds = TimeInterval(max(0, workout.durationMinutes) * 60)
            let workoutInterval = DateInterval(start: startTime, duration: durationSeconds)
            return hkIntervals.contains { interval in
                (interval.intersection(with: workoutInterval)?.duration ?? 0) > 0
            }
        }
        return hasHealthKitEnergy
    }
}
