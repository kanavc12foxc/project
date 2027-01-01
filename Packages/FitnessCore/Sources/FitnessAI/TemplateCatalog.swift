import FitnessContracts
import Foundation

public enum TemplateSituation: String, Sendable, CaseIterable {
    case safetyHold
    case painFeedbackHold
    case movementLimitHold
    case tooHardFloorHold
    case noEligibleExercises
    case twoConsecutiveWorkoutDays
    case workedOutToday
    case weeklyTargetMet
    case noRecentWorkout
    case singleRecentWorkout
    case profileIncomplete

    public var isHold: Bool {
        switch self {
        case .safetyHold, .painFeedbackHold, .movementLimitHold, .tooHardFloorHold, .noEligibleExercises:
            return true
        case .twoConsecutiveWorkoutDays, .workedOutToday, .weeklyTargetMet, .noRecentWorkout, .singleRecentWorkout, .profileIncomplete:
            return false
        }
    }

    public static var actionableCases: [TemplateSituation] {
        allCases.filter { !$0.isHold }
    }

    public static var holdCases: [TemplateSituation] {
        allCases.filter(\.isHold)
    }
}

public enum StepComparisonKind: String, Sendable, CaseIterable {
    case missingToday
    case missingAverage
    case nearAverage
    case belowAverage
    case aboveAverage

    public init(comparison: StepComparison) {
        switch comparison {
        case .missingToday:
            self = .missingToday
        case .missingAverage:
            self = .missingAverage
        case .nearAverage:
            self = .nearAverage
        case .belowAverage:
            self = .belowAverage
        case .aboveAverage:
            self = .aboveAverage
        }
    }

    public var historyKey: String {
        "step_\(rawValue)"
    }
}

public struct RuleTemplateVariant: Sendable, Identifiable {
    public let id: String
    public let situation: TemplateSituation
    public let render: @Sendable (ReasonInput) -> String

    public init(
        id: String,
        situation: TemplateSituation,
        render: @escaping @Sendable (ReasonInput) -> String
    ) {
        self.id = id
        self.situation = situation
        self.render = render
    }
}

public struct StepTemplateVariant: Sendable, Identifiable {
    public let id: String
    public let comparisonKind: StepComparisonKind
    public let render: @Sendable (StepSummary) -> String

    public init(
        id: String,
        comparisonKind: StepComparisonKind,
        render: @escaping @Sendable (StepSummary) -> String
    ) {
        self.id = id
        self.comparisonKind = comparisonKind
        self.render = render
    }
}

public enum TemplateCatalog {
    public static let safetyHoldMessage =
        "You reported pain or feeling unwell. Rest today and talk to a healthcare professional before resuming activity."

    public static let painFeedbackHoldMessage =
        "Rest today after recent workout pain. Talk to a healthcare professional before resuming workouts."

    public static let movementLimitHoldMessage =
        "Your movement limits need guidance first. Rest today and ask a healthcare professional before starting a plan."

    public static let tooHardFloorHoldMessage =
        "Starter level felt too hard. Pause this exercise and ask a healthcare professional before continuing."

    public static let noEligibleExercisesMessage =
        "No beginner exercises match your movement limits. Rest today and talk to a healthcare professional first."

    public static func situation(for input: ReasonInput) -> TemplateSituation {
        switch input.matchedRule {
        case .safetyHold:
            return .safetyHold
        case .painFeedbackHold:
            return .painFeedbackHold
        case .movementLimitHold:
            return .movementLimitHold
        case .tooHardFloorHold:
            return .tooHardFloorHold
        case .noEligibleExercises:
            return .noEligibleExercises
        case .twoConsecutiveWorkoutDays:
            return .twoConsecutiveWorkoutDays
        case .workedOutToday:
            return .workedOutToday
        case .weeklyTargetMet:
            return .weeklyTargetMet
        case .noRecentWorkout:
            return input.isProfileComplete ? .noRecentWorkout : .profileIncomplete
        case .singleRecentWorkout:
            return .singleRecentWorkout
        }
    }

