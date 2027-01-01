import XCTest
@testable import FitnessAI
import FitnessContracts

private struct StubPlanClient: OnDeviceTextGenerating {
    let isAvailable: Bool
    let reply: String

    func generateAdvice(instructions: String, prompt: String) async throws -> String {
        reply
    }
}

final class OnDevicePlanGeneratorTests: XCTestCase {
    private let sampleExercises: [ExerciseItem] = [
        ExerciseItem(
            id: "bodyweightSquat",
            name: "Bodyweight Squat",
            sourceURL: URL(string: "https://example.com/squat")!,
            category: .strength,
            equipment: .none,
            shortCue: "Sit hips back",
            excludedBy: [.knee],
            exclusionReason: nil
        ),
        ExerciseItem(
            id: "gluteBridge",
            name: "Glute Bridge",
            sourceURL: URL(string: "https://example.com/bridge")!,
            category: .strength,
            equipment: .none,
            shortCue: "Lift hips",
            excludedBy: [],
            exclusionReason: nil
        ),
        ExerciseItem(
            id: "bentKneePushUp",
            name: "Bent-Knee Push-Up",
            sourceURL: URL(string: "https://example.com/pushup")!,
            category: .strength,
            equipment: .none,
            shortCue: "Lower chest",
            excludedBy: [],
            exclusionReason: nil
        )
    ]

    func testOtherOrUnsurePausesPlan() async {
        let profile = UserProfile(
            age: 30,
            weightKg: 70,
            movementLimits: [.otherOrUnsure],
            workoutFocus: .fullBodyStrength,
            minutesPerSession: 20
        )
        let generator = OnDevicePlanGenerator(client: StubPlanClient(isAvailable: true, reply: "gluteBridge"))
        let result = await generator.generatePlan(
            day: LocalDay(year: 2027, month: 1, day: 1),
            eligibleExercises: sampleExercises,
            profile: profile,
            progression: .initial()
        )
        XCTAssertTrue(result.isPausedForMovementLimit)
        XCTAssertNil(result.plan)
    }

    func testInvalidModelIDsTriggerTemplateFallback() async {
        let profile = UserProfile(
            age: 30,
            weightKg: 70,
            workoutFocus: .fullBodyStrength,
            minutesPerSession: 20
        )
        let generator = OnDevicePlanGenerator(client: StubPlanClient(isAvailable: true, reply: "inventedMove, barbellSnatch"))
        let result = await generator.generatePlan(
            day: LocalDay(year: 2027, month: 1, day: 1),
            eligibleExercises: sampleExercises,
            profile: profile,
            progression: .initial()
        )
        XCTAssertTrue(result.usedTemplateFallback)
        XCTAssertNotNil(result.plan)
        XCTAssertFalse(result.plan?.exercises.isEmpty ?? true)
    }

    func testValidModelIDsAreAccepted() async {
        let profile = UserProfile(
            age: 30,
            weightKg: 70,
            workoutFocus: .fullBodyStrength,
            minutesPerSession: 15
        )
        let generator = OnDevicePlanGenerator(client: StubPlanClient(isAvailable: true, reply: "gluteBridge, bentKneePushUp, gluteBridge, fakeId"))
        let result = await generator.generatePlan(
            day: LocalDay(year: 2027, month: 1, day: 1),
            eligibleExercises: sampleExercises,
            profile: profile,
            progression: .initial()
        )
        XCTAssertFalse(result.usedTemplateFallback)
        XCTAssertEqual(result.plan?.exercises.map(\.id), ["gluteBridge", "bentKneePushUp"])
    }
}
