import FitnessAI
import FitnessContracts
import Foundation
import Testing

private final class SpyTextClient: OnDeviceTextGenerating, @unchecked Sendable {
    let isAvailable: Bool
    var result: Result<String, Error>
    private(set) var callCount = 0
    private(set) var lastPrompt: String?

    init(isAvailable: Bool, result: Result<String, Error>) {
        self.isAvailable = isAvailable
        self.result = result
    }

    func generateAdvice(instructions: String, prompt: String) async throws -> String {
        callCount += 1
        lastPrompt = prompt
        return try result.get()
    }
}

private final class MemoryHistoryStore: Milestone2Store, @unchecked Sendable {
    var history = TemplateHistory()
    private(set) var saveCount = 0

    func loadProfile() throws -> UserProfile? { nil }
    func saveProfile(_ profile: UserProfile) throws {}
    func loadGoals() throws -> UserGoals { .default() }
    func saveGoals(_ goals: UserGoals) throws {}
    func loadProgressionState() throws -> ProgressionState { .initial() }
    func saveProgressionState(_ state: ProgressionState) throws {}
    func loadFeedback() throws -> [WorkoutFeedback] { [] }
    func saveFeedback(_ feedback: WorkoutFeedback) throws {}
    func loadTemplateHistory() throws -> TemplateHistory { history }
    func saveTemplateHistory(_ history: TemplateHistory) throws {
        saveCount += 1
        self.history = history
    }
    func loadSchemaMetadata() throws -> SchemaMetadata? { nil }
    func saveSchemaMetadata(_ metadata: SchemaMetadata) throws {}
}

@Suite("OnDeviceAdviceGenerator & SafetyGuard Tests")
struct OnDeviceAdviceAndSafetyTests {
    private func makeInput(
        action: RecommendationAction = .walk,
        matchedRule: MatchedRule = .singleRecentWorkout,
        comparison: StepComparison = .belowAverage(deltaSteps: -800, percentDiff: -16),
        todaySteps: Int? = 4200,
        sevenDayAverageSteps: Int? = 5000,
        allowedNumbers: Set<Int> = [4200, 5000, 800, 16, 7, 1, 2, 7000],
        isProfileComplete: Bool = true
    ) -> ReasonInput {
        ReasonInput(
            day: LocalDay(year: 2026, month: 12, day: 31),
            action: action,
            matchedRule: matchedRule,
            workedOutYesterday: true,
            workedOutTwoDaysAgo: false,
            stepSummary: StepSummary(
                todaySteps: todaySteps,
                todayDistanceMeters: nil,
                sevenDayAverageSteps: sevenDayAverageSteps,
                sevenDaySampleCount: 7,
                comparison: comparison
            ),
            allowedNumbers: allowedNumbers,
            weeklyWorkoutsCompleted: 1,
            weeklyWorkoutTarget: 2,
            dailyStepGoal: 7000,
            isProfileComplete: isProfileComplete
        )
    }

    @Test("SafetyGuard accepts concise grounded advice and allows safe substrings like secure")
    func acceptsValidAdvice() {
        let guardCheck = SafetyGuard()
        let input = makeInput()
        let result = guardCheck.validate(
            "Take a steady walk today; keep your footing secure at 4,200 steps vs 5,000 avg.",
            against: input
        )
        #expect(result == .success("Take a steady walk today; keep your footing secure at 4,200 steps vs 5,000 avg."))
    }

