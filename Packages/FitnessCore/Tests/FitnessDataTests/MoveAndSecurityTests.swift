import Foundation
import Testing
@testable import FitnessContracts
@testable import FitnessData

@Suite("Milestone 3 Move Data & Security Tests")
struct MoveAndSecurityTests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        return cal
    }

    private let fixedDate = Date(timeIntervalSince1970: 1_798_632_000) // 2026-12-30T12:00:00Z
    private let today = LocalDay(year: 2026, month: 12, day: 30) // Wednesday

    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("FitnessM3Tests-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeStore(at dir: URL) -> LocalJSONStore {
        LocalJSONStore(directoryURL: dir, todayProvider: { today }, calendar: calendar)
    }

    // MARK: - Milestone3Store Defaults, Round-Trips, Validation & Security

    @Test("Missing M3 files return clean defaults without creating files")
    func missingM3FilesReturnDefaults() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        #expect(try store.loadMoveGoals().defaultDailyKcal == 400)
        #expect(try store.loadMoveGoals().weekdayOverrides.isEmpty)
        #expect(try store.loadPauseState().isPaused == false)
        #expect(try store.loadSecuritySettings().isBiometricLockEnabled == false)
        #expect(try store.loadSecuritySettings().hideWidgetNumbersWhenLocked == true)
        #expect(try store.loadActivityHistory().isEmpty)
        #expect(try store.loadAwards().isEmpty)
        #expect(try store.loadSummaryPreferences() == .default)
        #expect(try store.loadRoutes().isEmpty)
        #expect(try store.loadHeartRateLogs().isEmpty)

        #expect(FileManager.default.fileExists(atPath: dir.path) == false)
    }

    @Test("Milestone3Store round-trips all M3 entities and upserts routes/HR logs by ID")
    func milestone3StoreRoundTrips() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        let moveGoals = MoveGoals(
            defaultDailyKcal: 450,
            weekdayOverrides: [.monday: 500, .saturday: 350],
            updatedAt: fixedDate
        )
        try store.saveMoveGoals(moveGoals)
        #expect(try store.loadMoveGoals() == moveGoals)

        let pauseState = PauseState(
            isPaused: true,
            pausedFromDay: today,
            pausedUntilDay: today.adding(days: 3, calendar: calendar),
            updatedAt: fixedDate
        )
        try store.savePauseState(pauseState)
        #expect(try store.loadPauseState() == pauseState)

        let security = AppSecuritySettings(
            isBiometricLockEnabled: true,
            hideWidgetNumbersWhenLocked: false,
            updatedAt: fixedDate
        )
        try store.saveSecuritySettings(security)
        #expect(try store.loadSecuritySettings() == security)

        let history = [
            DailyHistoryRecord(
                day: today,
                activeKcal: 420,
                goalKcal: 450,
                isPaused: false,
                steps: 7500,
                distanceMeters: 5600,
                workoutCount: 1,
                hasEstimate: true
            )
        ]
        try store.saveActivityHistory(history)
        #expect(try store.loadActivityHistory() == history)

        let awards = [
            AwardItem(id: "first_workout", title: "First Workout", detail: "Logged your first workout.", earnedOn: today)
        ]
        try store.saveAwards(awards)
        #expect(try store.loadAwards() == awards)

        var prefs = SummaryPreferences.default
        prefs.showTrends = false
        prefs.showWeighIn = false
        try store.saveSummaryPreferences(prefs)
        #expect(try store.loadSummaryPreferences() == prefs)

        let routeId = UUID()
        let workoutId = UUID()
        let route1 = WorkoutRoute(
            id: routeId,
            workoutId: workoutId,
            kind: .run,
            day: today,
            durationSeconds: 1200,
            distanceMeters: 3000,
            points: [RoutePoint(latitude: 37.7749, longitude: -122.4194, timestamp: fixedDate)]
        )
        try store.saveRoute(route1)
        let route1Updated = WorkoutRoute(
            id: routeId,
            workoutId: workoutId,
            kind: .run,
            day: today,
            durationSeconds: 1250,
            distanceMeters: 3100,
            points: [RoutePoint(latitude: 37.7749, longitude: -122.4194, timestamp: fixedDate)]
        )
        try store.saveRoute(route1Updated)
        #expect(try store.loadRoutes() == [route1Updated])

        let hrId = UUID()
        let hrLog = WorkoutHeartRateLog(
            id: hrId,
            workoutId: workoutId,
            averageBpm: 142,
            maxBpm: 165,
            minBpm: 110,
            samples: [HeartRateSample(bpm: 142, timestamp: fixedDate)]
        )
        try store.saveHeartRateLog(hrLog)
        try store.saveHeartRateLog(hrLog)
        #expect(try store.loadHeartRateLogs() == [hrLog])
    }

    @Test("MoveGoals validation enforces 100...5000 for default and weekday overrides")
    func moveGoalsValidation() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        #expect(throws: FitnessError.invalidMoveGoal(kcal: 99)) {
            try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 99, updatedAt: fixedDate))
        }
        #expect(throws: FitnessError.invalidMoveGoal(kcal: 5001)) {
            try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 5001, updatedAt: fixedDate))
        }
        #expect(throws: FitnessError.invalidMoveGoal(kcal: 50)) {
            try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 400, weekdayOverrides: [.monday: 50], updatedAt: fixedDate))
        }
        #expect(throws: FitnessError.invalidMoveGoal(kcal: 6000)) {
            try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 400, weekdayOverrides: [.sunday: 6000], updatedAt: fixedDate))
        }

        // Boundary values 100 and 5000 succeed
        try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 100, weekdayOverrides: [.friday: 5000], updatedAt: fixedDate))
        #expect(try store.loadMoveGoals().defaultDailyKcal == 100)
    }

    @Test("PauseState validation rejects pausedFromDay > pausedUntilDay")
    func pauseStateValidation() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        let badPause = PauseState(
            isPaused: true,
            pausedFromDay: today.adding(days: 2, calendar: calendar),
            pausedUntilDay: today,
            updatedAt: fixedDate
        )
        #expect(throws: FitnessError.invalidPauseRange) {
            try store.savePauseState(badPause)
        }

        // Same day and indefinite nil until are valid
        let sameDay = PauseState(isPaused: true, pausedFromDay: today, pausedUntilDay: today, updatedAt: fixedDate)
        try store.savePauseState(sameDay)
        #expect(try store.loadPauseState() == sameDay)

        let indefinite = PauseState(isPaused: true, pausedFromDay: today, pausedUntilDay: nil, updatedAt: fixedDate)
        try store.savePauseState(indefinite)
        #expect(try store.loadPauseState() == indefinite)
    }

    @Test("LocalJSONStore excludes data directory and every written file from backup")
    func backupExclusionApplied() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(at: dir)

        try store.saveMoveGoals(MoveGoals(defaultDailyKcal: 450, updatedAt: fixedDate))
        try store.saveSecuritySettings(AppSecuritySettings(isBiometricLockEnabled: true, updatedAt: fixedDate))

        let dirValues = try dir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(dirValues.isExcludedFromBackup == true)

        let moveFile = dir.appendingPathComponent("move_goals.json")
        let securityFile = dir.appendingPathComponent("app_security.json")
        #expect(try moveFile.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try securityFile.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test("Corrupted M3 JSON throws storageReadFailed")
    func corruptedM3FilesThrowStorageReadFailed() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let store = makeStore(at: dir)
        let corrupt = Data("{bad-json".utf8)

        try corrupt.write(to: dir.appendingPathComponent("move_goals.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadMoveGoals() }

        try corrupt.write(to: dir.appendingPathComponent("pause_state.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadPauseState() }

        try corrupt.write(to: dir.appendingPathComponent("app_security.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadSecuritySettings() }

        try corrupt.write(to: dir.appendingPathComponent("activity_history.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadActivityHistory() }

        try corrupt.write(to: dir.appendingPathComponent("awards.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadAwards() }

        try corrupt.write(to: dir.appendingPathComponent("summary_preferences.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadSummaryPreferences() }

        try corrupt.write(to: dir.appendingPathComponent("routes.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadRoutes() }

        try corrupt.write(to: dir.appendingPathComponent("heart_rate_logs.json"))
        #expect(throws: FitnessError.self) { _ = try store.loadHeartRateLogs() }
    }

    // MARK: - v2 -> v3 Schema Migration

    @Test("v2 -> v3 migration is idempotent and preserves all M1 and M2 files byte-for-byte")
    func v2ToV3MigrationPreservesM1M2ByteForByte() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let workoutsBytes = Data("""
        [{"id":"AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA","day":"2026-12-27","kind":"strength","durationMinutes":30,"createdAt":"2026-12-27T10:00:00Z"}]
        """.utf8)
        let profileBytes = Data("""
        {"age":34,"equipment":"homeNoEquipment","experienceLevel":"new","movementLimits":["knee"],"updatedAt":"2026-12-29T12:00:00Z","weightKg":78.5}
        """.utf8)
        let goalsBytes = Data("""
        {"dailyStepGoal":7000,"isUserCustomized":true,"updatedAt":"2026-12-29T12:00:00Z","weeklyWorkoutTarget":2}
        """.utf8)
        let v2SchemaBytes = Data("""
        {"migratedAt":"2026-12-29T12:00:00Z","schemaVersion":2}
        """.utf8)

        let workoutsURL = dir.appendingPathComponent("workouts.json")
        let profileURL = dir.appendingPathComponent("profile.json")
        let goalsURL = dir.appendingPathComponent("goals.json")
        let schemaURL = dir.appendingPathComponent("schema_version.json")

        try workoutsBytes.write(to: workoutsURL)
        try profileBytes.write(to: profileURL)
        try goalsBytes.write(to: goalsURL)
        try v2SchemaBytes.write(to: schemaURL)

        let store = makeStore(at: dir)
        let firstMigrator = SchemaMigrator(store: store, nowProvider: { fixedDate })
        try firstMigrator.migrateIfNeeded()

        #expect(try store.loadSchemaMetadata() == SchemaMetadata(schemaVersion: 3, migratedAt: fixedDate))
        #expect(try Data(contentsOf: workoutsURL) == workoutsBytes)
        #expect(try Data(contentsOf: profileURL) == profileBytes)
        #expect(try Data(contentsOf: goalsURL) == goalsBytes)

        // v3 files are not pre-created and return clean defaults
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("move_goals.json").path) == false)
        #expect(try store.loadMoveGoals().defaultDailyKcal == 400)

        // Second migration at v3 is idempotent
        let migratedBytes = try Data(contentsOf: schemaURL)
        let laterDate = fixedDate.addingTimeInterval(3600)
        try SchemaMigrator(store: store, nowProvider: { laterDate }).migrateIfNeeded()
        #expect(try Data(contentsOf: schemaURL) == migratedBytes)
        #expect(try store.loadSchemaMetadata() == SchemaMetadata(schemaVersion: 3, migratedAt: fixedDate))
    }

    // MARK: - CalorieEstimator (2024 Adult Compendium Net MET)

    @Test("CalorieEstimator uses 2024 Compendium Net MET formula for all workout kinds")
    func calorieEstimatorNetMetFormula() {
        let estimator = CalorieEstimator()
        let weight = 80.0
        let duration = 30

        let expectedByKind: [(WorkoutKind, Double)] = [
            (.strength, 3.5),
            (.cardio, 6.0),
            (.sport, 5.0),
            (.other, 3.0),
            (.walk, 3.5),
            (.run, 8.3),
            (.cycle, 5.8)
        ]

        for (kind, met) in expectedByKind {
            let expected = max(0.0, met - 1.0) * 3.5 * weight * Double(duration) / 200.0
            let actual = estimator.estimateNetActiveKcal(kind: kind, durationMinutes: duration, weightKg: weight)
            #expect(actual != nil)
            #expect(abs((actual ?? 0) - expected) < 0.0001)
        }
    }

    @Test("CalorieEstimator returns nil for invalid weight or duration")
    func calorieEstimatorInvalidInputs() {
        let estimator = CalorieEstimator()
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 30, weightKg: 0) == nil)
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 30, weightKg: -70) == nil)
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 30, weightKg: .nan) == nil)
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 30, weightKg: .infinity) == nil)
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: 0, weightKg: 70) == nil)
        #expect(estimator.estimateNetActiveKcal(kind: .run, durationMinutes: -10, weightKg: 70) == nil)
    }

    // MARK: - MoveSummaryCalculator

    @Test("MoveSummaryCalculator handles no HealthKit data, weekday goal, pause, and missing weight")
    func moveSummaryCalculatorBasicAndMissingWeight() {
        let calculator = MoveSummaryCalculator(calorieEstimator: CalorieEstimator(), calendar: calendar)
        let goals = MoveGoals(defaultDailyKcal: 400, weekdayOverrides: [.wednesday: 550], updatedAt: fixedDate)
        let pause = PauseState(isPaused: true, pausedFromDay: today, pausedUntilDay: today, updatedAt: fixedDate)

        // No HealthKit data, no workouts
        let empty = calculator.calculate(
            day: today,
            activity: DailyActivity(day: today, steps: 3000, distanceMeters: 2200),
            workouts: [],
            profile: nil,
            moveGoals: goals,
            pauseState: .active(updatedAt: fixedDate)
        )
        #expect(empty.goalKcal == 550) // Wednesday override
        #expect(empty.healthKitActiveKcal == nil)
        #expect(empty.manualEstimateKcal == 0)
        #expect(empty.totalActiveKcal == 0)
        #expect(empty.hasEstimate == false)
        #expect(empty.missingWeightForEstimate == false)
        #expect(empty.isPaused == false)

        // Manual workout with missing profile weight
        let workout = WorkoutEntry(day: today, kind: .strength, durationMinutes: 30, createdAt: fixedDate)
        let missingWeight = calculator.calculate(
            day: today,
            activity: nil,
            workouts: [workout],
            profile: nil,
            moveGoals: goals,
            pauseState: pause
        )
        #expect(missingWeight.isPaused == true)
        #expect(missingWeight.manualEstimateKcal == 0)
        #expect(missingWeight.missingWeightForEstimate == true)
        #expect(missingWeight.hasEstimate == false)
        #expect(missingWeight.isGoalMet == false)

        // Manual workout with valid profile weight
        let profile = UserProfile(age: 30, weightKg: 80.0, updatedAt: fixedDate)
        let withWeight = calculator.calculate(
            day: today,
            activity: nil,
            workouts: [workout],
            profile: profile,
            moveGoals: goals,
            pauseState: .active(updatedAt: fixedDate)
        )
        let expectedKcal = 2.5 * 3.5 * 80.0 * 30.0 / 200.0 // 105.0
        #expect(abs(withWeight.manualEstimateKcal - expectedKcal) < 0.0001)
        #expect(withWeight.hasEstimate == true)
        #expect(withWeight.missingWeightForEstimate == false)
        #expect(abs(withWeight.totalActiveKcal - expectedKcal) < 0.0001)
    }

    @Test("MoveSummaryCalculator deduplicates overlapping HealthKit intervals and legacy untimestamped workouts")
    func moveSummaryCalculatorDeduplication() {
        let calculator = MoveSummaryCalculator(calorieEstimator: CalorieEstimator(), calendar: calendar)
        let profile = UserProfile(age: 30, weightKg: 80.0, updatedAt: fixedDate)
        let goals = MoveGoals.default(updatedAt: fixedDate)

        let hkStart = fixedDate
        let hkInterval = DateInterval(start: hkStart, duration: 30 * 60)

        let overlappingWorkout = WorkoutEntry(
            day: today,
            kind: .run,
            durationMinutes: 30,
            createdAt: hkStart,
            startTime: hkStart.addingTimeInterval(10 * 60)
        )
        let adjacentNonOverlappingWorkout = WorkoutEntry(
            day: today,
            kind: .walk,
            durationMinutes: 20,
            createdAt: hkStart,
            startTime: hkStart.addingTimeInterval(30 * 60) // starts right when HK workout ends
        )
        let legacyUntimestampedWorkout = WorkoutEntry(
            day: today,
            kind: .strength,
            durationMinutes: 40,
            createdAt: hkStart,
            startTime: nil
        )
        let yesterdayWorkout = WorkoutEntry(
            day: today.adding(days: -1, calendar: calendar),
            kind: .cycle,
            durationMinutes: 45,
            createdAt: hkStart,
            startTime: nil
        )

        let activity = DailyActivity(
            day: today,
            steps: 9000,
            distanceMeters: 7000,
            activeEnergyBurnedKcal: 300.0,
            workoutIntervals: [hkInterval]
        )

        let summary = calculator.calculate(
            day: today,
            activity: activity,
            workouts: [overlappingWorkout, adjacentNonOverlappingWorkout, legacyUntimestampedWorkout, yesterdayWorkout],
            profile: profile,
            moveGoals: goals,
            pauseState: .active(updatedAt: fixedDate)
        )

        // Only adjacentNonOverlappingWorkout should be estimated
        let expectedWalkKcal = 2.5 * 3.5 * 80.0 * 20.0 / 200.0 // 70.0
        #expect(summary.healthKitActiveKcal == 300.0)
        #expect(abs(summary.manualEstimateKcal - expectedWalkKcal) < 0.0001)
        #expect(abs(summary.totalActiveKcal - (300.0 + expectedWalkKcal)) < 0.0001)
        #expect(summary.hasEstimate == true)
        #expect(summary.missingWeightForEstimate == false)
        #expect(Set(summary.deduplicatedWorkoutIds) == Set([overlappingWorkout.id, legacyUntimestampedWorkout.id]))
    }

    @Test("FakeActivityDataSource supports optional activeEnergyBurnedKcal and workoutIntervals")
    func fakeActivityDataSourceActiveEnergy() async {
        let interval = DateInterval(start: fixedDate, duration: 1800)
        let source = FakeActivityDataSource(
            preset: .normal,
            activeEnergyBurnedKcal: 275.0,
            workoutIntervals: [interval],
            calendar: calendar
        )
        await source.requestActiveEnergyAuthorizationIfNeeded()
        let snapshot = await source.fetchSnapshot(for: today)
        #expect(snapshot.today.activeEnergyBurnedKcal == 275.0)
        #expect(snapshot.today.workoutIntervals == [interval])
    }
}
