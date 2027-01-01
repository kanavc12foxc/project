import Foundation
import Testing
@testable import FitnessData
import FitnessContracts

private final class InMemoryMilestone2Store: LocalStore, Milestone2Store, @unchecked Sendable {
    var workouts: [WorkoutEntry] = []
    var checkIns: [LocalDay: DailyCheckIn] = [:]
    var weighIns: [WeighInEntry] = []
    var profile: UserProfile?
    var goals: UserGoals = .default()
    var feedback: [WorkoutFeedback] = []
    var progressionState: ProgressionState = .initial()
    var templateHistory: TemplateHistory = TemplateHistory()
    var schemaMetadata: SchemaMetadata?
    private(set) var saveTemplateHistoryCallCount = 0

    func loadWorkouts() throws -> [WorkoutEntry] { workouts }
    func saveWorkout(_ entry: WorkoutEntry) throws { workouts.append(entry) }
    func deleteWorkout(id: UUID) throws { workouts.removeAll { $0.id == id } }

    func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn? { checkIns[day] }
    func saveCheckIn(_ checkIn: DailyCheckIn) throws { checkIns[checkIn.day] = checkIn }
    func clearCheckIn(for day: LocalDay) throws { checkIns.removeValue(forKey: day) }

    func loadWeighIns() throws -> [WeighInEntry] { weighIns }
    func saveWeighIn(_ entry: WeighInEntry) throws { weighIns.append(entry) }
    func deleteWeighIn(id: UUID) throws { weighIns.removeAll { $0.id == id } }

    func loadProfile() throws -> UserProfile? { profile }
    func saveProfile(_ profile: UserProfile) throws { self.profile = profile }
    func loadGoals() throws -> UserGoals { goals }
    func saveGoals(_ goals: UserGoals) throws { self.goals = goals }
    func loadFeedback() throws -> [WorkoutFeedback] { feedback }
    func saveFeedback(_ feedback: WorkoutFeedback) throws { self.feedback.append(feedback) }
    func loadProgressionState() throws -> ProgressionState { progressionState }
    func saveProgressionState(_ state: ProgressionState) throws { self.progressionState = state }
    func loadTemplateHistory() throws -> TemplateHistory { templateHistory }
    func saveTemplateHistory(_ history: TemplateHistory) throws {
        saveTemplateHistoryCallCount += 1
        self.templateHistory = history
    }
    func loadSchemaMetadata() throws -> SchemaMetadata? { schemaMetadata }
    func saveSchemaMetadata(_ metadata: SchemaMetadata) throws { self.schemaMetadata = metadata }
}

private struct StubReasonGenerator: ReasonGenerating {
    func generateReason(for input: ReasonInput) async -> ReasonOutput {
        ReasonOutput(oneLineReason: "Stub reason for \(input.matchedRule.rawValue).", source: .deterministicFallback)
    }
}

private struct StubTemplateGenerator: TemplateReasonGenerating {
    func selectReason(for input: ReasonInput, history: TemplateHistory) -> (output: ReasonOutput, updatedHistory: TemplateHistory) {
        var updated = history
        var ids = updated.recentIdsBySituation[input.matchedRule.rawValue] ?? []
        ids.append("tpl_\(input.matchedRule.rawValue)_\(ids.count + 1)")
        updated.recentIdsBySituation[input.matchedRule.rawValue] = ids
        let output = ReasonOutput(
            oneLineReason: "Template reason for \(input.matchedRule.rawValue) (\(input.weeklyWorkoutsCompleted)/\(input.weeklyWorkoutTarget)).",
            source: .template
        )
        return (output: output, updatedHistory: updated)
    }
}

private struct EmptyExerciseLibrary: ExerciseLibraryProviding {
    let allExercises: [ExerciseItem] = []
    func eligibleExercises(excluding limits: Set<MovementLimit>) -> [ExerciseItem] { [] }
}

private struct StaticActivitySource: ActivityDataSource {
    let sourceKind: ActivitySourceKind = .fake
    let snapshot: ActivitySnapshot

    func requestAuthorizationIfNeeded() async {}
    func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot { snapshot }
}

