import Foundation
import Testing
@testable import FitnessData
import FitnessContracts

@Suite("MigrationAndProfileTests")
struct MigrationAndProfileTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = LocalDay(year: 2026, month: 12, day: 29)
    private let fixedDate = Date(timeIntervalSince1970: 1_798_545_600) // 2026-12-29T12:00:00Z

    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("FitnessM2Tests-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeStore(at dir: URL) -> LocalJSONStore {
        LocalJSONStore(directoryURL: dir, todayProvider: { today }, calendar: calendar)
    }

    // MARK: - Defaults when M2 files are absent

    @Test("Missing M2 files return documented defaults without creating files")
    func missingM2FilesReturnDefaults() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        #expect(try store.loadProfile() == nil)

        let goals = try store.loadGoals()
        #expect(goals.weeklyWorkoutTarget == 2)
        #expect(goals.dailyStepGoal == 7000)
        #expect(goals.isUserCustomized == false)

        #expect(try store.loadFeedback().isEmpty)

        let progression = try store.loadProgressionState()
        #expect(progression.sets == 2)
        #expect(progression.reps == 8)
        #expect(progression.isPausedForPain == false)
        #expect(progression.painHoldSinceDay == nil)

        let history = try store.loadTemplateHistory()
        #expect(history.recentIdsBySituation.isEmpty)

        #expect(try store.loadSchemaMetadata() == nil)
    }

    // MARK: - Profile validation & round-trip

    @Test("Profile validation enforces age 18...120 and finite weight > 0")
    func profileValidation() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        for invalidAge in [-1, 0, 17, 121] {
            let profile = UserProfile(age: invalidAge, weightKg: 70.0, updatedAt: fixedDate)
            #expect(throws: FitnessError.invalidAge(age: invalidAge)) {
                try store.saveProfile(profile)
            }
        }

        for invalidWeight in [0.0, -0.5, -70.0, Double.infinity, -Double.infinity] {
            let profile = UserProfile(age: 30, weightKg: invalidWeight, updatedAt: fixedDate)
            #expect(throws: FitnessError.invalidWeight(weightKg: invalidWeight)) {
                try store.saveProfile(profile)
            }
        }

        let nanProfile = UserProfile(age: 30, weightKg: .nan, updatedAt: fixedDate)
        #expect(throws: FitnessError.self) {
            try store.saveProfile(nanProfile)
        }

        // Valid boundaries did not get polluted by failed saves
        #expect(try store.loadProfile() == nil)

        // Boundary valid ages: 18 and 120
        let minAgeProfile = UserProfile(
            age: 18,
            weightKg: 45.5,
            experienceLevel: .new,
            equipment: .homeNoEquipment,
            movementLimits: [.knee, .shoulder],
            gender: .woman,
            updatedAt: fixedDate
        )
        try store.saveProfile(minAgeProfile)
        #expect(try store.loadProfile() == minAgeProfile)

        let maxAgeProfile = UserProfile(
            age: 120,
            weightKg: 82.0,
            movementLimits: [],
            gender: nil,
            updatedAt: fixedDate
        )
        try store.saveProfile(maxAgeProfile)
        #expect(try store.loadProfile() == maxAgeProfile)
    }

    // MARK: - Goals validation & round-trip

    @Test("Goals validation enforces weeklyWorkoutTarget 1...7 and dailyStepGoal 1000...30000")
    func goalsValidationAndRoundTrip() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        for invalidTarget in [0, -1, 8] {
            let goals = UserGoals(weeklyWorkoutTarget: invalidTarget, dailyStepGoal: 7000, isUserCustomized: true, updatedAt: fixedDate)
            #expect(throws: FitnessError.invalidWeeklyTarget(target: invalidTarget)) {
                try store.saveGoals(goals)
            }
        }

        for invalidSteps in [0, 999, 30001] {
            let goals = UserGoals(weeklyWorkoutTarget: 3, dailyStepGoal: invalidSteps, isUserCustomized: true, updatedAt: fixedDate)
            #expect(throws: FitnessError.invalidDailyStepGoal(steps: invalidSteps)) {
                try store.saveGoals(goals)
            }
        }

        let minGoals = UserGoals(weeklyWorkoutTarget: 1, dailyStepGoal: 1000, isUserCustomized: true, updatedAt: fixedDate)
        try store.saveGoals(minGoals)
        #expect(try store.loadGoals() == minGoals)

        let maxGoals = UserGoals(weeklyWorkoutTarget: 7, dailyStepGoal: 30000, isUserCustomized: true, updatedAt: fixedDate)
        try store.saveGoals(maxGoals)
        #expect(try store.loadGoals() == maxGoals)
    }

    // MARK: - Feedback, ProgressionState, TemplateHistory, SchemaMetadata round-trips

    @Test("M2 feedback, progression state, template history, and schema metadata round-trip")
    func m2EntitiesRoundTrip() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        let feedback1 = WorkoutFeedback(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            workoutId: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            day: today,
            rating: .tooEasy,
            createdAt: fixedDate
        )
        let feedback2 = WorkoutFeedback(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            workoutId: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
            day: today,
            rating: .pain,
            createdAt: fixedDate
        )
        try store.saveFeedback(feedback1)
        try store.saveFeedback(feedback2)
        #expect(try store.loadFeedback() == [feedback1, feedback2])

        let progression = ProgressionState(
            sets: 3,
            reps: 10,
            isPausedForPain: true,
            painHoldSinceDay: today,
            updatedAt: fixedDate
        )
        try store.saveProgressionState(progression)
        #expect(try store.loadProgressionState() == progression)

        let history = TemplateHistory(recentIdsBySituation: [
            "noRecentWorkout": ["nrw_1", "nrw_2"],
            "step_near": ["sn_1"]
        ])
        try store.saveTemplateHistory(history)
        #expect(try store.loadTemplateHistory() == history)

        let metadata = SchemaMetadata(schemaVersion: 2, migratedAt: fixedDate)
        try store.saveSchemaMetadata(metadata)
        #expect(try store.loadSchemaMetadata() == metadata)
    }

    @Test("Legacy beginner profile decodes as .new and M1/M2 migration preserves progression")
    func legacyBeginnerProfileDecodesAsNewAndKeepsProgression() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let legacyProfileJSON = """
        {
          "age": 30,
          "equipment": "homeNoEquipment",
          "experienceLevel": "beginner",
          "movementLimits": ["knee"],
          "updatedAt": "2026-12-29T10:00:00Z",
          "weightKg": 70.0
        }
        """
        try legacyProfileJSON.data(using: .utf8)!.write(to: dir.appendingPathComponent("profile.json"))

        let store = makeStore(at: dir)
        let savedProgress = ProgressionState(sets: 3, reps: 10, isPausedForPain: false, painHoldSinceDay: nil, updatedAt: fixedDate)
        try store.saveProgressionState(savedProgress)

        try SchemaMigrator(store: store, nowProvider: { fixedDate }).migrateIfNeeded()

        let loadedProfile = try store.loadProfile()
        #expect(loadedProfile?.experienceLevel == .new)
        #expect(try store.loadProgressionState() == savedProgress)
        #expect(try store.loadSchemaMetadata()?.schemaVersion == 3)
    }

    @Test("Experience starting values and Other free-text fields round-trip without parsing")
    func experienceStartingValuesAndOtherTextRoundTrip() throws {
        #expect(ExperienceLevel.new.startingSets == 2 && ExperienceLevel.new.startingReps == 8)
        #expect(ExperienceLevel.some.startingSets == 2 && ExperienceLevel.some.startingReps == 10)
        #expect(ExperienceLevel.regular.startingSets == 2 && ExperienceLevel.regular.startingReps == 12)
        #expect(ExperienceLevel.other.startingSets == 2 && ExperienceLevel.other.startingReps == 8)

        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        let profile = UserProfile(
            age: 40,
            weightKg: 75,
            experienceLevel: .other,
            experienceOtherText: "Some yoga years ago",
            equipment: .other,
            equipmentOtherText: "Resistance band",
            movementLimits: [.otherOrUnsure],
            movementLimitOtherText: "Mild ankle stiffness",
            gender: .other,
            genderOtherText: "Custom",
            updatedAt: fixedDate
        )
        try store.saveProfile(profile)
        #expect(try store.loadProfile() == profile)
    }

    @Test("Decodes CONTRACTS.md JSON payloads cleanly")
    func decodesContractJSONFixtures() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        try Data(#"{"age":34,"equipment":"homeNoEquipment","experienceLevel":"beginner","gender":"preferNotToSay","movementLimits":["knee"],"updatedAt":"2026-12-29T12:00:00Z","weightKg":78.5}"#.utf8)
            .write(to: dir.appendingPathComponent("profile.json"))
        try Data(#"{"dailyStepGoal":7000,"isUserCustomized":true,"updatedAt":"2026-12-29T12:00:00Z","weeklyWorkoutTarget":2}"#.utf8)
            .write(to: dir.appendingPathComponent("goals.json"))
        try Data(#"[{"createdAt":"2026-12-29T13:00:00Z","day":"2026-12-29","id":"11111111-1111-1111-1111-111111111111","rating":"tooEasy","workoutId":"22222222-2222-2222-2222-222222222222"}]"#.utf8)
            .write(to: dir.appendingPathComponent("workout_feedback.json"))
        try Data(#"{"isPausedForPain":false,"painHoldSinceDay":null,"reps":9,"sets":2,"updatedAt":"2026-12-29T13:00:00Z"}"#.utf8)
            .write(to: dir.appendingPathComponent("progression_state.json"))
        try Data(#"{"recentIdsBySituation":{"noRecentWorkout":["nrw_1","nrw_2"],"step_near":["sn_1"]}}"#.utf8)
            .write(to: dir.appendingPathComponent("template_history.json"))
        try Data(#"{"migratedAt":"2026-12-29T12:00:00Z","schemaVersion":2}"#.utf8)
            .write(to: dir.appendingPathComponent("schema_version.json"))

        let store = makeStore(at: dir)
        let profile = try store.loadProfile()
        #expect(profile?.age == 34)
        #expect(profile?.weightKg == 78.5)
        #expect(profile?.movementLimits == [.knee])
        #expect(profile?.gender == .preferNotToSay)

        let goals = try store.loadGoals()
        #expect(goals.dailyStepGoal == 7000)
        #expect(goals.weeklyWorkoutTarget == 2)
        #expect(goals.isUserCustomized == true)

        let feedback = try store.loadFeedback()
        #expect(feedback.count == 1)
        #expect(feedback.first?.rating == .tooEasy)

        let progression = try store.loadProgressionState()
        #expect(progression.sets == 2)
        #expect(progression.reps == 9)
        #expect(progression.painHoldSinceDay == nil)

        let history = try store.loadTemplateHistory()
        #expect(history.recentIdsBySituation["noRecentWorkout"] == ["nrw_1", "nrw_2"])

        let schema = try store.loadSchemaMetadata()
        #expect(schema?.schemaVersion == 2)
    }

    @Test("Corrupted M2 JSON throws storageReadFailed")
    func corruptedM2FilesThrowStorageReadFailed() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let store = makeStore(at: dir)
        let corrupt = Data("{not-valid-json".utf8)

        try corrupt.write(to: dir.appendingPathComponent("profile.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadProfile() }

        try corrupt.write(to: dir.appendingPathComponent("goals.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadGoals() }

        try corrupt.write(to: dir.appendingPathComponent("workout_feedback.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadFeedback() }

        try corrupt.write(to: dir.appendingPathComponent("progression_state.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadProgressionState() }

        try corrupt.write(to: dir.appendingPathComponent("template_history.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadTemplateHistory() }

        try corrupt.write(to: dir.appendingPathComponent("schema_version.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadSchemaMetadata() }
    }

    // MARK: - M1 -> M2 Schema Migration

    @Test("v1 -> v2 migration preserves M1 files byte-for-byte including legacy .lb weigh-ins")
    func migrationPreservesM1ByteForByte() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // Deliberately non-sorted / custom whitespace JSON to verify byte-for-byte preservation.
        let workoutsBytes = Data("""
        [
          {
            "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
            "day": "2026-12-27",
            "kind": "strength",
            "durationMinutes": 35,
            "createdAt": "2026-12-27T10:00:00Z"
          }
        ]
        """.utf8)
        let checkInsBytes = Data("""
        [
          {
            "day": "2026-12-28",
            "status": "fine",
            "updatedAt": "2026-12-28T09:00:00Z"
          }
        ]
        """.utf8)
        let weighInsBytes = Data("""
        [
          {
            "id": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
            "day": "2026-12-26",
            "weightKg": 74.8427,
            "enteredUnit": "lb",
            "createdAt": "2026-12-26T08:00:00Z"
          }
        ]
        """.utf8)

        let workoutsURL = dir.appendingPathComponent("workouts.json")
        let checkInsURL = dir.appendingPathComponent("check_ins.json")
        let weighInsURL = dir.appendingPathComponent("weigh_ins.json")

        try workoutsBytes.write(to: workoutsURL)
        try checkInsBytes.write(to: checkInsURL)
        try weighInsBytes.write(to: weighInsURL)

        let store = makeStore(at: dir)
        let migrator = SchemaMigrator(store: store, nowProvider: { fixedDate })
        try migrator.migrateIfNeeded()

        // Verify schema_version.json was written with v3
        let schema = try store.loadSchemaMetadata()
        #expect(schema == SchemaMetadata(schemaVersion: 3, migratedAt: fixedDate))

        // Verify M1 files were preserved byte-for-byte
        #expect(try Data(contentsOf: workoutsURL) == workoutsBytes)
        #expect(try Data(contentsOf: checkInsURL) == checkInsBytes)
        #expect(try Data(contentsOf: weighInsURL) == weighInsBytes)

        // Verify legacy .lb weigh-in and other M1 data remain readable
        let weighIns = try store.loadWeighIns()
        #expect(weighIns.count == 1)
        #expect(weighIns.first?.enteredUnit == .lb)
        #expect(try store.loadWorkouts().count == 1)
        #expect(try store.loadCheckIn(for: LocalDay(year: 2026, month: 12, day: 28))?.status == .fine)

        // Verify M2 files were not pre-created and return clean defaults
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("profile.json").path) == false)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("goals.json").path) == false)
        #expect(try store.loadProfile() == nil)
        #expect(try store.loadGoals().weeklyWorkoutTarget == 2)
        #expect(try store.loadGoals().dailyStepGoal == 7000)
    }

    @Test("Migration is idempotent when already at schema version 2")
    func migrationIsIdempotent() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = makeStore(at: dir)
        let firstDate = Date(timeIntervalSince1970: 1_798_545_600)
        let laterDate = Date(timeIntervalSince1970: 1_798_632_000)

        let firstMigrator = SchemaMigrator(store: store, nowProvider: { firstDate })
        try firstMigrator.migrateIfNeeded()

        let schemaURL = dir.appendingPathComponent("schema_version.json")
        let initialSchemaBytes = try Data(contentsOf: schemaURL)

        let secondMigrator = SchemaMigrator(store: store, nowProvider: { laterDate })
        try secondMigrator.migrateIfNeeded()

        // Second run must skip without overwriting schema_version.json
        #expect(try Data(contentsOf: schemaURL) == initialSchemaBytes)
        #expect(try store.loadSchemaMetadata() == SchemaMetadata(schemaVersion: 3, migratedAt: firstDate))
    }

    @Test("Migration throws storageReadFailed on corrupted M1 JSON without wiping data")
    func migrationThrowsStorageReadFailedOnCorruptedM1() throws {
        for corruptFile in ["workouts.json", "check_ins.json", "weigh_ins.json"] {
            let dir = makeTempDir()
            defer { try? FileManager.default.removeItem(at: dir) }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

            let validWorkouts = Data("[]".utf8)
            let validCheckIns = Data("[]".utf8)
            let validWeighIns = Data("[]".utf8)
            let corruptPayload = Data("[{\"broken\":".utf8)

            let workoutsURL = dir.appendingPathComponent("workouts.json")
            let checkInsURL = dir.appendingPathComponent("check_ins.json")
            let weighInsURL = dir.appendingPathComponent("weigh_ins.json")

            try (corruptFile == "workouts.json" ? corruptPayload : validWorkouts).write(to: workoutsURL)
            try (corruptFile == "check_ins.json" ? corruptPayload : validCheckIns).write(to: checkInsURL)
            try (corruptFile == "weigh_ins.json" ? corruptPayload : validWeighIns).write(to: weighInsURL)

            let store = makeStore(at: dir)
            let migrator = SchemaMigrator(store: store, nowProvider: { fixedDate })

            do {
                try migrator.migrateIfNeeded()
                Issue.record("Expected storageReadFailed for corrupted \(corruptFile)")
            } catch let error as FitnessError {
                guard case .storageReadFailed(let fileName, _) = error else {
                    Issue.record("Expected storageReadFailed, got \(error)")
                    continue
                }
                #expect(fileName == corruptFile)
            }

            // Nothing wiped and schema_version.json not created
            #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("schema_version.json").path) == false)
            #expect(try Data(contentsOf: dir.appendingPathComponent(corruptFile)) == corruptPayload)
        }
    }

    @Test("Migration throws migrationFailed on unsupported schema version < 1")
    func migrationRejectsUnsupportedVersion() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = makeStore(at: dir)
        try store.saveSchemaMetadata(SchemaMetadata(schemaVersion: 0, migratedAt: nil))

        let migrator = SchemaMigrator(store: store, nowProvider: { fixedDate })
        #expect(throws: FitnessError.migrationFailed(detail: "Unsupported schema version 0.")) {
            try migrator.migrateIfNeeded()
        }
    }
}
