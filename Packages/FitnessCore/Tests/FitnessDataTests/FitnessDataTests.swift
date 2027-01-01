import Foundation
import Testing
@testable import FitnessData
import FitnessContracts

private struct MockReasonGenerator: ReasonGenerating {
    func generateReason(for input: ReasonInput) async -> ReasonOutput {
        ReasonOutput(oneLineReason: "Mock reason for \(input.matchedRule.rawValue).", source: .deterministicFallback)
    }
}

private actor FailingReasonGenerator: ReasonGenerating {
    private(set) var callCount = 0

    func generateReason(for input: ReasonInput) async -> ReasonOutput {
        callCount += 1
        return ReasonOutput(oneLineReason: "Should not be called", source: .onDeviceModel)
    }
}

private struct MockTemplateReasonGenerator: TemplateReasonGenerating {
    func selectReason(
        for input: ReasonInput,
        history: TemplateHistory
    ) -> (output: ReasonOutput, updatedHistory: TemplateHistory) {
        var next = history
        next.recentIdsBySituation[input.matchedRule.rawValue] = ["tmpl_1"]
        return (
            ReasonOutput(oneLineReason: "Template reason for \(input.matchedRule.rawValue).", source: .template),
            next
        )
    }
}

private actor SpyActivityDataSource: ActivityDataSource {
    let sourceKind: ActivitySourceKind = .fake
    private(set) var events: [String] = []
    private let snapshot: ActivitySnapshot

    init(snapshot: ActivitySnapshot) {
        self.snapshot = snapshot
    }

    func requestAuthorizationIfNeeded() async {
        events.append("requestAuthorizationIfNeeded")
    }

    func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot {
        events.append("fetchSnapshot")
        return snapshot
    }
}

