import Foundation
import FitnessContracts

public struct GeneratedPlanResult: Sendable, Equatable {
    public let plan: WorkoutPlan?
    public let usedTemplateFallback: Bool
    public let isPausedForMovementLimit: Bool
    public let notice: String?

    public init(
        plan: WorkoutPlan?,
        usedTemplateFallback: Bool,
        isPausedForMovementLimit: Bool,
        notice: String? = nil
    ) {
        self.plan = plan
        self.usedTemplateFallback = usedTemplateFallback
        self.isPausedForMovementLimit = isPausedForMovementLimit
        self.notice = notice
    }
}

/// Offline plan generator that asks Apple's on-device Foundation Models to choose
/// exercise IDs ONLY from an already-filtered eligible list, validates every ID,
/// and falls back to a deterministic template on any unavailability or failure.
public struct OnDevicePlanGenerator: Sendable {
    private let client: any OnDeviceTextGenerating

    public init(client: any OnDeviceTextGenerating = AppleFoundationModelsClient()) {
        self.client = client
    }

    public func generatePlan(
        day: LocalDay,
        eligibleExercises: [ExerciseItem],
        profile: UserProfile,
        progression: ProgressionState
    ) async -> GeneratedPlanResult {
        if profile.movementLimits.contains(.otherOrUnsure) {
            return GeneratedPlanResult(
                plan: nil,
                usedTemplateFallback: false,
                isPausedForMovementLimit: true,
                notice: "Talk to a qualified healthcare or exercise professional before starting a workout plan."
            )
        }

        let targetCount = Self.targetExerciseCount(minutesPerSession: profile.minutesPerSession)
        guard !eligibleExercises.isEmpty else {
            return GeneratedPlanResult(
                plan: nil,
                usedTemplateFallback: true,
                isPausedForMovementLimit: false,
                notice: "No exercises in the offline library match all of your current limits."
            )
        }

        let byId = Dictionary(uniqueKeysWithValues: eligibleExercises.map { ($0.id, $0) })

        if client.isAvailable, !Task.isCancelled {
            let prompt = Self.buildPrompt(
                eligible: eligibleExercises,
                focus: profile.workoutFocus ?? .fullBodyStrength,
                targetCount: targetCount
            )
            if let raw = try? await client.generateAdvice(instructions: Self.instructions, prompt: prompt),
               let selected = Self.validateExerciseIDs(raw, allowed: byId, targetCount: targetCount) {
                let prescribed = selected.map {
                    PrescribedExercise(exercise: $0, sets: progression.sets, reps: progression.reps)
                }
                return GeneratedPlanResult(
                    plan: WorkoutPlan(
                        day: day,
                        exercises: prescribed,
                        sourceNote: "Built on-device from your offline exercise library."
                    ),
                    usedTemplateFallback: false,
                    isPausedForMovementLimit: false
                )
            }
        }

        let fallbackExercises = Self.templateSelection(
            from: eligibleExercises,
            focus: profile.workoutFocus ?? .fullBodyStrength,
            limit: targetCount
        )
        let prescribed = fallbackExercises.map {
            PrescribedExercise(exercise: $0, sets: progression.sets, reps: progression.reps)
        }
        return GeneratedPlanResult(
            plan: WorkoutPlan(
                day: day,
                exercises: prescribed,
                sourceNote: "Standard offline template used."
            ),
            usedTemplateFallback: true,
            isPausedForMovementLimit: false,
            notice: "Built a standard offline template from your profile."
        )
    }

    public static func targetExerciseCount(minutesPerSession: Int?) -> Int {
        WorkoutPlanSelector.targetExerciseCount(minutesPerSession: minutesPerSession)
    }

    /// Parses comma/newline separated exercise IDs and keeps only unique IDs present in `allowed`.
    /// Returns nil if fewer than 1 valid ID (or fewer than half the target when enough exist).
    public static func validateExerciseIDs(
        _ rawOutput: String,
        allowed: [String: ExerciseItem],
        targetCount: Int
    ) -> [ExerciseItem]? {
        let tokens = rawOutput
            .components(separatedBy: CharacterSet(charactersIn: ",\n; \t"))
            .map { $0.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines)) }
            .filter { !$0.isEmpty }

        var seen = Set<String>()
        var result: [ExerciseItem] = []
        for token in tokens {
            guard !seen.contains(token), let item = allowed[token] else { continue }
            seen.insert(token)
            result.append(item)
            if result.count == targetCount { break }
        }
        let minRequired = min(allowed.count, max(1, targetCount / 2))
        return result.count >= minRequired ? result : nil
    }

    public static func templateSelection(
        from eligible: [ExerciseItem],
        focus: WorkoutFocus,
        limit: Int
    ) -> [ExerciseItem] {
        WorkoutPlanSelector.selectExercises(from: eligible, focus: focus, limit: limit)
    }

    private static let instructions = """
        You are choosing a safe workout session strictly from the provided exercise IDs.
        Reply ONLY with a comma-separated list of exact IDs from the list.
        Do not invent IDs, explanations, sets, reps, or medical advice.
        """

    private static func buildPrompt(
        eligible: [ExerciseItem],
        focus: WorkoutFocus,
        targetCount: Int
    ) -> String {
        let catalog = eligible
            .map { "\($0.id) (\($0.category.rawValue), \($0.equipment.rawValue))" }
            .joined(separator: "\n")
        return """
        focus=\(focus.rawValue)
        count=\(targetCount)
        eligible:
        \(catalog)
        """
    }
}