@Suite("ExerciseLibraryAndRulesTests")
struct ExerciseLibraryAndRulesTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 1 // Deliberately Sunday-first US default to verify Mon-Sun logic ignores firstWeekday
        return cal
    }()

    // 2026-12-30 is Wednesday; Mon=2026-12-28, Sun=2027-01-03
    private let wednesday = LocalDay(year: 2026, month: 12, day: 30)

    private func makeSnapshot(day: LocalDay, todaySteps: Int? = 5500, avgSteps: Int? = 5000) -> ActivitySnapshot {
        let prev = (-7 ... -1).map { offset in
            DailyActivity(
                day: day.adding(days: offset, calendar: calendar),
                steps: avgSteps,
                distanceMeters: avgSteps.map { Double($0) * 0.75 }
            )
        }
        return ActivitySnapshot(
            today: DailyActivity(day: day, steps: todaySteps, distanceMeters: todaySteps.map { Double($0) * 0.75 }),
            previousSevenDays: prev,
            sourceKind: .fake
        )
    }

    private func makeProfile(limits: Set<MovementLimit> = []) -> UserProfile {
        UserProfile(
            age: 34,
            weightKg: 78.5,
            experienceLevel: .new,
            equipment: .homeNoEquipment,
            movementLimits: limits,
            gender: .preferNotToSay
        )
    }

    // MARK: - ExerciseLibrary

    @Test("ExerciseLibrary contains verified ACE exercises across all types and equipment with timer flags")
    func exerciseLibraryExactCatalogAndExclusions() {
        let library = ExerciseLibrary()
        let all = library.allExercises
        #expect(all.count == 39)

        for category in ExerciseCategory.allCases {
            let count = all.filter { $0.category == category }.count
            #expect(count >= 6, "Expected at least 6 exercises for category \(category.rawValue)")
        }

        for equipment in EquipmentItem.allCases {
            let count = all.filter { $0.equipment == equipment }.count
            #expect(count >= 4, "Expected at least 4 exercises for equipment \(equipment.rawValue)")
        }

        for exercise in all where exercise.category == .stretching || exercise.category == .yoga {
            #expect(exercise.usesTimer == true)
            #expect((exercise.defaultDurationSeconds ?? 0) >= 15)
        }

        let noneEligible = library.eligibleExercises(excluding: [.knee, .lowerBack, .shoulder], availableEquipment: [.none])
        #expect(Set(noneEligible.map(\.id)) == ["gluteBridge", "standingCalfRaisesWall"])

        let dbEligible = library.eligibleExercises(excluding: [.knee], availableEquipment: [.dumbbells])
        #expect(Set(dbEligible.map(\.id)) == ["dumbbellRow", "dumbbellOverheadPress", "dumbbellBicepsCurl"])

        for exercise in all {
            #expect(!exercise.shortCue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!exercise.steps.isEmpty)
            #expect(!exercise.safetyNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if exercise.excludedBy.isEmpty {
                #expect(exercise.exclusionReason == nil)
            } else {
                #expect(exercise.exclusionReason != nil)
            }
            if exercise.id == "sidePlankModified" || exercise.category == .stretching || exercise.category == .yoga {
                #expect(exercise.usesTimer == true)
            } else {
                #expect(exercise.usesTimer == false)
            }
        }

        // Test all 2^4 = 16 MovementLimit combinations
        let allLimits: [MovementLimit] = [.knee, .lowerBack, .shoulder, .otherOrUnsure]
        for mask in 0..<(1 << allLimits.count) {
            var subset: Set<MovementLimit> = []
            for bit in 0..<allLimits.count where (mask & (1 << bit)) != 0 {
                subset.insert(allLimits[bit])
            }
            let eligible = library.eligibleExercises(excluding: subset)
            if subset.contains(.otherOrUnsure) {
                #expect(eligible.isEmpty)
            } else {
                #expect(!eligible.isEmpty) // gluteBridge & standingCalfRaisesWall always remain
                for ex in eligible {
                    #expect(ex.excludedBy.isDisjoint(with: subset))
                }
            }
        }
    }

    // MARK: - ProgressionEngine

    @Test("ProgressionEngine: suggestion confirm/dismiss, manual pick, tooHard 3x8->2x8->pause, pain hold")
    func progressionEngineTransitions() {
        let engine = ProgressionEngine()
        var state = ProgressionState.initial()
        #expect(state.sets == 2)
        #expect(state.reps == 8)
        #expect(state.isPausedForPain == false)
        #expect(state.isPausedForTooHard == false)

        // tooEasy suggests 2x9 without auto-incrementing until user confirms
        state = engine.apply(feedback: .tooEasy, on: wednesday, to: state)
        #expect(state.sets == 2 && state.reps == 8)
        #expect(state.pendingSuggestion == ProgressionSuggestion(sets: 2, reps: 9))
        state = engine.dismissSuggestion(from: state)
        #expect(state.sets == 2 && state.reps == 8 && state.pendingSuggestion == nil)

        // Confirm progression up to 3x8 and 3x15
        for expectedReps in 9...12 {
            state = engine.apply(feedback: .tooEasy, on: wednesday, to: state)
            #expect(state.pendingSuggestion == ProgressionSuggestion(sets: 2, reps: expectedReps))
            state = engine.acceptSuggestion(from: state)
            #expect(state.sets == 2 && state.reps == expectedReps && state.pendingSuggestion == nil)
        }
        state = engine.apply(feedback: .tooEasy, on: wednesday, to: state)
        #expect(state.pendingSuggestion == ProgressionSuggestion(sets: 3, reps: 8))
        state = engine.acceptSuggestion(from: state)
        #expect(state.sets == 3 && state.reps == 8)

        // Manual pick allowed when unpaused
        state = engine.setManualPrescription(sets: 3, reps: 15, on: state)
        #expect(state.sets == 3 && state.reps == 15)

        // Upper cap 3x15 produces no further suggestion
        state = engine.apply(feedback: .tooEasy, on: wednesday, to: state)
        #expect(state.sets == 3 && state.reps == 15 && state.pendingSuggestion == nil)

        // justRight holds at 3x15
        state = engine.apply(feedback: .justRight, on: wednesday, to: state)
        #expect(state.sets == 3 && state.reps == 15)

        // pain holds current sets/reps, pauses progression, and blocks manual pick
        let painDay = wednesday
        state = engine.apply(feedback: .pain, on: painDay, to: state)
        #expect(state.sets == 3 && state.reps == 15)
        #expect(state.isPausedForPain == true)
        #expect(state.painHoldSinceDay == painDay)
        let blockedManual = engine.setManualPrescription(sets: 2, reps: 8, on: state)
        #expect(blockedManual == state)

        // tooEasy while paused for pain does not suggest or advance
        state = engine.apply(feedback: .tooEasy, on: wednesday.adding(days: 1, calendar: calendar), to: state)
        #expect(state.sets == 3 && state.reps == 15 && state.isPausedForPain && state.pendingSuggestion == nil)

        // Explicit pain clear resumes without auto-increment
        state = engine.clearPainHold(from: state)
        #expect(state.sets == 3 && state.reps == 15)
        #expect(state.isPausedForPain == false)
        #expect(state.painHoldSinceDay == nil)

        // tooHard step-down: 3x15 -> 3x8 -> 2x8 -> paused at 2x8
        for expectedReps in stride(from: 14, through: 8, by: -1) {
            state = engine.apply(feedback: .tooHard, on: wednesday, to: state)
            #expect(state.sets == 3 && state.reps == expectedReps && !state.isPausedForTooHard)
        }
        state = engine.apply(feedback: .tooHard, on: wednesday, to: state)
        #expect(state.sets == 2 && state.reps == 8 && !state.isPausedForTooHard)

        state = engine.apply(feedback: .tooHard, on: wednesday, to: state)
        #expect(state.sets == 2 && state.reps == 8 && state.isPausedForTooHard == true)
        #expect(state.tooHardHoldSinceDay == wednesday)

        // Manual pick cannot override tooHard pause
        #expect(engine.setManualPrescription(sets: 2, reps: 10, on: state) == state)
        state = engine.clearTooHardHold(from: state)
        #expect(!state.isPausedForTooHard && state.sets == 2 && state.reps == 8)

        // buildWorkoutPlan
        let library = ExerciseLibrary()
        let plan = engine.buildWorkoutPlan(for: wednesday, exercises: library.allExercises, state: state)
        #expect(plan?.day == wednesday)
        #expect(plan?.targetRIRLabel == "2-3 RIR")
        #expect(plan?.exercises.count == 39)
        #expect(plan?.exercises.first?.sets == 2)
        #expect(plan?.exercises.first?.reps == 8)
        #expect(plan?.exercises.first(where: { $0.id == "sidePlankModified" })?.holdSeconds == 15)
        #expect(engine.buildWorkoutPlan(for: wednesday, exercises: [], state: state) == nil)
    }

    @Test("Workout logged today prevents a second workout today")
    func workoutLoggedTodayPreventsSecondWorkout() {
        let engine = RuleEngine(calendar: calendar)
        let library = ExerciseLibrary()
        let snapshot = makeSnapshot(day: wednesday)

        let eval = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: [WorkoutEntry(day: wednesday, kind: .strength, durationMinutes: 30)],
            activity: snapshot,
            profile: makeProfile(),
            goals: UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 7000),
            progressionState: .initial(),
            eligibleExercises: library.allExercises
        )
        #expect(eval.action == .rest)
        #expect(eval.rule == .workedOutToday)
        #expect(!eval.shouldBuildWorkoutPlan)
    }

    // MARK: - RuleEngine 9 Priority Rules & Mon-Sun Week

    @Test("RuleEngine evaluates all 9 M2 priority rules in exact order")
    func ruleEngineAllNinePriorities() {
        let engine = RuleEngine(calendar: calendar)
        let library = ExerciseLibrary()
        let allExercises = library.allExercises
        let snapshot = makeSnapshot(day: wednesday)

        let yesterday = wednesday.adding(days: -1, calendar: calendar)   // Tue 2026-12-29
        let twoDaysAgo = wednesday.adding(days: -2, calendar: calendar)  // Mon 2026-12-28
        let twoWorkoutsConsecutive = [
            WorkoutEntry(day: yesterday, kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: twoDaysAgo, kind: .cardio, durationMinutes: 30)
        ]

        // Priority 1: painOrUnwell check-in today overrides pain feedback, otherOrUnsure, and workouts
        let p1 = engine.evaluate(
            today: wednesday,
            checkIn: DailyCheckIn(day: wednesday, status: .painOrUnwell),
            workouts: twoWorkoutsConsecutive,
            activity: snapshot,
            profile: makeProfile(limits: [.otherOrUnsure]),
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            progressionState: ProgressionState(sets: 2, reps: 8, isPausedForPain: true, painHoldSinceDay: yesterday, updatedAt: Date()),
            eligibleExercises: []
        )
        #expect(p1.action == .rest && p1.rule == .safetyHold && !p1.shouldBuildWorkoutPlan)

        // Priority 2: painFeedbackHold overrides otherOrUnsure and workouts
        let p2 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: twoWorkoutsConsecutive,
            activity: snapshot,
            profile: makeProfile(limits: [.otherOrUnsure]),
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            progressionState: ProgressionState(sets: 2, reps: 8, isPausedForPain: true, painHoldSinceDay: yesterday, updatedAt: Date()),
            eligibleExercises: []
        )
        #expect(p2.action == .rest && p2.rule == .painFeedbackHold && !p2.shouldBuildWorkoutPlan)

        // Priority 3: otherOrUnsure movementLimitHold overrides twoConsecutiveWorkoutDays and weeklyTargetMet
        let p3 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: twoWorkoutsConsecutive,
            activity: snapshot,
            profile: makeProfile(limits: [.otherOrUnsure]),
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            progressionState: .initial(),
            eligibleExercises: []
        )
        #expect(p3.action == .rest && p3.rule == .movementLimitHold && !p3.shouldBuildWorkoutPlan)

        // Priority 4: twoConsecutiveWorkoutDays overrides weeklyTargetMet
        let p4 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: twoWorkoutsConsecutive,
            activity: snapshot,
            profile: makeProfile(),
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 7000),
            progressionState: .initial(),
            eligibleExercises: allExercises
        )
        #expect(p4.action == .rest && p4.rule == .twoConsecutiveWorkoutDays && !p4.shouldBuildWorkoutPlan)

        // Priority 5: weeklyTargetMet (on Friday after Mon & Wed workouts -> 2 distinct days, not workedOutToday, not 2 consecutive)
        let friday = wednesday.adding(days: 2, calendar: calendar)
        let mondayAndWednesday = [
            WorkoutEntry(day: twoDaysAgo, kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: wednesday, kind: .strength, durationMinutes: 30)
        ]
        let p5 = engine.evaluate(
            today: friday,
            checkIn: nil,
            workouts: mondayAndWednesday,
            activity: makeSnapshot(day: friday),
            profile: makeProfile(),
            goals: UserGoals(weeklyWorkoutTarget: 2, dailyStepGoal: 8000),
            progressionState: .initial(),
            eligibleExercises: allExercises
        )
        #expect(p5.action == .walk && p5.rule == .weeklyTargetMet && !p5.shouldBuildWorkoutPlan)
        #expect(p5.weeklyWorkoutsCompleted == 2)
        #expect(p5.allowedNumbers.contains(2))
        #expect(p5.allowedNumbers.contains(8000))

        // Priority 6: noRecentWorkout with profile == nil -> .workout without plan
        let p6 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: [],
            activity: snapshot,
            profile: nil,
            goals: .default(),
            progressionState: .initial(),
            eligibleExercises: []
        )
        #expect(p6.action == .workout && p6.rule == .noRecentWorkout && !p6.isProfileComplete && !p6.shouldBuildWorkoutPlan)

        // Priority 7: noRecentWorkout + complete profile + empty eligible exercises -> .rest (.noEligibleExercises)
        let p7 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: [],
            activity: snapshot,
            profile: makeProfile(limits: [.knee, .lowerBack, .shoulder]),
            goals: .default(),
            progressionState: .initial(),
            eligibleExercises: []
        )
        #expect(p7.action == .rest && p7.rule == .noEligibleExercises && !p7.shouldBuildWorkoutPlan)

        // Priority 8: noRecentWorkout + complete profile + eligible exercises -> .workout with plan
        let p8 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: [],
            activity: snapshot,
            profile: makeProfile(),
            goals: UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 7500),
            progressionState: .initial(),
            eligibleExercises: allExercises
        )
        #expect(p8.action == .workout && p8.rule == .noRecentWorkout && p8.isProfileComplete && p8.shouldBuildWorkoutPlan)
        #expect(p8.allowedNumbers.contains(0))
        #expect(p8.allowedNumbers.contains(3))
        #expect(p8.allowedNumbers.contains(7500))

        // Priority 9: singleRecentWorkout -> .walk
        let p9 = engine.evaluate(
            today: wednesday,
            checkIn: nil,
            workouts: [WorkoutEntry(day: yesterday, kind: .strength, durationMinutes: 30)],
            activity: snapshot,
            profile: makeProfile(),
            goals: UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 7000),
            progressionState: .initial(),
            eligibleExercises: allExercises
        )
        #expect(p9.action == .walk && p9.rule == .singleRecentWorkout && !p9.shouldBuildWorkoutPlan)
        #expect(p9.weeklyWorkoutsCompleted == 1)
    }

    @Test("RuleEngine Mon-Sun week boundaries count distinct days and ignore prior week")
    func monSunWeekBoundaries() {
        let engine = RuleEngine(calendar: calendar)
        // 2026-12-27 is Sunday; 2026-12-28 is Monday; 2027-01-03 is Sunday
        let prevSunday = LocalDay(year: 2026, month: 12, day: 27)
        let monday = LocalDay(year: 2026, month: 12, day: 28)
        let nextSunday = LocalDay(year: 2027, month: 1, day: 3)

        #expect(engine.monSunWeekRange(containing: prevSunday) == LocalDay(year: 2026, month: 12, day: 21)...prevSunday)
        #expect(engine.monSunWeekRange(containing: monday) == monday...nextSunday)
        #expect(engine.monSunWeekRange(containing: nextSunday) == monday...nextSunday)

        let workouts = [
            WorkoutEntry(day: prevSunday, kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: monday, kind: .strength, durationMinutes: 25),
            WorkoutEntry(day: monday, kind: .cardio, durationMinutes: 15), // same day -> still 1
            WorkoutEntry(day: wednesday, kind: .strength, durationMinutes: 35)
        ]

        #expect(engine.distinctWorkoutDaysInWeek(workouts: workouts, containing: monday) == 2)
        #expect(engine.distinctWorkoutDaysInWeek(workouts: workouts, containing: nextSunday) == 2)
        #expect(engine.distinctWorkoutDaysInWeek(workouts: workouts, containing: prevSunday) == 1)
    }

    // MARK: - DailyTipService M2 Flow

    @Test("DailyTipService builds workoutPlan only when complete profile + eligible + workout, and persists template history only for non-holds")
    func dailyTipServiceMilestone2Flow() async throws {
        let store = InMemoryMilestone2Store()
        let activitySource = StaticActivitySource(snapshot: makeSnapshot(day: wednesday, todaySteps: 7200, avgSteps: 6000))
        let service = DailyTipService(
            store: store,
            activitySource: activitySource,
            ruleEngine: RuleEngine(calendar: calendar),
            reasonGenerator: StubReasonGenerator(),
            templateGenerator: StubTemplateGenerator(),
            calendar: calendar
        )

        // Missing profile -> .workout with nil plan, persists non-hold template history
        let missingProfileTip = try await service.loadDailyTip(for: wednesday)
        #expect(missingProfileTip.action == .workout)
        #expect(missingProfileTip.matchedRule == .noRecentWorkout)
        #expect(missingProfileTip.isProfileComplete == false)
        #expect(missingProfileTip.workoutPlan == nil)
        #expect(missingProfileTip.reason.source == .template)
        #expect(store.saveTemplateHistoryCallCount == 1)

        // Complete profile with knee limit -> .workout with 4 filtered exercises
        store.profile = makeProfile(limits: [.knee])
        store.goals = UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: 8000)
        store.progressionState = ProgressionState(sets: 2, reps: 10, isPausedForPain: false, painHoldSinceDay: nil, updatedAt: Date())

        let workoutTip = try await service.loadDailyTip(for: wednesday)
        #expect(workoutTip.action == .workout)
        #expect(workoutTip.isProfileComplete == true)
        #expect(workoutTip.workoutPlan?.exercises.count == 5)
        #expect(workoutTip.workoutPlan?.exercises.allSatisfy { !$0.exercise.excludedBy.contains(.knee) } == true)
        #expect(workoutTip.workoutPlan?.exercises.allSatisfy { $0.sets == 2 && $0.reps == 10 } == true)
        #expect(workoutTip.dailyStepGoal == 8000)
        #expect(workoutTip.weeklyWorkoutTarget == 3)
        #expect(store.saveTemplateHistoryCallCount == 2)

        // Hold: movementLimitHold (.otherOrUnsure) -> nil plan, safetyMessage set, template history NOT persisted
        store.profile = makeProfile(limits: [.otherOrUnsure])
        let limitHoldTip = try await service.loadDailyTip(for: wednesday)
        #expect(limitHoldTip.action == .rest)
        #expect(limitHoldTip.matchedRule == .movementLimitHold)
        #expect(limitHoldTip.workoutPlan == nil)
        #expect(limitHoldTip.safetyMessage == DailyTipService.movementLimitHoldMessage)
        #expect(store.saveTemplateHistoryCallCount == 2)

        // Hold: painFeedbackHold -> nil plan, safetyMessage set, template history NOT persisted
        store.profile = makeProfile(limits: [])
        store.progressionState = ProgressionState(sets: 2, reps: 10, isPausedForPain: true, painHoldSinceDay: wednesday, updatedAt: Date())
        let painHoldTip = try await service.loadDailyTip(for: wednesday)
        #expect(painHoldTip.action == .rest)
        #expect(painHoldTip.matchedRule == .painFeedbackHold)
        #expect(painHoldTip.isProgressionPausedForPain == true)
        #expect(painHoldTip.workoutPlan == nil)
        #expect(painHoldTip.safetyMessage == DailyTipService.painFeedbackHoldMessage)
        #expect(store.saveTemplateHistoryCallCount == 2)

        // Hold: noEligibleExercises -> nil plan, safetyMessage set, template history NOT persisted
        let emptyLibService = DailyTipService(
            store: store,
            activitySource: activitySource,
            ruleEngine: RuleEngine(calendar: calendar),
            reasonGenerator: StubReasonGenerator(),
            templateGenerator: StubTemplateGenerator(),
            exerciseLibrary: EmptyExerciseLibrary(),
            calendar: calendar
        )
        store.progressionState = ProgressionState(sets: 2, reps: 10, isPausedForPain: false, painHoldSinceDay: nil, updatedAt: Date())
        let emptyTip = try await emptyLibService.loadDailyTip(for: wednesday)
        #expect(emptyTip.action == .rest)
        #expect(emptyTip.matchedRule == .noEligibleExercises)
        #expect(emptyTip.workoutPlan == nil)
        #expect(emptyTip.safetyMessage == DailyTipService.noEligibleExercisesMessage)
        #expect(store.saveTemplateHistoryCallCount == 2)
    }
}
