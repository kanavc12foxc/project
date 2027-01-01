import FitnessAI
import FitnessContracts
import Foundation
import Testing

@Suite("FitnessAI Tests")
struct FitnessAITests {
    private func makeInput(
        action: RecommendationAction = .walk,
        matchedRule: MatchedRule = .singleRecentWorkout,
        workedOutYesterday: Bool = true,
        workedOutTwoDaysAgo: Bool = false,
        todaySteps: Int? = 4200,
        sevenDayAverageSteps: Int? = 5000,
        sevenDaySampleCount: Int = 7,
        comparison: StepComparison = .belowAverage(deltaSteps: -800, percentDiff: -16),
        allowedNumbers: Set<Int> = [4200, 5000, 800, 16, 7]
    ) -> ReasonInput {
        ReasonInput(
            day: LocalDay(year: 2026, month: 12, day: 29),
            action: action,
            matchedRule: matchedRule,
            workedOutYesterday: workedOutYesterday,
            workedOutTwoDaysAgo: workedOutTwoDaysAgo,
            stepSummary: StepSummary(
                todaySteps: todaySteps,
                todayDistanceMeters: nil,
                sevenDayAverageSteps: sevenDayAverageSteps,
                sevenDaySampleCount: sevenDaySampleCount,
                comparison: comparison
            ),
            allowedNumbers: allowedNumbers
        )
    }

    @Test("DeterministicReasonGenerator returns safetyStatic for safetyHold")
    func deterministicSafetyHold() async {
        let generator = DeterministicReasonGenerator()
        let input = makeInput(action: .rest, matchedRule: .safetyHold)
        let output = await generator.generateReason(for: input)
        #expect(output.source == .safetyStatic)
        #expect(output.oneLineReason == DeterministicReasonGenerator.safetyStaticMessage)
        #expect(output.oneLineReason.count <= 140)
    }

    @Test("DeterministicReasonGenerator states missing data and partial samples plainly")
    func deterministicMissingAndPartialData() async {
        let generator = DeterministicReasonGenerator()

        let missingToday = makeInput(
            action: .rest,
            matchedRule: .twoConsecutiveWorkoutDays,
            todaySteps: nil,
            comparison: .missingToday
        )
        let out1 = await generator.generateReason(for: missingToday)
        #expect(out1.source == .deterministicFallback)
        #expect(out1.oneLineReason.contains("unavailable"))
        #expect(out1.oneLineReason.count <= 140)

        let missingAvg = makeInput(
            action: .workout,
            matchedRule: .noRecentWorkout,
            todaySteps: 3000,
            sevenDayAverageSteps: nil,
            sevenDaySampleCount: 0,
            comparison: .missingAverage
        )
        let out2 = await generator.generateReason(for: missingAvg)
        #expect(out2.source == .deterministicFallback)
        #expect(out2.oneLineReason.contains("3000"))
        #expect(out2.oneLineReason.contains("unavailable"))
        #expect(out2.oneLineReason.count <= 140)

        let partialSamples = makeInput(
            action: .walk,
            matchedRule: .singleRecentWorkout,
            todaySteps: 4200,
            sevenDayAverageSteps: 5000,
            sevenDaySampleCount: 5,
            comparison: .belowAverage(deltaSteps: -800, percentDiff: -16)
        )
        let out3 = await generator.generateReason(for: partialSamples)
        #expect(out3.source == .deterministicFallback)
        #expect(out3.oneLineReason.contains("5/7 days"))
        #expect(out3.oneLineReason.count <= 140)
    }
}