    public static func staticHoldMessage(for situation: TemplateSituation) -> String? {
        switch situation {
        case .safetyHold:
            return safetyHoldMessage
        case .painFeedbackHold:
            return painFeedbackHoldMessage
        case .movementLimitHold:
            return movementLimitHoldMessage
        case .tooHardFloorHold:
            return tooHardFloorHoldMessage
        case .noEligibleExercises:
            return noEligibleExercisesMessage
        case .twoConsecutiveWorkoutDays, .workedOutToday, .weeklyTargetMet, .noRecentWorkout, .singleRecentWorkout, .profileIncomplete:
            return nil
        }
    }

    public static func ruleVariants(for situation: TemplateSituation) -> [RuleTemplateVariant] {
        switch situation {
        case .safetyHold, .painFeedbackHold, .movementLimitHold, .tooHardFloorHold, .noEligibleExercises:
            return []
        case .twoConsecutiveWorkoutDays:
            return [
                RuleTemplateVariant(id: "tcw_1", situation: .twoConsecutiveWorkoutDays) { _ in
                    "Rest today after 2 workout days in a row."
                },
                RuleTemplateVariant(id: "tcw_2", situation: .twoConsecutiveWorkoutDays) { _ in
                    "Take a recovery day after 2 straight workout days."
                },
                RuleTemplateVariant(id: "tcw_3", situation: .twoConsecutiveWorkoutDays) { _ in
                    "Your body earned a rest day after 2 workout days."
                }
            ]
        case .workedOutToday:
            return [
                RuleTemplateVariant(id: "wot_1", situation: .workedOutToday) { _ in
                    "You already logged a workout today; rest now."
                },
                RuleTemplateVariant(id: "wot_2", situation: .workedOutToday) { _ in
                    "Today's workout is done; take time to recover."
                },
                RuleTemplateVariant(id: "wot_3", situation: .workedOutToday) { _ in
                    "One workout today is enough; rest the remainder of the day."
                }
            ]
        case .weeklyTargetMet:
            return [
                RuleTemplateVariant(id: "wtm_1", situation: .weeklyTargetMet) { input in
                    "Weekly target met (\(input.weeklyWorkoutsCompleted)/\(input.weeklyWorkoutTarget)); take an easy walk."
                },
                RuleTemplateVariant(id: "wtm_2", situation: .weeklyTargetMet) { input in
                    "You hit \(input.weeklyWorkoutsCompleted)/\(input.weeklyWorkoutTarget) workouts this week, so walk today."
                },
                RuleTemplateVariant(id: "wtm_3", situation: .weeklyTargetMet) { input in
                    "All \(input.weeklyWorkoutsCompleted)/\(input.weeklyWorkoutTarget) workouts done; walk toward your \(input.dailyStepGoal) step goal."
                }
            ]
        case .noRecentWorkout:
            return [
                RuleTemplateVariant(id: "nrw_1", situation: .noRecentWorkout) { _ in
                    "Workout today after 2 days without a workout."
                },
                RuleTemplateVariant(id: "nrw_2", situation: .noRecentWorkout) { _ in
                    "Time for a beginner workout after 2 rest days."
                },
                RuleTemplateVariant(id: "nrw_3", situation: .noRecentWorkout) { _ in
                    "You have 2 recent rest days, so a workout fits today."
                }
            ]
        case .singleRecentWorkout:
            return [
                RuleTemplateVariant(id: "srw_1", situation: .singleRecentWorkout) { _ in
                    "Take a walk today after 1 recent workout."
                },
                RuleTemplateVariant(id: "srw_2", situation: .singleRecentWorkout) { _ in
                    "Walk today for light recovery after 1 workout."
                },
                RuleTemplateVariant(id: "srw_3", situation: .singleRecentWorkout) { input in
                    "Aim for a walk toward your \(input.dailyStepGoal) step goal today."
                }
            ]
        case .profileIncomplete:
            return [
                RuleTemplateVariant(id: "pic_1", situation: .profileIncomplete) { _ in
                    "Workout day after 2 rest days; finish your profile for a plan."
                },
                RuleTemplateVariant(id: "pic_2", situation: .profileIncomplete) { _ in
                    "Ready to work out after 2 rest days; complete your profile first."
                },
                RuleTemplateVariant(id: "pic_3", situation: .profileIncomplete) { _ in
                    "Complete your profile to unlock exercises for today's workout."
                }
            ]
        }
    }

