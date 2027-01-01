import FitnessContracts
import Foundation

public struct DeterministicReasonGenerator: ReasonGenerating, Sendable {
    public static let safetyStaticMessage =
        "You reported pain or feeling unwell. Rest today and talk to a healthcare professional before resuming activity."

    public init() {}

    public func generateReason(for input: ReasonInput) async -> ReasonOutput {
        makeReason(for: input)
    }

    public func makeReason(for input: ReasonInput) -> ReasonOutput {
        if input.matchedRule == .safetyHold {
            return ReasonOutput(
                oneLineReason: Self.safetyStaticMessage,
                source: .safetyStatic
            )
        }

        let rulePhrase: String
        switch input.matchedRule {
        case .safetyHold, .painFeedbackHold:
            rulePhrase = Self.safetyStaticMessage
        case .movementLimitHold, .tooHardFloorHold, .noEligibleExercises:
            rulePhrase = "Ask a healthcare professional before exercising."
        case .twoConsecutiveWorkoutDays:
            rulePhrase = "Rest after 2 workout days."
        case .workedOutToday:
            rulePhrase = "You already logged a workout today."
        case .weeklyTargetMet:
            rulePhrase = "Weekly workout target met."
        case .noRecentWorkout:
            rulePhrase = "Workout after 2 rest days."
        case .singleRecentWorkout:
            rulePhrase = "Walk after 1 recent workout."
        }

        let stepPhrase = formatStepPhrase(input.stepSummary)
        let combined = "\(rulePhrase) \(stepPhrase)"
        let finalLine = combined.count <= 140 ? combined : String(combined.prefix(140))

        return ReasonOutput(
            oneLineReason: finalLine,
            source: .deterministicFallback
        )
    }

    private func formatStepPhrase(_ summary: StepSummary) -> String {
        switch summary.comparison {
        case .missingToday:
            return "Today's steps are unavailable."
        case .missingAverage:
            guard let today = summary.todaySteps else {
                return "Today's steps are unavailable."
            }
            return "Today: \(today) steps; 7-day average unavailable."
        case .nearAverage:
            let today = summary.todaySteps ?? 0
            let avg = summary.sevenDayAverageSteps ?? 0
            let sampleNote = summary.sevenDaySampleCount < 7
                ? "\(summary.sevenDaySampleCount)/7 days"
                : "7d avg"
            return "Today: \(today) steps, near \(avg) (\(sampleNote))."
        case .belowAverage(let delta, _):
            let today = summary.todaySteps ?? 0
            let avg = summary.sevenDayAverageSteps ?? 0
            let sampleNote = summary.sevenDaySampleCount < 7
                ? "\(summary.sevenDaySampleCount)/7 days"
                : "7d avg"
            return "Today: \(today) steps, \(abs(delta)) below \(avg) (\(sampleNote))."
        case .aboveAverage(let delta, _):
            let today = summary.todaySteps ?? 0
            let avg = summary.sevenDayAverageSteps ?? 0
            let sampleNote = summary.sevenDaySampleCount < 7
                ? "\(summary.sevenDaySampleCount)/7 days"
                : "7d avg"
            return "Today: \(today) steps, \(delta) above \(avg) (\(sampleNote))."
        }
    }
}
