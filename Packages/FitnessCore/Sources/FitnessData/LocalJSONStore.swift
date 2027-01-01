import Foundation
import FitnessContracts

public final class LocalJSONStore: LocalStore, Milestone2Store, Milestone3Store, @unchecked Sendable {
    private let directoryURL: URL
    private let todayProvider: @Sendable () -> LocalDay
    private let calendar: Calendar
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var hasPreparedDirectory = false

    private enum FileName {
        static let workouts = "workouts.json"
        static let checkIns = "check_ins.json"
        static let weighIns = "weigh_ins.json"
        static let profile = "profile.json"
        static let goals = "goals.json"
        static let workoutFeedback = "workout_feedback.json"
        static let progressionState = "progression_state.json"
        static let templateHistory = "template_history.json"
        static let schemaVersion = "schema_version.json"
        static let moveGoals = "move_goals.json"
        static let pauseState = "pause_state.json"
        static let appSecurity = "app_security.json"
        static let activityHistory = "activity_history.json"
        static let awards = "awards.json"
        static let summaryPreferences = "summary_preferences.json"
        static let routes = "routes.json"
        static let heartRateLogs = "heart_rate_logs.json"
    }

    public init(
        directoryURL: URL? = nil,
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) },
        calendar: Calendar = .current
    ) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directoryURL = appSupport.appendingPathComponent("FitnessApp", isDirectory: true)
        }
        self.todayProvider = todayProvider
        self.calendar = calendar

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    // MARK: - Workouts

    public func loadWorkouts() throws -> [WorkoutEntry] {
        try lock.withLock {
            try readArray(from: FileName.workouts)
        }
    }

    public func saveWorkout(_ entry: WorkoutEntry) throws {
        guard (1...300).contains(entry.durationMinutes) else {
            throw FitnessError.invalidWorkoutDuration(minutes: entry.durationMinutes)
        }
        let today = todayProvider()
        let earliest = today.adding(days: -7, calendar: calendar)
        guard entry.day >= earliest && entry.day <= today else {
            throw FitnessError.workoutDateOutOfRange(day: entry.day)
        }

        try lock.withLock {
            var entries: [WorkoutEntry] = try readArray(from: FileName.workouts)
            entries.append(entry)
            try writeArray(entries, to: FileName.workouts)
        }
    }

    public func deleteWorkout(id: UUID) throws {
        try lock.withLock {
            var entries: [WorkoutEntry] = try readArray(from: FileName.workouts)
            let originalCount = entries.count
            entries.removeAll { $0.id == id }
            guard entries.count < originalCount else {
                throw FitnessError.entryNotFound(id: id)
            }
            try writeArray(entries, to: FileName.workouts)
        }
    }

    // MARK: - Check-Ins

    public func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn? {
        try lock.withLock {
            let entries: [DailyCheckIn] = try readArray(from: FileName.checkIns)
            return entries.first { $0.day == day }
        }
    }

    public func loadCheckIns() throws -> [DailyCheckIn] {
        try lock.withLock {
            try readArray(from: FileName.checkIns)
        }
    }

    public func saveCheckIn(_ checkIn: DailyCheckIn) throws {
        try lock.withLock {
            var entries: [DailyCheckIn] = try readArray(from: FileName.checkIns)
            entries.removeAll { $0.day == checkIn.day }
            entries.append(checkIn)
            try writeArray(entries, to: FileName.checkIns)
        }
    }

    public func clearCheckIn(for day: LocalDay) throws {
        try lock.withLock {
            var entries: [DailyCheckIn] = try readArray(from: FileName.checkIns)
            let originalCount = entries.count
            entries.removeAll { $0.day == day }
            if entries.count < originalCount {
                try writeArray(entries, to: FileName.checkIns)
            }
        }
    }

    // MARK: - Weigh-Ins

    public func loadWeighIns() throws -> [WeighInEntry] {
        try lock.withLock {
            try readArray(from: FileName.weighIns)
        }
    }

    public func saveWeighIn(_ entry: WeighInEntry) throws {
        guard entry.weightKg.isFinite && entry.weightKg > 0 else {
            throw FitnessError.invalidWeight(weightKg: entry.weightKg)
        }

        try lock.withLock {
            var entries: [WeighInEntry] = try readArray(from: FileName.weighIns)
            entries.append(entry)
            try writeArray(entries, to: FileName.weighIns)
        }
    }

    public func deleteWeighIn(id: UUID) throws {
        try lock.withLock {
            var entries: [WeighInEntry] = try readArray(from: FileName.weighIns)
            let originalCount = entries.count
            entries.removeAll { $0.id == id }
            guard entries.count < originalCount else {
                throw FitnessError.entryNotFound(id: id)
            }
            try writeArray(entries, to: FileName.weighIns)
        }
    }

    // MARK: - Profile & Goals (Milestone 2)

    public func loadProfile() throws -> UserProfile? {
        try lock.withLock {
            try readValue(from: FileName.profile)
        }
    }

    public func saveProfile(_ profile: UserProfile) throws {
        guard (18...120).contains(profile.age) else {
            throw FitnessError.invalidAge(age: profile.age)
        }
        guard profile.weightKg.isFinite && profile.weightKg > 0 else {
            throw FitnessError.invalidWeight(weightKg: profile.weightKg)
        }

        try lock.withLock {
            try writeValue(profile, to: FileName.profile)
        }
    }

    public func loadGoals() throws -> UserGoals {
        try lock.withLock {
            try readValue(from: FileName.goals) ?? UserGoals.default()
        }
    }

    public func saveGoals(_ goals: UserGoals) throws {
        guard (1...7).contains(goals.weeklyWorkoutTarget) else {
            throw FitnessError.invalidWeeklyTarget(target: goals.weeklyWorkoutTarget)
        }
        guard (1000...30000).contains(goals.dailyStepGoal) else {
            throw FitnessError.invalidDailyStepGoal(steps: goals.dailyStepGoal)
        }

        try lock.withLock {
            try writeValue(goals, to: FileName.goals)
        }
    }

    // MARK: - Feedback, Progression, Template History & Schema (Milestone 2)

    public func loadFeedback() throws -> [WorkoutFeedback] {
        try lock.withLock {
            try readArray(from: FileName.workoutFeedback)
        }
    }

    public func saveFeedback(_ feedback: WorkoutFeedback) throws {
        try lock.withLock {
            var entries: [WorkoutFeedback] = try readArray(from: FileName.workoutFeedback)
            entries.append(feedback)
            try writeValue(entries, to: FileName.workoutFeedback)
        }
    }

    public func loadProgressionState() throws -> ProgressionState {
        try lock.withLock {
            try readValue(from: FileName.progressionState) ?? ProgressionState.initial()
        }
    }

    public func saveProgressionState(_ state: ProgressionState) throws {
        try lock.withLock {
            try writeValue(state, to: FileName.progressionState)
        }
    }

    public func loadTemplateHistory() throws -> TemplateHistory {
        try lock.withLock {
            try readValue(from: FileName.templateHistory) ?? TemplateHistory()
        }
    }

    public func saveTemplateHistory(_ history: TemplateHistory) throws {
        try lock.withLock {
            try writeValue(history, to: FileName.templateHistory)
        }
    }

    public func loadSchemaMetadata() throws -> SchemaMetadata? {
        try lock.withLock {
            try readValue(from: FileName.schemaVersion)
        }
    }

    public func saveSchemaMetadata(_ metadata: SchemaMetadata) throws {
        try lock.withLock {
            try writeValue(metadata, to: FileName.schemaVersion)
        }
    }

    // MARK: - Milestone 3 Store

    public func loadMoveGoals() throws -> MoveGoals {
        try lock.withLock {
            try readValue(from: FileName.moveGoals) ?? MoveGoals.default()
        }
    }

    public func saveMoveGoals(_ goals: MoveGoals) throws {
        guard MoveGoals.allowedRange.contains(goals.defaultDailyKcal) else {
            throw FitnessError.invalidMoveGoal(kcal: goals.defaultDailyKcal)
        }
        for kcal in goals.weekdayOverrides.values {
            guard MoveGoals.allowedRange.contains(kcal) else {
                throw FitnessError.invalidMoveGoal(kcal: kcal)
            }
        }
        try lock.withLock {
            try writeValue(goals, to: FileName.moveGoals)
        }
    }

    public func loadPauseState() throws -> PauseState {
        try lock.withLock {
            try readValue(from: FileName.pauseState) ?? PauseState.active()
        }
    }

    public func savePauseState(_ state: PauseState) throws {
        if let from = state.pausedFromDay, let until = state.pausedUntilDay, from > until {
            throw FitnessError.invalidPauseRange
        }
        try lock.withLock {
            try writeValue(state, to: FileName.pauseState)
        }
    }

    public func loadSecuritySettings() throws -> AppSecuritySettings {
        try lock.withLock {
            try readValue(from: FileName.appSecurity) ?? AppSecuritySettings.default()
        }
    }

    public func saveSecuritySettings(_ settings: AppSecuritySettings) throws {
        try lock.withLock {
            try writeValue(settings, to: FileName.appSecurity)
        }
    }

    public func loadActivityHistory() throws -> [DailyHistoryRecord] {
        try lock.withLock {
            try readArray(from: FileName.activityHistory)
        }
    }

    public func saveActivityHistory(_ records: [DailyHistoryRecord]) throws {
        try lock.withLock {
            try writeArray(records, to: FileName.activityHistory)
        }
    }

    public func loadAwards() throws -> [AwardItem] {
        try lock.withLock {
            try readArray(from: FileName.awards)
        }
    }

    public func saveAwards(_ awards: [AwardItem]) throws {
        try lock.withLock {
            try writeArray(awards, to: FileName.awards)
        }
    }

    public func loadSummaryPreferences() throws -> SummaryPreferences {
        try lock.withLock {
            try readValue(from: FileName.summaryPreferences) ?? SummaryPreferences.default
        }
    }

    public func saveSummaryPreferences(_ prefs: SummaryPreferences) throws {
        try lock.withLock {
            try writeValue(prefs, to: FileName.summaryPreferences)
        }
    }

    public func loadRoutes() throws -> [WorkoutRoute] {
        try lock.withLock {
            try readArray(from: FileName.routes)
        }
    }

    public func saveRoute(_ route: WorkoutRoute) throws {
        try lock.withLock {
            var routes: [WorkoutRoute] = try readArray(from: FileName.routes)
            routes.removeAll { $0.id == route.id }
            routes.append(route)
            try writeArray(routes, to: FileName.routes)
        }
    }

    public func loadHeartRateLogs() throws -> [WorkoutHeartRateLog] {
        try lock.withLock {
            try readArray(from: FileName.heartRateLogs)
        }
    }

    public func saveHeartRateLog(_ log: WorkoutHeartRateLog) throws {
        try lock.withLock {
            var logs: [WorkoutHeartRateLog] = try readArray(from: FileName.heartRateLogs)
            logs.removeAll { $0.id == log.id }
            logs.append(log)
            try writeArray(logs, to: FileName.heartRateLogs)
        }
    }

    // MARK: - File I/O

    private func readArray<T: Decodable>(from fileName: String) throws -> [T] {
        try readValue(from: fileName) ?? []
    }

    private func readValue<T: Decodable>(from fileName: String) throws -> T? {
        let url = directoryURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(T.self, from: data)
        } catch {
            throw FitnessError.storageReadFailed(fileName: fileName, detail: error.localizedDescription)
        }
    }

    private func writeArray<T: Encodable>(_ items: [T], to fileName: String) throws {
        try writeValue(items, to: fileName)
    }

    private func ensureDirectory() throws {
        if hasPreparedDirectory && FileManager.default.fileExists(atPath: directoryURL.path) {
            return
        }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        #if os(iOS)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: directoryURL.path
        )
        #endif
        var mutableDir = directoryURL
        var dirResourceValues = URLResourceValues()
        dirResourceValues.isExcludedFromBackup = true
        try mutableDir.setResourceValues(dirResourceValues)
        hasPreparedDirectory = true
    }

    private func writeValue<T: Encodable>(_ value: T, to fileName: String) throws {
        let url = directoryURL.appendingPathComponent(fileName)
        do {
            try ensureDirectory()

            let data = try encoder.encode(value)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: [.atomic])
            #endif
            var mutableFileURL = url
            var fileResourceValues = URLResourceValues()
            fileResourceValues.isExcludedFromBackup = true
            try mutableFileURL.setResourceValues(fileResourceValues)
        } catch {
            throw FitnessError.storageWriteFailed(fileName: fileName, detail: error.localizedDescription)
        }
    }
}