    public static func stepVariants(for kind: StepComparisonKind) -> [StepTemplateVariant] {
        switch kind {
        case .missingToday:
            return [
                StepTemplateVariant(id: "st_mt_1", comparisonKind: .missingToday) { _ in
                    "Today's steps are unavailable."
                },
                StepTemplateVariant(id: "st_mt_2", comparisonKind: .missingToday) { _ in
                    "Today's step count is missing."
                }
            ]
        case .missingAverage:
            return [
                StepTemplateVariant(id: "st_ma_1", comparisonKind: .missingAverage) { summary in
                    guard let today = summary.todaySteps else {
                        return "Today's steps are unavailable."
                    }
                    return "Today: \(today) steps; 7-day average unavailable."
                },
                StepTemplateVariant(id: "st_ma_2", comparisonKind: .missingAverage) { summary in
                    guard let today = summary.todaySteps else {
                        return "Today's step count is missing."
                    }
                    return "You have \(today) steps today; 7-day average missing."
                }
            ]
        case .nearAverage:
            return [
                StepTemplateVariant(id: "st_na_1", comparisonKind: .nearAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "Today: \(today) steps, near \(avg) (\(note))."
                },
                StepTemplateVariant(id: "st_na_2", comparisonKind: .nearAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "\(today) steps today, close to \(avg) (\(note))."
                }
            ]
        case .belowAverage:
            return [
                StepTemplateVariant(id: "st_ba_1", comparisonKind: .belowAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps,
                          case .belowAverage(let delta, _) = summary.comparison else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "Today: \(today) steps, \(abs(delta)) below \(avg) (\(note))."
                },
                StepTemplateVariant(id: "st_ba_2", comparisonKind: .belowAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps,
                          case .belowAverage(let delta, _) = summary.comparison else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "\(today) steps today, \(abs(delta)) under \(avg) (\(note))."
                }
            ]
        case .aboveAverage:
            return [
                StepTemplateVariant(id: "st_aa_1", comparisonKind: .aboveAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps,
                          case .aboveAverage(let delta, _) = summary.comparison else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "Today: \(today) steps, \(abs(delta)) above \(avg) (\(note))."
                },
                StepTemplateVariant(id: "st_aa_2", comparisonKind: .aboveAverage) { summary in
                    guard let today = summary.todaySteps,
                          let avg = summary.sevenDayAverageSteps,
                          case .aboveAverage(let delta, _) = summary.comparison else {
                        return "Step average data is unavailable."
                    }
                    let note = sampleNote(for: summary.sevenDaySampleCount)
                    return "\(today) steps today, \(abs(delta)) over \(avg) (\(note))."
                }
            ]
        }
    }

    public static func compose(ruleClause: String, stepClause: String) -> String {
        let trimmedRule = ruleClause.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStep = stepClause.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedRule.isEmpty { return trimmedStep }
        if trimmedStep.isEmpty { return trimmedRule }
        return "\(trimmedRule) \(trimmedStep)"
    }

    private static func sampleNote(for sampleCount: Int) -> String {
        let clamped = max(0, min(sampleCount, 7))
        return clamped < 7 ? "\(clamped)/7 days" : "7-day avg"
    }
}
