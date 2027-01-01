import Foundation
import FitnessContracts

public struct ProgressionEngine: Sendable {
    public static let minSets = 2
    public static let maxSets = 3
    public static let minReps = 8
    public static let midSetMaxReps = 12
    public static let maxReps = 15
    public static let targetRIRMin = 2
    public static let targetRIRMax = 3
    public static let targetRIRLabel = "2-3 RIR"
    public static let sourceNote = "ACSM 2026 & ACE beginner bodyweight guidance (2-3 sets, 8-15 reps, 2-3 RIR)"

    public init() {}

    public func apply(
        feedback rating: WorkoutFeedbackRating,
        on day: LocalDay,
        to state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        let currentSets = min(max(state.sets, Self.minSets), Self.maxSets)
        let currentReps = min(max(state.reps, Self.minReps), Self.maxReps)

        switch rating {
        case .pain:
            return ProgressionState(
                sets: currentSets,
                reps: currentReps,
                isPausedForPain: true,
                painHoldSinceDay: state.painHoldSinceDay ?? day,
                isPausedForTooHard: state.isPausedForTooHard,
                tooHardHoldSinceDay: state.tooHardHoldSinceDay,
                pendingSuggestion: nil,
                updatedAt: updatedAt
            )

        case .tooEasy:
            if state.isPausedForPain || state.isPausedForTooHard {
                return ProgressionState(
                    sets: currentSets,
                    reps: currentReps,
                    isPausedForPain: state.isPausedForPain,
                    painHoldSinceDay: state.painHoldSinceDay,
                    isPausedForTooHard: state.isPausedForTooHard,
                    tooHardHoldSinceDay: state.tooHardHoldSinceDay,
                    pendingSuggestion: nil,
                    updatedAt: updatedAt
                )
            }
            let nextSets: Int
            let nextReps: Int
            if currentSets == 2 {
                if currentReps < Self.midSetMaxReps {
                    nextSets = 2
                    nextReps = currentReps + 1
                } else {
                    nextSets = 3
                    nextReps = Self.minReps
                }
            } else {
                if currentReps < Self.maxReps {
                    nextSets = 3
                    nextReps = currentReps + 1
                } else {
                    nextSets = 3
                    nextReps = Self.maxReps
                }
            }
            let suggestion: ProgressionSuggestion? =
                (nextSets != currentSets || nextReps != currentReps)
                ? ProgressionSuggestion(sets: nextSets, reps: nextReps)
                : nil
            return ProgressionState(
                sets: currentSets,
                reps: currentReps,
                isPausedForPain: false,
                painHoldSinceDay: nil,
                isPausedForTooHard: false,
                tooHardHoldSinceDay: nil,
                pendingSuggestion: suggestion,
                updatedAt: updatedAt
            )

        case .justRight:
            return ProgressionState(
                sets: currentSets,
                reps: currentReps,
                isPausedForPain: state.isPausedForPain,
                painHoldSinceDay: state.painHoldSinceDay,
                isPausedForTooHard: state.isPausedForTooHard,
                tooHardHoldSinceDay: state.tooHardHoldSinceDay,
                pendingSuggestion: nil,
                updatedAt: updatedAt
            )

        case .tooHard:
            if currentReps > Self.minReps {
                return ProgressionState(
                    sets: currentSets,
                    reps: currentReps - 1,
                    isPausedForPain: state.isPausedForPain,
                    painHoldSinceDay: state.painHoldSinceDay,
                    isPausedForTooHard: state.isPausedForTooHard,
                    tooHardHoldSinceDay: state.tooHardHoldSinceDay,
                    pendingSuggestion: nil,
                    updatedAt: updatedAt
                )
            } else if currentSets == 3 && currentReps == Self.minReps {
                return ProgressionState(
                    sets: 2,
                    reps: Self.minReps,
                    isPausedForPain: state.isPausedForPain,
                    painHoldSinceDay: state.painHoldSinceDay,
                    isPausedForTooHard: state.isPausedForTooHard,
                    tooHardHoldSinceDay: state.tooHardHoldSinceDay,
                    pendingSuggestion: nil,
                    updatedAt: updatedAt
                )
            } else {
                return ProgressionState(
                    sets: Self.minSets,
                    reps: Self.minReps,
                    isPausedForPain: state.isPausedForPain,
                    painHoldSinceDay: state.painHoldSinceDay,
                    isPausedForTooHard: true,
                    tooHardHoldSinceDay: state.tooHardHoldSinceDay ?? day,
                    pendingSuggestion: nil,
                    updatedAt: updatedAt
                )
            }
        }
    }

