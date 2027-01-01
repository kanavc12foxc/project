import XCTest
@testable import FitnessData
import FitnessContracts

final class GuidedWorkoutCooldownTests: XCTestCase {
    func testGuidedWorkoutBlocksAnotherWorkoutFor24Hours() {
        let engine = RuleEngine()
        let today = LocalDay(year: 2027, month: 1, day: 10)
        let threeDaysAgo = today.adding(days: -3)
        let profile = UserProfile(age: 30, weightKg: 70)
        let goals = UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 7000)
        let activity = ActivitySnapshot(
            today: DailyActivity(day: today, steps: 5000, distanceMeters: 3500),
            previousSevenDays: [],
            sourceKind: .fake
        )
        let squat = ExerciseItem(
            id: "bodyweightSquat",
            name: "Bodyweight Squat",
            sourceURL: URL(string: "https://example.com/squat")!,
            shortCue: "Sit back",
            excludedBy: [],
            exclusionReason: nil
        )
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let within24h = WorkoutEntry(
            day: threeDaysAgo,
            kind: .strength,
            durationMinutes: 20,
            otherNote: "Guided plan",
            createdAt: now.addingTimeInterval(-23 * 3600)
        )
        let after24h = WorkoutEntry(
            day: threeDaysAgo,
            kind: .strength,
            durationMinutes: 20,
            otherNote: "Guided plan",
            createdAt: now.addingTimeInterval(-25 * 3600)
        )

        let blocked = engine.evaluate(
            today: today,
            checkIn: nil,
            workouts: [within24h],
            activity: activity,
            profile: profile,
            goals: goals,
            progressionState: .initial(),
            eligibleExercises: [squat],
            now: now
        )
        XCTAssertEqual(blocked.action, .rest)
        XCTAssertFalse(blocked.shouldBuildWorkoutPlan)

        let allowed = engine.evaluate(
            today: today,
            checkIn: nil,
            workouts: [after24h],
            activity: activity,
            profile: profile,
            goals: goals,
            progressionState: .initial(),
            eligibleExercises: [squat],
            now: now
        )
        XCTAssertEqual(allowed.action, .workout)
        XCTAssertTrue(allowed.shouldBuildWorkoutPlan)
    }

    func testMobilityFocusAnd15MinLimit() {
        let library = ExerciseLibrary().allExercises
        let limit = WorkoutPlanSelector.targetExerciseCount(minutesPerSession: 15)
        let selected = WorkoutPlanSelector.selectExercises(from: library, focus: .mobilityAndStretch, limit: limit)
        XCTAssertEqual(selected.count, 3)
        XCTAssertTrue(selected.allSatisfy { $0.category == .stretching || $0.category == .yoga })
    }
}