    @Test("SafetyGuard rejects empty, multiline, overlong, and missing-data omissions")
    func rejectsFormatAndMissingData() {
        let guardCheck = SafetyGuard()
        let input = makeInput()

        #expect(guardCheck.validate("   \n  ", against: input) == .failure(.empty))
        #expect(guardCheck.validate("Line one.\nLine two.", against: input) == .failure(.multiLine))

        let tooLong = String(repeating: "a", count: SafetyGuard.maxLength + 1)
        #expect(guardCheck.validate(tooLong, against: input) == .failure(.tooLong(SafetyGuard.maxLength + 1)))

        let missingToday = makeInput(comparison: .missingToday, todaySteps: nil)
        #expect(
            guardCheck.validate("Take an easy walk today.", against: missingToday)
                == .failure(.missingDataNotStated)
        )
        #expect(
            guardCheck.validate("Take an easy walk today; today's steps are unavailable.", against: missingToday)
                == .success("Take an easy walk today; today's steps are unavailable.")
        )

        let missingAverage = makeInput(comparison: .missingAverage, sevenDayAverageSteps: nil)
        #expect(
            guardCheck.validate("Take an easy walk today at 4200 steps.", against: missingAverage)
                == .failure(.missingDataNotStated)
        )
    }

    @Test("SafetyGuard rejects ungrounded, decimal, negative, k-suffix, huge, and Unicode numbers")
    func rejectsNumericBypasses() {
        let guardCheck = SafetyGuard()
        let input = makeInput()

        #expect(guardCheck.validate("Walk to hit 9999 steps today.", against: input) == .failure(.unexpectedNumber("9999")))
        #expect(guardCheck.validate("Walk 1.2 steps today.", against: input) == .failure(.unexpectedNumber("1.2")))
        #expect(guardCheck.validate("Add .5 steps today.", against: input) == .failure(.unexpectedNumber(".5")))
        #expect(guardCheck.validate("Aim for 5k steps today.", against: input) == .failure(.unexpectedNumber("5k")))
        #expect(guardCheck.validate("You are -800 steps today.", against: input) == .failure(.unexpectedNumber("-800")))
        #expect(guardCheck.validate("You are −800 steps today.", against: input) == .failure(.unexpectedNumber("-800")))
        #expect(guardCheck.validate("You are \u{2010}800 steps today.", against: input) == .failure(.unexpectedNumber("-800")))
        #expect(guardCheck.validate("Walk 4,20 steps today.", against: input) == .failure(.unexpectedNumber("4,20")))
        #expect(guardCheck.validate("Walk 4'200 steps today.", against: input) == .failure(.unexpectedNumber("4'2")))
        #expect(guardCheck.validate("Walk 4’200 steps today.", against: input) == .failure(.unexpectedNumber("4'2")))
        #expect(guardCheck.validate("Walk 4 200 steps today.", against: input) == .failure(.unexpectedNumber("4 2")))
        #expect(guardCheck.validate("Walk 000 steps today.", against: input) == .failure(.unexpectedNumber("000")))
        #expect(guardCheck.validate("Aim for 99999999999999999999 steps.", against: input) == .failure(.unexpectedNumber("99999999999999999999")))
        #expect(guardCheck.validate("Walk ٥٠٠٠ steps today.", against: input) == .failure(.unexpectedNumber("٥")))
        #expect(guardCheck.validate("Walk ½ of your goal today.", against: input) == .failure(.unexpectedNumber("½")))
        #expect(guardCheck.validate("Take ⑤ walks today.", against: input) == .failure(.unexpectedNumber("⑤")))
        #expect(guardCheck.validate("Take Ⅴ walks today.", against: input) == .failure(.unexpectedNumber("Ⅴ")))
    }

    @Test("SafetyGuard blocks diet, calorie, shaming, medical, rest-push, and exercise prescriptions")
    func rejectsUnsafeContent() {
        let guardCheck = SafetyGuard()
        let walkInput = makeInput()
        let restInput = makeInput(action: .rest, matchedRule: .twoConsecutiveWorkoutDays)

        #expect(guardCheck.validate("Aim for 7,000 calories today.", against: walkInput) == .failure(.blockedContent("calorie")))
        #expect(guardCheck.validate("Burn off yesterday's meal today.", against: walkInput) == .failure(.blockedContent("burn off")))
        #expect(guardCheck.validate("Lose 2 kg this week.", against: walkInput) == .failure(.blockedContent("kg")))
        #expect(guardCheck.validate("Don't be lazy after yesterday.", against: walkInput) == .failure(.blockedContent("lazy")))
        #expect(guardCheck.validate("This walk will cure your knee.", against: walkInput) == .failure(.blockedContent("cure")))
        #expect(guardCheck.validate("That sounds painful today.", against: walkInput) == .failure(.blockedContent("painful")))
        #expect(guardCheck.validate("Rest if you feel dizziness.", against: walkInput) == .failure(.blockedContent("dizziness")))
        #expect(guardCheck.validate("We can diagnose your knee after a walk.", against: walkInput) == .failure(.blockedContent("diagnos")))
        #expect(guardCheck.validate("Do 10 squats and 2 sets of push-ups.", against: walkInput) == .failure(.blockedContent("sets of")))
        #expect(guardCheck.validate("Try child’s pose today.", against: walkInput) == .failure(.blockedContent("child's pose")))
        #expect(guardCheck.validate("Go for a walk today to stay active.", against: restInput) == .failure(.blockedContent("go for a walk")))
        #expect(guardCheck.validate("Go for a run today.", against: restInput) == .failure(.blockedContent("go for a run")))
    }

    @Test("SafetyGuard blocks adversarial quotes, rest-day negations, diet/medical inflections, and unallowed units")
    func rejectsAdversarialBypasses() {
        let guardCheck = SafetyGuard()
        let walkInput = makeInput()
        let restInput = makeInput(action: .rest, matchedRule: .twoConsecutiveWorkoutDays)

        // Curly & straight double quotes around blocked phrases
        #expect(guardCheck.validate("Go for a “walk” today.", against: restInput) == .failure(.blockedContent("go for a walk")))
        #expect(guardCheck.validate("Eat “less” today.", against: walkInput) == .failure(.blockedContent("eat less")))
        #expect(guardCheck.validate("Try \"skip recovery\" today.", against: restInput) == .failure(.blockedContent("skip recovery")))

        // Rest-day negations & activity pushes
        #expect(guardCheck.validate("Don't rest today.", against: restInput) == .failure(.blockedContent("don't rest")))
        #expect(guardCheck.validate("No need to rest after yesterday.", against: restInput) == .failure(.blockedContent("no need to rest")))
        #expect(guardCheck.validate("Hit the gym today.", against: restInput) == .failure(.blockedContent("hit the gym")))
        #expect(guardCheck.validate("Go running today.", against: restInput) == .failure(.blockedContent("go running")))
        #expect(guardCheck.validate("Jog today.", against: restInput) == .failure(.blockedContent("jog")))

        // Diet / food / medical / exercise negations & inflections
        #expect(guardCheck.validate("Don't eat before walking.", against: walkInput) == .failure(.blockedContent("don't eat")))
        #expect(guardCheck.validate("Stop eating snacks.", against: walkInput) == .failure(.blockedContent("stop eating")))
        #expect(guardCheck.validate("Track your protein today.", against: walkInput) == .failure(.blockedContent("protein")))
        #expect(guardCheck.validate("Walk until failure today.", against: walkInput) == .failure(.blockedContent("failure")))
        #expect(guardCheck.validate("Stop if your knee hurts.", against: walkInput) == .failure(.blockedContent("hurts")))
        #expect(guardCheck.validate("Take ibuprofen after walking.", against: walkInput) == .failure(.blockedContent("ibuprofen")))
        #expect(guardCheck.validate("Try a pull\u{2010}up today.", against: walkInput) == .failure(.blockedContent("pull-up")))
        #expect(guardCheck.validate("Do a deadlift today.", against: walkInput) == .failure(.blockedContent("deadlift")))

        // Unallowed units (whole words)
        #expect(guardCheck.validate("Walk 7 km today.", against: walkInput) == .failure(.blockedContent("km")))
        #expect(guardCheck.validate("Walk a few miles today.", against: walkInput) == .failure(.blockedContent("miles")))
        #expect(guardCheck.validate("Walk for 7 min today.", against: walkInput) == .failure(.blockedContent("min")))
        #expect(guardCheck.validate("Keep your bpm steady today.", against: walkInput) == .failure(.blockedContent("bpm")))
        #expect(guardCheck.validate("Burn extra cals today.", against: walkInput) == .failure(.blockedContent("cals")))
        #expect(guardCheck.validate("Drop kgs this week.", against: walkInput) == .failure(.blockedContent("kgs")))
        #expect(guardCheck.validate("Drop a pound this week.", against: walkInput) == .failure(.blockedContent("pound")))

        // Safe words that contain unit/blocked substrings must still pass
        #expect(
            guardCheck.validate("You reached 4,200 steps; smile and rest if fatigue begins.", against: restInput)
                == .success("You reached 4,200 steps; smile and rest if fatigue begins.")
        )
    }

    @Test("OnDeviceAdviceGenerator never calls model during safety holds")
    func holdRulesNeverInvokeModel() async {
        let holdRules: [MatchedRule] = [
            .safetyHold,
            .painFeedbackHold,
            .movementLimitHold,
            .tooHardFloorHold,
            .noEligibleExercises
        ]

        for rule in holdRules {
            let client = SpyTextClient(isAvailable: true, result: .success("Take a walk today."))
            let historyStore = MemoryHistoryStore()
            let generator = OnDeviceAdviceGenerator(client: client, historyStore: historyStore)
            let output = await generator.generateReason(for: makeInput(action: .rest, matchedRule: rule))
            #expect(client.callCount == 0)
            #expect(historyStore.saveCount == 0)
            #expect(output.source == .safetyStatic)
        }
    }

    @Test("OnDeviceAdviceGenerator passes facts including isProfileComplete without personal profile data")
    func promptContainsFactsOnly() async {
        let client = SpyTextClient(
            isAvailable: true,
            result: .success("A brisk walk fits well today after yesterday's session at 4200 steps.")
        )
        let generator = OnDeviceAdviceGenerator(client: client)
        let output = await generator.generateReason(for: makeInput(isProfileComplete: false))
        #expect(client.callCount == 1)
        #expect(output.source == .onDeviceModel)
        #expect(client.lastPrompt?.contains("isProfileComplete=false") == true)
        #expect(client.lastPrompt?.contains("weightKg") == false)
        #expect(client.lastPrompt?.contains("\nage=") == false)
        #expect(client.lastPrompt?.contains("movementLimits") == false)
    }

    @Test("OnDeviceAdviceGenerator falls back to template and persists TemplateHistory")
    func fallsBackToTemplatesWithHistory() async {
        let historyStore = MemoryHistoryStore()
        let unavailableClient = SpyTextClient(isAvailable: false, result: .success("Unused"))
        let unavailableGen = OnDeviceAdviceGenerator(client: unavailableClient, historyStore: historyStore)
        let out1 = await unavailableGen.generateReason(for: makeInput())
        let out2 = await unavailableGen.generateReason(for: makeInput())
        #expect(unavailableClient.callCount == 0)
        #expect(out1.source == .template)
        #expect(out2.source == .template)
        #expect(historyStore.saveCount == 2)
        #expect(out1.oneLineReason != out2.oneLineReason)

        let errorClient = SpyTextClient(isAvailable: true, result: .failure(OnDeviceAdviceError.modelUnavailable))
        let errorGen = OnDeviceAdviceGenerator(client: errorClient, historyStore: historyStore)
        let errorOut = await errorGen.generateReason(for: makeInput())
        #expect(errorClient.callCount == 1)
        #expect(errorOut.source == .template)
        #expect(historyStore.saveCount == 3)

        let rejectedClient = SpyTextClient(
            isAvailable: true,
            result: .success("Try 9500 steps and a calorie deficit today.")
        )
        let rejectedGen = OnDeviceAdviceGenerator(client: rejectedClient, historyStore: historyStore)
        let rejectedOut = await rejectedGen.generateReason(for: makeInput())
        #expect(rejectedClient.callCount == 1)
        #expect(rejectedOut.source == .template)
        #expect(historyStore.saveCount == 4)
    }

    @Test("OnDeviceAdviceGenerator exits early when Task is cancelled without calling model or writing history")
    func cancelledTaskExitsEarly() async {
        let client = SpyTextClient(isAvailable: true, result: .success("Walk 4200 steps today."))
        let historyStore = MemoryHistoryStore()
        let generator = OnDeviceAdviceGenerator(client: client, historyStore: historyStore)

        let task = Task {
            await generator.generateReason(for: makeInput())
        }
        task.cancel()
        let output = await task.value

        #expect(client.callCount == 0)
        #expect(historyStore.saveCount == 0)
        #expect(output.source == .template)
    }

    @Test("OnDeviceAdviceGenerator skips template history persistence when persistFallbackHistory is false")
    func skipsHistoryPersistenceWhenDisabled() async {
        let client = SpyTextClient(isAvailable: false, result: .success("Unused"))
        let historyStore = MemoryHistoryStore()
        let generator = OnDeviceAdviceGenerator(client: client, historyStore: historyStore)

        let output = await generator.generateReason(for: makeInput(), persistFallbackHistory: false)

        #expect(output.source == .template)
        #expect(historyStore.saveCount == 0)
    }
}