    public func acceptSuggestion(
        from state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        guard !state.isPausedForPain, !state.isPausedForTooHard, let suggestion = state.pendingSuggestion else {
            return state
        }
        return ProgressionState(
            sets: min(max(suggestion.sets, Self.minSets), Self.maxSets),
            reps: min(max(suggestion.reps, Self.minReps), Self.maxReps),
            isPausedForPain: false,
            painHoldSinceDay: nil,
            isPausedForTooHard: false,
            tooHardHoldSinceDay: nil,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }

    public func dismissSuggestion(
        from state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        ProgressionState(
            sets: min(max(state.sets, Self.minSets), Self.maxSets),
            reps: min(max(state.reps, Self.minReps), Self.maxReps),
            isPausedForPain: state.isPausedForPain,
            painHoldSinceDay: state.painHoldSinceDay,
            isPausedForTooHard: state.isPausedForTooHard,
            tooHardHoldSinceDay: state.tooHardHoldSinceDay,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }

    public func setManualPrescription(
        sets: Int,
        reps: Int,
        on state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        guard !state.isPausedForPain, !state.isPausedForTooHard else {
            return state
        }
        return ProgressionState(
            sets: min(max(sets, Self.minSets), Self.maxSets),
            reps: min(max(reps, Self.minReps), Self.maxReps),
            isPausedForPain: false,
            painHoldSinceDay: nil,
            isPausedForTooHard: false,
            tooHardHoldSinceDay: nil,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }

    public func clearPainHold(
        from state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        let currentSets = min(max(state.sets, Self.minSets), Self.maxSets)
        let currentReps = min(max(state.reps, Self.minReps), Self.maxReps)
        return ProgressionState(
            sets: currentSets,
            reps: currentReps,
            isPausedForPain: false,
            painHoldSinceDay: nil,
            isPausedForTooHard: state.isPausedForTooHard,
            tooHardHoldSinceDay: state.tooHardHoldSinceDay,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }

    public func clearTooHardHold(
        from state: ProgressionState,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        let currentSets = min(max(state.sets, Self.minSets), Self.maxSets)
        let currentReps = min(max(state.reps, Self.minReps), Self.maxReps)
        return ProgressionState(
            sets: currentSets,
            reps: currentReps,
            isPausedForPain: state.isPausedForPain,
            painHoldSinceDay: state.painHoldSinceDay,
            isPausedForTooHard: false,
            tooHardHoldSinceDay: nil,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }

    public func buildWorkoutPlan(
        for day: LocalDay,
        exercises: [ExerciseItem],
        state: ProgressionState
    ) -> WorkoutPlan? {
        guard !exercises.isEmpty else {
            return nil
        }
        let sets = min(max(state.sets, Self.minSets), Self.maxSets)
        let reps = min(max(state.reps, Self.minReps), Self.maxReps)
        let prescribed = exercises.map { exercise in
            PrescribedExercise(
                exercise: exercise,
                sets: sets,
                reps: reps,
                targetRIRMin: Self.targetRIRMin,
                targetRIRMax: Self.targetRIRMax
            )
        }
        return WorkoutPlan(
            day: day,
            exercises: prescribed,
            targetRIRLabel: Self.targetRIRLabel,
            sourceNote: Self.sourceNote
        )
    }
}
