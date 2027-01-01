import FitnessContracts
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Abstraction over Apple's on-device Foundation Models runtime so tests can
/// simulate availability, model outputs, errors, and safety rejections.
public protocol OnDeviceTextGenerating: Sendable {
    var isAvailable: Bool { get }
    func generateAdvice(instructions: String, prompt: String) async throws -> String
}

public enum OnDeviceAdviceError: Error, Sendable {
    case modelUnavailable
}

/// Uses Apple's on-device `SystemLanguageModel` strictly on device.
/// Never calls Private Cloud Compute or any external provider.
public struct AppleFoundationModelsClient: OnDeviceTextGenerating, Sendable {
    public init() {}

    public var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return SystemLanguageModel.default.availability == .available
        }
        #endif
        return false
    }

    public func generateAdvice(instructions: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            guard SystemLanguageModel.default.availability == .available else {
                throw OnDeviceAdviceError.modelUnavailable
            }
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            return response.content
        }
        #endif
        throw OnDeviceAdviceError.modelUnavailable
    }
}

/// Generates short one-line advice from computed `ReasonInput` facts using
/// Apple's on-device model when available, guarded by `SafetyGuard`, with
/// automatic fallback to `TemplateReasonGenerator`.
public struct OnDeviceAdviceGenerator: ReasonGenerating, Sendable {
    private let client: any OnDeviceTextGenerating
    private let fallback: any TemplateReasonGenerating
    private let safetyGuard: SafetyGuard
    private let historyStore: (any Milestone2Store)?

    public init(
        client: any OnDeviceTextGenerating = AppleFoundationModelsClient(),
        fallback: any TemplateReasonGenerating = TemplateReasonGenerator(),
        safetyGuard: SafetyGuard = SafetyGuard(),
        historyStore: (any Milestone2Store)? = nil
    ) {
        self.client = client
        self.fallback = fallback
        self.safetyGuard = safetyGuard
        self.historyStore = historyStore
    }

    public func generateReason(for input: ReasonInput) async -> ReasonOutput {
        await generateReason(for: input, persistFallbackHistory: true)
    }

    public func generateReason(
        for input: ReasonInput,
        persistFallbackHistory: Bool
    ) async -> ReasonOutput {
        // Safety holds never invoke the language model.
        if Self.isHoldRule(input.matchedRule) {
            return fallback.selectReason(for: input, history: TemplateHistory()).output
        }

        if Task.isCancelled {
            return fallback.selectReason(for: input, history: TemplateHistory()).output
        }

        if client.isAvailable {
            let instructions = Self.instructions
            let prompt = Self.buildPrompt(from: input)
            if let raw = try? await client.generateAdvice(instructions: instructions, prompt: prompt) {
                if Task.isCancelled {
                    return fallback.selectReason(for: input, history: TemplateHistory()).output
                }
                if case .success(let validated) = safetyGuard.validate(raw, against: input) {
                    return ReasonOutput(oneLineReason: validated, source: .onDeviceModel)
                }
            }
            if Task.isCancelled {
                return fallback.selectReason(for: input, history: TemplateHistory()).output
            }
        }

        return templateFallback(for: input, persistHistory: persistFallbackHistory)
    }

    private func templateFallback(for input: ReasonInput, persistHistory: Bool) -> ReasonOutput {
        let history = persistHistory
            ? ((try? historyStore?.loadTemplateHistory()) ?? TemplateHistory())
            : TemplateHistory()
        let selection = fallback.selectReason(for: input, history: history)
        if persistHistory, !Task.isCancelled, !Self.isHoldRule(input.matchedRule), let historyStore {
            try? historyStore.saveTemplateHistory(selection.updatedHistory)
        }
        return selection.output
    }

    private static func isHoldRule(_ rule: MatchedRule) -> Bool {
        switch rule {
        case .safetyHold, .painFeedbackHold, .movementLimitHold, .tooHardFloorHold, .noEligibleExercises:
            return true
        case .twoConsecutiveWorkoutDays, .workedOutToday, .weeklyTargetMet, .noRecentWorkout, .singleRecentWorkout:
            return false
        }
    }

    static let instructions = """
        Write one short, encouraging fitness sentence (under 140 characters) explaining today's computed recommendation.
        Use ONLY the numbers and facts provided in the prompt.
        If action is rest, never suggest walking or working out.
        If isProfileComplete is false, remind the user to finish their profile.
        Never choose or name specific exercises, sets, reps, or equipment.
        Never give medical, diet, food, or calorie-intake advice.
        State missing step data plainly if unavailable.
        """

    static func buildPrompt(from input: ReasonInput) -> String {
        let stepFact: String
        switch input.stepSummary.comparison {
        case .missingToday:
            stepFact = "todaySteps=unavailable"
        case .missingAverage:
            let today = input.stepSummary.todaySteps ?? 0
            stepFact = "todaySteps=\(today), sevenDayAverage=unavailable"
        case .nearAverage:
            let today = input.stepSummary.todaySteps ?? 0
            let avg = input.stepSummary.sevenDayAverageSteps ?? 0
            stepFact = "todaySteps=\(today), sevenDayAverage=\(avg), comparison=nearAverage, sampleDays=\(input.stepSummary.sevenDaySampleCount)"
        case .belowAverage(let delta, _):
            let today = input.stepSummary.todaySteps ?? 0
            let avg = input.stepSummary.sevenDayAverageSteps ?? 0
            stepFact = "todaySteps=\(today), sevenDayAverage=\(avg), comparison=belowAverageBy(\(abs(delta))), sampleDays=\(input.stepSummary.sevenDaySampleCount)"
        case .aboveAverage(let delta, _):
            let today = input.stepSummary.todaySteps ?? 0
            let avg = input.stepSummary.sevenDayAverageSteps ?? 0
            stepFact = "todaySteps=\(today), sevenDayAverage=\(avg), comparison=aboveAverageBy(\(delta)), sampleDays=\(input.stepSummary.sevenDaySampleCount)"
        }

        let allowed = input.allowedNumbers.sorted().map(String.init).joined(separator: ", ")

        return """
        action=\(input.action.rawValue)
        rule=\(input.matchedRule.rawValue)
        isProfileComplete=\(input.isProfileComplete)
        workedOutYesterday=\(input.workedOutYesterday)
        workedOutTwoDaysAgo=\(input.workedOutTwoDaysAgo)
        weeklyWorkoutsCompleted=\(input.weeklyWorkoutsCompleted)
        weeklyWorkoutTarget=\(input.weeklyWorkoutTarget)
        dailyStepGoal=\(input.dailyStepGoal)
        \(stepFact)
        allowedNumbers=[\(allowed)]
        """
    }
}