@Suite("FitnessDataTests")
struct FitnessDataTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = LocalDay(year: 2026, month: 12, day: 29)

    private func makeSnapshot(todaySteps: Int?, prevSteps: [Int?]) -> ActivitySnapshot {
        let prevDays = (-7 ... -1).map { today.adding(days: $0, calendar: calendar) }
        let prev = zip(prevDays, prevSteps).map { day, steps in
            DailyActivity(day: day, steps: steps, distanceMeters: steps.map { Double($0) * 0.75 })
        }
        return ActivitySnapshot(
            today: DailyActivity(day: today, steps: todaySteps, distanceMeters: todaySteps.map { Double($0) * 0.75 }),
            previousSevenDays: prev,
            sourceKind: .fake
        )
    }

    // MARK: - RuleEngine

    @Test("Rule 1: safetyHold overrides two consecutive workout days")
    func rule1SafetyHoldOverrides() {
        let engine = RuleEngine(calendar: calendar)
        let workouts = [
            WorkoutEntry(day: today.adding(days: -1, calendar: calendar), kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: today.adding(days: -2, calendar: calendar), kind: .cardio, durationMinutes: 45)
        ]
        let checkIn = DailyCheckIn(day: today, status: .painOrUnwell)
        let result = engine.evaluate(today: today, checkIn: checkIn, workouts: workouts, activity: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7)))
        #expect(result.action == .rest)
        #expect(result.rule == .safetyHold)
    }

    @Test("Rule 1: yesterday check-in does not persist onto today")
    func rule1YesterdayCheckInIgnored() {
        let engine = RuleEngine(calendar: calendar)
        let yesterdayCheckIn = DailyCheckIn(day: today.adding(days: -1, calendar: calendar), status: .painOrUnwell)
        let result = engine.evaluate(today: today, checkIn: yesterdayCheckIn, workouts: [], activity: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7)))
        #expect(result.action == .workout)
        #expect(result.rule == .noRecentWorkout)
    }

    @Test("Rule 2: workout on both today-1 and today-2 yields rest")
    func rule2TwoConsecutiveDays() {
        let engine = RuleEngine(calendar: calendar)
        let workouts = [
            WorkoutEntry(day: today.adding(days: -1, calendar: calendar), kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: today.adding(days: -2, calendar: calendar), kind: .cardio, durationMinutes: 30)
        ]
        let result = engine.evaluate(today: today, checkIn: nil, workouts: workouts, activity: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7)))
        #expect(result.action == .rest)
        #expect(result.rule == .twoConsecutiveWorkoutDays)
        #expect(result.workedOutYesterday == true)
        #expect(result.workedOutTwoDaysAgo == true)
    }

    @Test("Rule 3: empty workout history yields workout")
    func rule3EmptyHistory() {
        let engine = RuleEngine(calendar: calendar)
        let result = engine.evaluate(today: today, checkIn: nil, workouts: [], activity: makeSnapshot(todaySteps: nil, prevSteps: Array(repeating: nil, count: 7)))
        #expect(result.action == .workout)
        #expect(result.rule == .noRecentWorkout)
    }

    @Test("Rule 4: two workouts on same day count as one day -> walk")
    func rule4TwoWorkoutsSameDay() {
        let engine = RuleEngine(calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let workouts = [
            WorkoutEntry(day: yesterday, kind: .strength, durationMinutes: 25),
            WorkoutEntry(day: yesterday, kind: .cardio, durationMinutes: 20)
        ]
        let result = engine.evaluate(today: today, checkIn: nil, workouts: workouts, activity: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7)))
        #expect(result.action == .walk)
        #expect(result.rule == .singleRecentWorkout)
    }

    // MARK: - StepComparisonCalculator

    @Test("StepComparison: missing today and missing average")
    func stepComparisonMissing() {
        let missingToday = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: nil, prevSteps: [5000, 5000, 5000, 5000, 5000, 5000, 5000]))
        #expect(missingToday.comparison == .missingToday)

        let missingAvg = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: 4000, prevSteps: Array(repeating: nil, count: 7)))
        #expect(missingAvg.comparison == .missingAverage)
        #expect(missingAvg.sevenDaySampleCount == 0)
        #expect(missingAvg.sevenDayAverageSteps == nil)
    }

    @Test("StepComparison: partial history and zero-average divide-by-zero guard")
    func stepComparisonPartialAndZeroAverage() {
        let partial = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: 6000, prevSteps: [nil, 5000, nil, 7000, nil, nil, nil]))
        #expect(partial.sevenDaySampleCount == 2)
        #expect(partial.sevenDayAverageSteps == 6000)
        #expect(partial.comparison == .nearAverage(deltaSteps: 0, percentDiff: 0))

        let zeroAvgZeroToday = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: 0, prevSteps: [0, 0, 0, 0, 0, 0, 0]))
        #expect(zeroAvgZeroToday.comparison == .nearAverage(deltaSteps: 0, percentDiff: 0))

        let zeroAvgPositiveToday = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: 1200, prevSteps: [0, 0, 0, 0, 0, 0, 0]))
        #expect(zeroAvgPositiveToday.comparison == .aboveAverage(deltaSteps: 1200, percentDiff: nil))
    }

    @Test("StepComparison: +/-10% band and allowedNumbers")
    func stepComparisonBandAndAllowedNumbers() {
        let summary = StepComparisonCalculator.summarize(activity: makeSnapshot(todaySteps: 6400, prevSteps: Array(repeating: 6000, count: 7)))
        #expect(summary.comparison == .nearAverage(deltaSteps: 400, percentDiff: 7))

        let allowed = StepComparisonCalculator.allowedNumbers(from: summary)
        #expect(allowed.contains(6400))
        #expect(allowed.contains(6000))
        #expect(allowed.contains(400))
        #expect(allowed.contains(7))
    }

    // MARK: - LocalJSONStore

    @Test("LocalJSONStore: round-trip, validation, upsert, and delete errors")
    func localJSONStoreBehavior() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessDataTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)

        #expect(try store.loadWorkouts().isEmpty)
        #expect(try store.loadWeighIns().isEmpty)
        #expect(try store.loadCheckIn(for: today) == nil)

        // Workout validation
        #expect(throws: FitnessError.invalidWorkoutDuration(minutes: 0)) {
            try store.saveWorkout(WorkoutEntry(day: today, kind: .other, durationMinutes: 0))
        }
        #expect(throws: FitnessError.invalidWorkoutDuration(minutes: 301)) {
            try store.saveWorkout(WorkoutEntry(day: today, kind: .other, durationMinutes: 301))
        }
        let tooOld = today.adding(days: -8, calendar: calendar)
        #expect(throws: FitnessError.workoutDateOutOfRange(day: tooOld)) {
            try store.saveWorkout(WorkoutEntry(day: tooOld, kind: .other, durationMinutes: 30))
        }

        // Workout save & delete
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let workout = WorkoutEntry(day: today, kind: .strength, durationMinutes: 45, createdAt: fixedDate)
        try store.saveWorkout(workout)
        let backupValues = try tempDir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(backupValues.isExcludedFromBackup == true)
        #expect(try store.loadWorkouts() == [workout])
        try store.deleteWorkout(id: workout.id)
        #expect(try store.loadWorkouts().isEmpty)
        #expect(throws: FitnessError.entryNotFound(id: workout.id)) {
            try store.deleteWorkout(id: workout.id)
        }

        // Check-in upsert & clear
        try store.clearCheckIn(for: today) // no-op
        try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        try store.saveCheckIn(DailyCheckIn(day: today, status: .fine))
        #expect(try store.loadCheckIn(for: today)?.status == .fine)
        try store.clearCheckIn(for: today)
        #expect(try store.loadCheckIn(for: today) == nil)

        // Weigh-in validation & round-trip
        #expect(throws: FitnessError.invalidWeight(weightKg: 0)) {
            try store.saveWeighIn(WeighInEntry(day: today, weightKg: 0, enteredUnit: .kg))
        }
        let weighIn = WeighInEntry(day: today, weightKg: 72.5, enteredUnit: .kg, createdAt: fixedDate)
        try store.saveWeighIn(weighIn)
        #expect(try store.loadWeighIns() == [weighIn])
        try store.deleteWeighIn(id: weighIn.id)
        #expect(try store.loadWeighIns().isEmpty)
        #expect(throws: FitnessError.entryNotFound(id: weighIn.id)) {
            try store.deleteWeighIn(id: weighIn.id)
        }
    }

    // MARK: - FakeActivityDataSource & DailyTipService

    @Test("FakeActivityDataSource presets")
    func fakePresets() async {
        for preset in [FakeActivityDataSource.Preset.normal, .aboveAverage, .belowAverage, .partialHistory, .allMissing] {
            let source = FakeActivityDataSource(preset: preset, calendar: calendar)
            let snapshot = await source.fetchSnapshot(for: today)
            #expect(snapshot.previousSevenDays.count == 7)
            #expect(snapshot.sourceKind == .fake)
        }
    }

    @Test("DailyTipService calls requestAuthorizationIfNeeded before fetchSnapshot and sets safetyMessage iff safetyHold")
    func dailyTipServiceOrderAndSafety() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessTipTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        let spy = SpyActivityDataSource(snapshot: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7)))
        let service = DailyTipService(store: store, activitySource: spy, reasonGenerator: MockReasonGenerator())

        let normalTip = try await service.loadDailyTip(for: today)
        #expect(await spy.events == ["requestAuthorizationIfNeeded", "fetchSnapshot"])
        #expect(normalTip.safetyMessage == nil)
        #expect(normalTip.matchedRule == .noRecentWorkout)

        try store.saveCheckIn(DailyCheckIn(day: today, status: .painOrUnwell))
        let safetyTip = try await service.loadDailyTip(for: today)
        #expect(safetyTip.matchedRule == .safetyHold)
        #expect(safetyTip.safetyMessage == DailyTipService.safetyMessage)
    }

    // MARK: - Scale, Midnight/Timezone, Missing Data, Interrupted Save

    @Test("One year of fake data: 365 workouts, 365 check-ins, 52 weigh-ins round-trip and RuleEngine")
    func oneYearFakeData() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("Fitness1Year-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        final class DayBox: @unchecked Sendable {
            var day: LocalDay
            init(_ day: LocalDay) { self.day = day }
        }
        let startDay = LocalDay(year: 2026, month: 1, day: 1)
        let currentDay = DayBox(startDay)
        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { currentDay.day }, calendar: calendar)
        let fixedDate = Date(timeIntervalSince1970: 1_767_225_600)

        for offset in 0..<365 {
            let day = startDay.adding(days: offset, calendar: calendar)
            currentDay.day = day
            try store.saveWorkout(
                WorkoutEntry(
                    day: day,
                    kind: WorkoutKind.allCases[offset % WorkoutKind.allCases.count],
                    durationMinutes: 30 + (offset % 45),
                    createdAt: fixedDate
                )
            )
            try store.saveCheckIn(DailyCheckIn(day: day, status: .fine, updatedAt: fixedDate))
            if offset % 7 == 0 {
                try store.saveWeighIn(WeighInEntry(day: day, weightKg: 74.0, enteredUnit: .kg, createdAt: fixedDate))
            }
        }

        let tRead0 = CFAbsoluteTimeGetCurrent()
        let loadedWorkouts = try store.loadWorkouts()
        let loadedCheckIn = try store.loadCheckIn(for: startDay.adding(days: 364, calendar: calendar))
        let loadedWeighIns = try store.loadWeighIns()
        #expect(loadedWorkouts.count == 365)
        #expect(loadedWeighIns.count == 53)

        let engine = RuleEngine(calendar: calendar)
        let endDay = startDay.adding(days: 364, calendar: calendar)
        let eval = engine.evaluate(
            today: endDay,
            checkIn: loadedCheckIn,
            workouts: loadedWorkouts,
            activity: makeSnapshot(todaySteps: 6150, prevSteps: Array(repeating: 6000, count: 7))
        )
        let tRead1 = CFAbsoluteTimeGetCurrent()
        #expect(eval.action == .rest)
        #expect(eval.rule == .twoConsecutiveWorkoutDays)

        let files = ["workouts.json", "check_ins.json", "weigh_ins.json"]
        let totalBytes = files.reduce(0) { sum, name in
            let path = tempDir.appendingPathComponent(name).path
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
            return sum + size
        }
        #expect(totalBytes > 0 && totalBytes < 1_000_000 && tRead1 >= tRead0)
    }

    @Test("Midnight and timezone changes preserve LocalDay and RuleEngine behavior")
    func midnightAndTimezoneChanges() {
        var nyCalendar = Calendar(identifier: .gregorian)
        nyCalendar.timeZone = TimeZone(identifier: "America/New_York")!

        var laCalendar = Calendar(identifier: .gregorian)
        laCalendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!

        var tokyoCalendar = Calendar(identifier: .gregorian)
        tokyoCalendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!

        // Same UTC instant (2026-12-30 07:30:00Z) is 23:30 Dec 29 in LA and 16:30 Dec 30 in Tokyo
        let instant = Date(timeIntervalSince1970: 1_798_615_800)
        #expect(LocalDay.from(instant, calendar: laCalendar) == LocalDay(year: 2026, month: 12, day: 29))
        #expect(LocalDay.from(instant, calendar: tokyoCalendar) == LocalDay(year: 2026, month: 12, day: 30))

        // DST spring-forward (2026-03-08) and fall-back (2026-11-01) in America/New_York
        let dstSpring = LocalDay(year: 2026, month: 3, day: 9)
        #expect(dstSpring.adding(days: -1, calendar: nyCalendar) == LocalDay(year: 2026, month: 3, day: 8))
        #expect(dstSpring.adding(days: -2, calendar: nyCalendar) == LocalDay(year: 2026, month: 3, day: 7))

        let dstFall = LocalDay(year: 2026, month: 11, day: 2)
        let yesterdayFall = dstFall.adding(days: -1, calendar: nyCalendar)
        let twoDaysAgoFall = dstFall.adding(days: -2, calendar: nyCalendar)
        #expect(yesterdayFall == LocalDay(year: 2026, month: 11, day: 1))
        #expect(twoDaysAgoFall == LocalDay(year: 2026, month: 10, day: 31))

        let engine = RuleEngine(calendar: nyCalendar)
        let workouts = [
            WorkoutEntry(day: yesterdayFall, kind: .strength, durationMinutes: 30),
            WorkoutEntry(day: twoDaysAgoFall, kind: .cardio, durationMinutes: 30)
        ]
        let eval = engine.evaluate(
            today: dstFall,
            checkIn: nil,
            workouts: workouts,
            activity: makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7))
        )
        #expect(eval.action == .rest)
        #expect(eval.rule == .twoConsecutiveWorkoutDays)
    }

    @Test("Missing Health data yields nil metrics and missingToday comparison")
    func missingHealthData() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessMissing-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        let source = FakeActivityDataSource(preset: .allMissing, calendar: calendar)
        let service = DailyTipService(store: store, activitySource: source, reasonGenerator: MockReasonGenerator())

        let tip = try await service.loadDailyTip(for: today)
        #expect(tip.stepSummary.todaySteps == nil)
        #expect(tip.stepSummary.todayDistanceMeters == nil)
        #expect(tip.stepSummary.sevenDayAverageSteps == nil)
        #expect(tip.stepSummary.sevenDaySampleCount == 0)
        #expect(tip.stepSummary.comparison == .missingToday)
    }

    @Test("Interrupted save preserves previous JSON data and rejects corrupted JSON")
    func interruptedSavePreservesPriorData() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessInterrupt-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let firstWorkout = WorkoutEntry(day: today, kind: .strength, durationMinutes: 40, createdAt: fixedDate)
        try store.saveWorkout(firstWorkout)

        // Make directory read-only to simulate an interrupted/failed atomic write
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: tempDir.path)
        let secondWorkout = WorkoutEntry(day: today, kind: .cardio, durationMinutes: 25, createdAt: fixedDate)
        #expect(throws: FitnessError.self) {
            try store.saveWorkout(secondWorkout)
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
        #expect(try store.loadWorkouts() == [firstWorkout])

        // Partial/truncated JSON on disk throws storageReadFailed instead of crashing or dropping data silently
        let workoutsURL = tempDir.appendingPathComponent("workouts.json")
        try Data("[{\"id\":".utf8).write(to: workoutsURL)
        #expect(throws: FitnessError.self) {
            _ = try store.loadWorkouts()
        }
    }

    // MARK: - T18 Performance Backend

    @Test("LocalJSONStore loadCheckIns returns all check-ins and recreates deleted directory on write")
    func loadCheckInsAndDirectoryRecreation() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessCheckIns-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        #expect(try store.loadCheckIns().isEmpty)

        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let first = DailyCheckIn(day: yesterday, status: .fine, updatedAt: fixedDate)
        let second = DailyCheckIn(day: today, status: .painOrUnwell, updatedAt: fixedDate)
        try store.saveCheckIn(first)
        try store.saveCheckIn(second)

        let loaded = try store.loadCheckIns()
        #expect(loaded == [first, second])

        let fileValues = try tempDir.appendingPathComponent("check_ins.json").resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(fileValues.isExcludedFromBackup == true)

        // Delete directory and verify next write recreates it and excludes from backup
        try FileManager.default.removeItem(at: tempDir)
        #expect(FileManager.default.fileExists(atPath: tempDir.path) == false)

        try store.saveWeighIn(WeighInEntry(day: today, weightKg: 70.0, enteredUnit: .kg))
        #expect(FileManager.default.fileExists(atPath: tempDir.path) == true)
        let recreatedDirValues = try tempDir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(recreatedDirValues.isExcludedFromBackup == true)
    }

    @Test("DailyTipService loadTemplateTip returns context without calling reasonGenerator")
    func loadTemplateTipSkipsReasonGeneratorAndReturnsContext() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessTemplateTip-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        let profile = UserProfile(age: 30, weightKg: 72, updatedAt: fixedDate)
        try store.saveProfile(profile)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let workout = WorkoutEntry(day: yesterday, kind: .strength, durationMinutes: 35, createdAt: fixedDate)
        try store.saveWorkout(workout)

        let snapshot = makeSnapshot(todaySteps: 6000, prevSteps: Array(repeating: 5500, count: 7))
        let spy = SpyActivityDataSource(snapshot: snapshot)
        let failingGen = FailingReasonGenerator()
        let service = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: spy,
            reasonGenerator: failingGen,
            templateGenerator: MockTemplateReasonGenerator()
        )

        let result = try await service.loadTemplateTip(for: today)
        #expect(await failingGen.callCount == 0)
        #expect(result.tip.reason.source == .template)
        #expect(result.activitySnapshot == snapshot)
        #expect(result.reasonInput?.matchedRule == .singleRecentWorkout)
        #expect(result.workouts == [workout])
        #expect(result.profile == profile)
        #expect(await spy.events == ["requestAuthorizationIfNeeded", "fetchSnapshot"])
    }

    @Test("DailyTipService loadWorkoutPlanOnly skips reasonGenerator, activitySource, and template_history.json")
    func loadWorkoutPlanOnlySkipsReasonAndTemplateHistory() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FitnessPlanOnly-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalJSONStore(directoryURL: tempDir, todayProvider: { today }, calendar: calendar)
        try store.saveProfile(UserProfile(age: 28, weightKg: 68))

        let snapshot = makeSnapshot(todaySteps: 5000, prevSteps: Array(repeating: 5000, count: 7))
        let spy = SpyActivityDataSource(snapshot: snapshot)
        let failingGen = FailingReasonGenerator()
        let service = DailyTipService(
            store: store,
            milestone2Store: store,
            activitySource: spy,
            reasonGenerator: failingGen,
            templateGenerator: MockTemplateReasonGenerator()
        )

        let plan = try await service.loadWorkoutPlanOnly(for: today)
        #expect(plan != nil)
        #expect(plan?.exercises.isEmpty == false)
        #expect(await failingGen.callCount == 0)
        #expect(await spy.events.isEmpty)
        let historyURL = tempDir.appendingPathComponent("template_history.json")
        #expect(FileManager.default.fileExists(atPath: historyURL.path) == false)

        // Matches loadDailyTip(for:).workoutPlan
        let fullTip = try await service.loadDailyTip(for: today)
        #expect(plan == fullTip.workoutPlan)
    }
}
