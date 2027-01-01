import Foundation

// MARK: - LocalDay

public struct LocalDay: Sendable, Equatable, Hashable, Codable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func from(_ date: Date, calendar: Calendar = .current) -> LocalDay {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return LocalDay(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    public var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func adding(days: Int, calendar: Calendar = .current) -> LocalDay {
        guard let date = toDate(calendar: calendar),
              let shifted = calendar.date(byAdding: .day, value: days, to: date) else {
            return self
        }
        return LocalDay.from(shifted, calendar: calendar)
    }

    public func toDate(calendar: Calendar = .current) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components)
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        let parts = raw.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid LocalDay ISO string: \(raw)"
            )
        }
        self.init(year: y, month: m, day: d)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }
}

// MARK: - Activity

public struct DailyActivity: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let steps: Int?
    public let distanceMeters: Double?
    public let activeEnergyBurnedKcal: Double?
    public let workoutIntervals: [DateInterval]

    public init(
        day: LocalDay,
        steps: Int?,
        distanceMeters: Double?,
        activeEnergyBurnedKcal: Double? = nil,
        workoutIntervals: [DateInterval] = []
    ) {
        self.day = day
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.activeEnergyBurnedKcal = activeEnergyBurnedKcal
        self.workoutIntervals = workoutIntervals
    }

    private enum CodingKeys: String, CodingKey {
        case day, steps, distanceMeters, activeEnergyBurnedKcal, workoutIntervals
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.day = try container.decode(LocalDay.self, forKey: .day)
        self.steps = try container.decodeIfPresent(Int.self, forKey: .steps)
        self.distanceMeters = try container.decodeIfPresent(Double.self, forKey: .distanceMeters)
        self.activeEnergyBurnedKcal = try container.decodeIfPresent(Double.self, forKey: .activeEnergyBurnedKcal)
        self.workoutIntervals = try container.decodeIfPresent([DateInterval].self, forKey: .workoutIntervals) ?? []
    }
}

public enum ActivitySourceKind: String, Sendable, Codable {
    case healthKit
    case fake
}

public struct ActivitySnapshot: Sendable, Equatable, Codable {
    public let today: DailyActivity
    public let previousSevenDays: [DailyActivity]
    public let sourceKind: ActivitySourceKind

    public init(today: DailyActivity, previousSevenDays: [DailyActivity], sourceKind: ActivitySourceKind) {
        self.today = today
        self.previousSevenDays = previousSevenDays
        self.sourceKind = sourceKind
    }
}

// MARK: - Workouts

public enum WorkoutKind: String, Sendable, Codable, CaseIterable, Identifiable {
    case strength
    case cardio
    case sport
    case walk
    case run
    case cycle
    case other

    public var id: String { rawValue }
}

public struct WorkoutEntry: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let day: LocalDay
    public let kind: WorkoutKind
    public let durationMinutes: Int
    public let otherNote: String?
    public let createdAt: Date
    public let startTime: Date?
    public let routeId: UUID?
    public let distanceMeters: Double?
    public let averageHeartRateBpm: Int?
    public let maxHeartRateBpm: Int?

    public init(
        id: UUID = UUID(),
        day: LocalDay,
        kind: WorkoutKind,
        durationMinutes: Int,
        otherNote: String? = nil,
        createdAt: Date = Date(),
        startTime: Date? = nil,
        routeId: UUID? = nil,
        distanceMeters: Double? = nil,
        averageHeartRateBpm: Int? = nil,
        maxHeartRateBpm: Int? = nil
    ) {
        self.id = id
        self.day = day
        self.kind = kind
        self.durationMinutes = durationMinutes
        self.otherNote = otherNote
        self.createdAt = createdAt
        self.startTime = startTime
        self.routeId = routeId
        self.distanceMeters = distanceMeters
        self.averageHeartRateBpm = averageHeartRateBpm
        self.maxHeartRateBpm = maxHeartRateBpm
    }
}

// MARK: - Check-Ins

public enum WellbeingStatus: String, Sendable, Codable {
    case fine
    case painOrUnwell
}

public struct DailyCheckIn: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let status: WellbeingStatus
    public let updatedAt: Date

    public init(day: LocalDay, status: WellbeingStatus, updatedAt: Date = Date()) {
        self.day = day
        self.status = status
        self.updatedAt = updatedAt
    }
}

// MARK: - Weigh-Ins

public enum WeightUnit: String, Sendable, Codable, CaseIterable, Identifiable {
    case kg
    case lb

    public var id: String { rawValue }
}

public struct WeighInEntry: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let day: LocalDay
    public let weightKg: Double
    public let enteredUnit: WeightUnit
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        day: LocalDay,
        weightKg: Double,
        enteredUnit: WeightUnit,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.day = day
        self.weightKg = weightKg
        self.enteredUnit = enteredUnit
        self.createdAt = createdAt
    }
}

// MARK: - Profile & Goals (Milestone 2)

public enum ExperienceLevel: String, Sendable, Codable, CaseIterable, Identifiable {
    case new
    case some
    case regular
    case other

    public var id: String { rawValue }

    // Start values are UNREVIEWED until a qualified trainer reviews them.
    public var startingSets: Int { 2 }

    public var startingReps: Int {
        switch self {
        case .new, .other: return 8
        case .some: return 10
        case .regular: return 12
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if raw == "beginner" {
            self = .new
            return
        }
        guard let decoded = ExperienceLevel(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown ExperienceLevel: \(raw)"
            )
        }
        self = decoded
    }
}

public enum EquipmentAccess: String, Sendable, Codable, CaseIterable, Identifiable {
    case gym
    case homeNoEquipment
    case other

    public var id: String { rawValue }
}

public enum WorkoutFocus: String, Sendable, Codable, CaseIterable, Identifiable {
    case fullBodyStrength
    case mobilityAndStretch
    case cardioAndConditioning
    case balancedMix

    public var id: String { rawValue }
}

public enum WorkoutPlanSelector {
    public static func targetExerciseCount(minutesPerSession: Int?) -> Int {
        switch minutesPerSession ?? 30 {
        case ...15: return 3
        case 16...20: return 4
        case 21...30: return 5
        default: return 6
        }
    }

    public static func selectExercises(
        from eligible: [ExerciseItem],
        focus: WorkoutFocus,
        limit: Int,
        preferEquipmentStrength: Bool = false
    ) -> [ExerciseItem] {
        guard eligible.count > limit else { return eligible }
        let strength = eligible.filter { $0.category == .strength }
        let strengthOrdered = preferEquipmentStrength
            ? strength.filter { $0.equipment != .none } + strength.filter { $0.equipment == .none }
            : strength
        let cardio = eligible.filter { $0.category == .cardio }
        let mobility = eligible.filter { $0.category == .stretching || $0.category == .yoga }

        let ordered: [ExerciseItem]
        switch focus {
        case .fullBodyStrength:
            ordered = strengthOrdered + cardio + mobility
        case .mobilityAndStretch:
            ordered = mobility + strengthOrdered + cardio
        case .cardioAndConditioning:
            ordered = cardio + strengthOrdered + mobility
        case .balancedMix:
            var interleaved: [ExerciseItem] = []
            let maxLen = max(strengthOrdered.count, max(cardio.count, mobility.count))
            for i in 0..<maxLen {
                if i < strengthOrdered.count { interleaved.append(strengthOrdered[i]) }
                if i < cardio.count { interleaved.append(cardio[i]) }
                if i < mobility.count { interleaved.append(mobility[i]) }
            }
            ordered = interleaved
        }
        return Array(ordered.prefix(limit))
    }
}

public enum EquipmentItem: String, Sendable, Codable, CaseIterable, Identifiable, Hashable {
    case none
    case dumbbells
    case resistanceBand
    case stabilityBall
    case kettlebell

    public var id: String { rawValue }
}

public enum ExerciseCategory: String, Sendable, Codable, CaseIterable, Identifiable, Hashable {
    case strength
    case stretching
    case yoga
    case cardio

    public var id: String { rawValue }
}

public enum MovementLimit: String, Sendable, Codable, CaseIterable, Identifiable {
    case knee
    case lowerBack
    case shoulder
    case otherOrUnsure

    public var id: String { rawValue }
}

public enum OptionalGender: String, Sendable, Codable, CaseIterable, Identifiable {
    case woman
    case man
    case nonBinary
    case preferNotToSay
    case other

    public var id: String { rawValue }
}

public struct UserProfile: Sendable, Equatable, Codable {
    public let age: Int
    public let weightKg: Double
    public let experienceLevel: ExperienceLevel
    public let experienceOtherText: String?
    public let equipment: EquipmentAccess
    public let availableEquipment: Set<EquipmentItem>
    public let equipmentOtherText: String?
    public let movementLimits: Set<MovementLimit>
    public let movementLimitOtherText: String?
    public let gender: OptionalGender?
    public let genderOtherText: String?
    public let workoutFocus: WorkoutFocus?
    public let minutesPerSession: Int?
    public let hasCompletedOnboarding: Bool
    public let updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case age
        case weightKg
        case experienceLevel
        case experienceOtherText
        case equipment
        case availableEquipment
        case equipmentOtherText
        case movementLimits
        case movementLimitOtherText
        case gender
        case genderOtherText
        case workoutFocus
        case minutesPerSession
        case hasCompletedOnboarding
        case updatedAt
    }

    public init(
        age: Int,
        weightKg: Double,
        experienceLevel: ExperienceLevel = .new,
        experienceOtherText: String? = nil,
        equipment: EquipmentAccess = .homeNoEquipment,
        availableEquipment: Set<EquipmentItem> = [.none],
        equipmentOtherText: String? = nil,
        movementLimits: Set<MovementLimit> = [],
        movementLimitOtherText: String? = nil,
        gender: OptionalGender? = nil,
        genderOtherText: String? = nil,
        workoutFocus: WorkoutFocus? = nil,
        minutesPerSession: Int? = nil,
        hasCompletedOnboarding: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.age = age
        self.weightKg = weightKg
        self.experienceLevel = experienceLevel
        self.experienceOtherText = experienceOtherText
        self.equipment = equipment
        self.availableEquipment = availableEquipment.isEmpty ? [.none] : availableEquipment
        self.equipmentOtherText = equipmentOtherText
        self.movementLimits = movementLimits
        self.movementLimitOtherText = movementLimitOtherText
        self.gender = gender
        self.genderOtherText = genderOtherText
        self.workoutFocus = workoutFocus
        self.minutesPerSession = minutesPerSession
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.age = try container.decode(Int.self, forKey: .age)
        self.weightKg = try container.decode(Double.self, forKey: .weightKg)
        self.experienceLevel = try container.decodeIfPresent(ExperienceLevel.self, forKey: .experienceLevel) ?? .new
        self.experienceOtherText = try container.decodeIfPresent(String.self, forKey: .experienceOtherText)
        self.equipment = try container.decodeIfPresent(EquipmentAccess.self, forKey: .equipment) ?? .homeNoEquipment
        let decodedEquipment = try container.decodeIfPresent(Set<EquipmentItem>.self, forKey: .availableEquipment) ?? [.none]
        self.availableEquipment = decodedEquipment.isEmpty ? [.none] : decodedEquipment
        self.equipmentOtherText = try container.decodeIfPresent(String.self, forKey: .equipmentOtherText)
        self.movementLimits = try container.decodeIfPresent(Set<MovementLimit>.self, forKey: .movementLimits) ?? []
        self.movementLimitOtherText = try container.decodeIfPresent(String.self, forKey: .movementLimitOtherText)
        self.gender = try container.decodeIfPresent(OptionalGender.self, forKey: .gender)
        self.genderOtherText = try container.decodeIfPresent(String.self, forKey: .genderOtherText)
        self.workoutFocus = try container.decodeIfPresent(WorkoutFocus.self, forKey: .workoutFocus)
        self.minutesPerSession = try container.decodeIfPresent(Int.self, forKey: .minutesPerSession)
        self.hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? true
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

public struct UserGoals: Sendable, Equatable, Codable {
    public let weeklyWorkoutTarget: Int
    public let dailyStepGoal: Int
    public let isUserCustomized: Bool
    public let updatedAt: Date

    public init(
        weeklyWorkoutTarget: Int,
        dailyStepGoal: Int,
        isUserCustomized: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.dailyStepGoal = dailyStepGoal
        self.isUserCustomized = isUserCustomized
        self.updatedAt = updatedAt
    }

    public static func `default`(updatedAt: Date = Date()) -> UserGoals {
        UserGoals(
            weeklyWorkoutTarget: 2,
            dailyStepGoal: 7000,
            isUserCustomized: false,
            updatedAt: updatedAt
        )
    }
}

// MARK: - Exercise Library & Workout Plan (Milestone 2)

public struct ExerciseItem: Sendable, Equatable, Codable, Identifiable {
    public let id: String
    public let name: String
    public let sourceURL: URL
    public let category: ExerciseCategory
    public let equipment: EquipmentItem
    public let shortCue: String
    public let steps: [String]
    public let safetyNote: String
    public let isTimedHold: Bool
    public let defaultDurationSeconds: Int?
    public let excludedBy: Set<MovementLimit>
    public let exclusionReason: String?

    public var usesTimer: Bool {
        isTimedHold || category == .stretching || category == .yoga
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case sourceURL
        case category
        case equipment
        case shortCue
        case steps
        case safetyNote
        case isTimedHold
        case defaultDurationSeconds
        case excludedBy
        case exclusionReason
    }

    public init(
        id: String,
        name: String,
        sourceURL: URL,
        category: ExerciseCategory = .strength,
        equipment: EquipmentItem = .none,
        shortCue: String,
        steps: [String] = [],
        safetyNote: String = "",
        isTimedHold: Bool = false,
        defaultDurationSeconds: Int? = nil,
        excludedBy: Set<MovementLimit>,
        exclusionReason: String?
    ) {
        self.id = id
        self.name = name
        self.sourceURL = sourceURL
        self.category = category
        self.equipment = equipment
        self.shortCue = shortCue
        self.steps = steps
        self.safetyNote = safetyNote
        self.isTimedHold = isTimedHold
        self.defaultDurationSeconds = defaultDurationSeconds
        self.excludedBy = excludedBy
        self.exclusionReason = exclusionReason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.sourceURL = try container.decode(URL.self, forKey: .sourceURL)
        self.category = try container.decodeIfPresent(ExerciseCategory.self, forKey: .category) ?? .strength
        self.equipment = try container.decodeIfPresent(EquipmentItem.self, forKey: .equipment) ?? .none
        self.shortCue = try container.decode(String.self, forKey: .shortCue)
        self.steps = try container.decodeIfPresent([String].self, forKey: .steps) ?? []
        self.safetyNote = try container.decodeIfPresent(String.self, forKey: .safetyNote) ?? ""
        self.isTimedHold = try container.decodeIfPresent(Bool.self, forKey: .isTimedHold) ?? false
        self.defaultDurationSeconds = try container.decodeIfPresent(Int.self, forKey: .defaultDurationSeconds)
        self.excludedBy = try container.decodeIfPresent(Set<MovementLimit>.self, forKey: .excludedBy) ?? []
        self.exclusionReason = try container.decodeIfPresent(String.self, forKey: .exclusionReason)
    }
}

public struct PrescribedExercise: Sendable, Equatable, Codable, Identifiable {
    public var id: String { exercise.id }
    public let exercise: ExerciseItem
    public let sets: Int
    public let reps: Int
    public let targetRIRMin: Int
    public let targetRIRMax: Int

    // UNREVIEWED isometric hold duration mapping for timed holds (15s at level 8 .. 50s at level 15).
    public var holdSeconds: Int {
        max(15, 15 + (reps - 8) * 5)
    }

    public init(
        exercise: ExerciseItem,
        sets: Int,
        reps: Int,
        targetRIRMin: Int = 2,
        targetRIRMax: Int = 3
    ) {
        self.exercise = exercise
        self.sets = sets
        self.reps = reps
        self.targetRIRMin = targetRIRMin
        self.targetRIRMax = targetRIRMax
    }
}

public struct WorkoutPlan: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let exercises: [PrescribedExercise]
    public let targetRIRLabel: String
    public let sourceNote: String

    public init(
        day: LocalDay,
        exercises: [PrescribedExercise],
        targetRIRLabel: String = "2-3 RIR",
        sourceNote: String
    ) {
        self.day = day
        self.exercises = exercises
        self.targetRIRLabel = targetRIRLabel
        self.sourceNote = sourceNote
    }
}

// MARK: - Feedback, Progression & Migration (Milestone 2)

public enum WorkoutFeedbackRating: String, Sendable, Codable, CaseIterable, Identifiable {
    case tooEasy
    case justRight
    case tooHard
    case pain

    public var id: String { rawValue }
}

public struct WorkoutFeedback: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let workoutId: UUID
    public let day: LocalDay
    public let rating: WorkoutFeedbackRating
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        workoutId: UUID,
        day: LocalDay,
        rating: WorkoutFeedbackRating,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.workoutId = workoutId
        self.day = day
        self.rating = rating
        self.createdAt = createdAt
    }
}

public struct ProgressionSuggestion: Sendable, Equatable, Codable {
    public let sets: Int
    public let reps: Int

    public init(sets: Int, reps: Int) {
        self.sets = sets
        self.reps = reps
    }
}

public struct ProgressionState: Sendable, Equatable, Codable {
    public let sets: Int
    public let reps: Int
    public let isPausedForPain: Bool
    public let painHoldSinceDay: LocalDay?
    public let isPausedForTooHard: Bool
    public let tooHardHoldSinceDay: LocalDay?
    public let pendingSuggestion: ProgressionSuggestion?
    public let updatedAt: Date

    public init(
        sets: Int,
        reps: Int,
        isPausedForPain: Bool,
        painHoldSinceDay: LocalDay?,
        isPausedForTooHard: Bool = false,
        tooHardHoldSinceDay: LocalDay? = nil,
        pendingSuggestion: ProgressionSuggestion? = nil,
        updatedAt: Date = Date()
    ) {
        self.sets = sets
        self.reps = reps
        self.isPausedForPain = isPausedForPain
        self.painHoldSinceDay = painHoldSinceDay
        self.isPausedForTooHard = isPausedForTooHard
        self.tooHardHoldSinceDay = tooHardHoldSinceDay
        self.pendingSuggestion = pendingSuggestion
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sets = try container.decode(Int.self, forKey: .sets)
        reps = try container.decode(Int.self, forKey: .reps)
        isPausedForPain = try container.decode(Bool.self, forKey: .isPausedForPain)
        painHoldSinceDay = try container.decodeIfPresent(LocalDay.self, forKey: .painHoldSinceDay)
        isPausedForTooHard = try container.decodeIfPresent(Bool.self, forKey: .isPausedForTooHard) ?? false
        tooHardHoldSinceDay = try container.decodeIfPresent(LocalDay.self, forKey: .tooHardHoldSinceDay)
        pendingSuggestion = try container.decodeIfPresent(ProgressionSuggestion.self, forKey: .pendingSuggestion)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    public static func initial(
        experience: ExperienceLevel = .new,
        updatedAt: Date = Date()
    ) -> ProgressionState {
        ProgressionState(
            sets: experience.startingSets,
            reps: experience.startingReps,
            isPausedForPain: false,
            painHoldSinceDay: nil,
            isPausedForTooHard: false,
            tooHardHoldSinceDay: nil,
            pendingSuggestion: nil,
            updatedAt: updatedAt
        )
    }
}

public struct TemplateHistory: Sendable, Equatable, Codable {
    public var recentIdsBySituation: [String: [String]]

    public init(recentIdsBySituation: [String: [String]] = [:]) {
        self.recentIdsBySituation = recentIdsBySituation
    }
}

public struct SchemaMetadata: Sendable, Equatable, Codable {
    public let schemaVersion: Int
    public let migratedAt: Date?

    public init(schemaVersion: Int, migratedAt: Date?) {
        self.schemaVersion = schemaVersion
        self.migratedAt = migratedAt
    }
}

// MARK: - Recommendations

public enum RecommendationAction: String, Sendable, Codable {
    case rest
    case workout
    case walk
}

public enum MatchedRule: String, Sendable, Codable {
    case safetyHold
    case painFeedbackHold
    case movementLimitHold
    case tooHardFloorHold
    case twoConsecutiveWorkoutDays
    case workedOutToday
    case weeklyTargetMet
    case noEligibleExercises
    case noRecentWorkout
    case singleRecentWorkout
}

public enum StepComparison: Sendable, Equatable, Codable {
    case missingToday
    case missingAverage
    case nearAverage(deltaSteps: Int, percentDiff: Int?)
    case belowAverage(deltaSteps: Int, percentDiff: Int?)
    case aboveAverage(deltaSteps: Int, percentDiff: Int?)
}

public struct StepSummary: Sendable, Equatable, Codable {
    public let todaySteps: Int?
    public let todayDistanceMeters: Double?
    public let sevenDayAverageSteps: Int?
    public let sevenDaySampleCount: Int
    public let comparison: StepComparison

    public init(
        todaySteps: Int?,
        todayDistanceMeters: Double?,
        sevenDayAverageSteps: Int?,
        sevenDaySampleCount: Int,
        comparison: StepComparison
    ) {
        self.todaySteps = todaySteps
        self.todayDistanceMeters = todayDistanceMeters
        self.sevenDayAverageSteps = sevenDayAverageSteps
        self.sevenDaySampleCount = sevenDaySampleCount
        self.comparison = comparison
    }
}

public enum ReasonSource: String, Sendable, Codable {
    case safetyStatic
    case deterministicFallback
    case template
    case onDeviceModel
}

public struct ReasonInput: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let action: RecommendationAction
    public let matchedRule: MatchedRule
    public let workedOutYesterday: Bool
    public let workedOutTwoDaysAgo: Bool
    public let stepSummary: StepSummary
    public let allowedNumbers: Set<Int>
    public let weeklyWorkoutsCompleted: Int
    public let weeklyWorkoutTarget: Int
    public let dailyStepGoal: Int
    public let isProfileComplete: Bool

    public init(
        day: LocalDay,
        action: RecommendationAction,
        matchedRule: MatchedRule,
        workedOutYesterday: Bool,
        workedOutTwoDaysAgo: Bool,
        stepSummary: StepSummary,
        allowedNumbers: Set<Int>,
        weeklyWorkoutsCompleted: Int = 0,
        weeklyWorkoutTarget: Int = 2,
        dailyStepGoal: Int = 7000,
        isProfileComplete: Bool = true
    ) {
        self.day = day
        self.action = action
        self.matchedRule = matchedRule
        self.workedOutYesterday = workedOutYesterday
        self.workedOutTwoDaysAgo = workedOutTwoDaysAgo
        self.stepSummary = stepSummary
        self.allowedNumbers = allowedNumbers
        self.weeklyWorkoutsCompleted = weeklyWorkoutsCompleted
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.dailyStepGoal = dailyStepGoal
        self.isProfileComplete = isProfileComplete
    }
}

public struct ReasonOutput: Sendable, Equatable, Codable {
    public let oneLineReason: String
    public let source: ReasonSource

    public init(oneLineReason: String, source: ReasonSource) {
        self.oneLineReason = oneLineReason
        self.source = source
    }
}

public struct DailyTip: Sendable, Equatable, Codable {
    public static let defaultDisclaimer = "No trainer or clinician has reviewed this app. Not a medical service."

    public let day: LocalDay
    public let action: RecommendationAction
    public let matchedRule: MatchedRule
    public let safetyMessage: String?
    public let reason: ReasonOutput
    public let stepSummary: StepSummary
    public let workedOutToday: Bool
    public let workedOutYesterday: Bool
    public let workedOutTwoDaysAgo: Bool
    public let activitySource: ActivitySourceKind
    public let workoutPlan: WorkoutPlan?
    public let weeklyWorkoutsCompleted: Int
    public let weeklyWorkoutTarget: Int
    public let dailyStepGoal: Int
    public let isProfileComplete: Bool
    public let isProgressionPausedForPain: Bool
    public let disclaimer: String

    public init(
        day: LocalDay,
        action: RecommendationAction,
        matchedRule: MatchedRule,
        safetyMessage: String?,
        reason: ReasonOutput,
        stepSummary: StepSummary,
        workedOutToday: Bool,
        workedOutYesterday: Bool,
        workedOutTwoDaysAgo: Bool,
        activitySource: ActivitySourceKind,
        workoutPlan: WorkoutPlan? = nil,
        weeklyWorkoutsCompleted: Int = 0,
        weeklyWorkoutTarget: Int = 2,
        dailyStepGoal: Int = 7000,
        isProfileComplete: Bool = true,
        isProgressionPausedForPain: Bool = false,
        disclaimer: String = DailyTip.defaultDisclaimer
    ) {
        self.day = day
        self.action = action
        self.matchedRule = matchedRule
        self.safetyMessage = safetyMessage
        self.reason = reason
        self.stepSummary = stepSummary
        self.workedOutToday = workedOutToday
        self.workedOutYesterday = workedOutYesterday
        self.workedOutTwoDaysAgo = workedOutTwoDaysAgo
        self.activitySource = activitySource
        self.workoutPlan = workoutPlan
        self.weeklyWorkoutsCompleted = weeklyWorkoutsCompleted
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.dailyStepGoal = dailyStepGoal
        self.isProfileComplete = isProfileComplete
        self.isProgressionPausedForPain = isProgressionPausedForPain
        self.disclaimer = disclaimer
    }
}

// MARK: - Errors

public enum FitnessError: LocalizedError, Sendable, Equatable, Codable {
    case invalidWorkoutDuration(minutes: Int)
    case invalidWeight(weightKg: Double)
    case workoutDateOutOfRange(day: LocalDay)
    case invalidAge(age: Int)
    case invalidWeeklyTarget(target: Int)
    case invalidDailyStepGoal(steps: Int)
    case invalidMoveGoal(kcal: Int)
    case invalidPauseRange
    case locationPermissionDenied
    case gpsWorkoutNotActive
    case bluetoothUnavailable
    case bluetoothPermissionDenied
    case migrationFailed(detail: String)
    case storageReadFailed(fileName: String, detail: String)
    case storageWriteFailed(fileName: String, detail: String)
    case entryNotFound(id: UUID)
    case healthDataUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidWorkoutDuration:
            return "Enter a duration between 1 and 300 minutes."
        case .invalidWeight:
            return "Enter a valid weight greater than 0."
        case .workoutDateOutOfRange:
            return "Workout date must be within the last 7 days."
        case .invalidAge:
            return "This app is for adults aged 18 and older (18–120)."
        case .invalidWeeklyTarget:
            return "Weekly workout target must be between 1 and 7."
        case .invalidDailyStepGoal:
            return "Daily step goal must be between 1,000 and 30,000."
        case .invalidMoveGoal:
            return "Daily Active calories goal must be between 100 and 5,000 kcal."
        case .invalidPauseRange:
            return "Pause end date must be on or after the start date."
        case .locationPermissionDenied:
            return "Location access was not granted. You can still log workouts manually."
        case .gpsWorkoutNotActive:
            return "No active GPS workout is running."
        case .bluetoothUnavailable:
            return "Bluetooth is turned off or unavailable on this device."
        case .bluetoothPermissionDenied:
            return "Bluetooth permission was not granted. Workouts still work without a heart rate sensor."
        case .migrationFailed(let detail):
            return "Could not migrate saved data: \(detail)"
        case .storageReadFailed(let fileName, _):
            return "Could not read saved data from \(fileName)."
        case .storageWriteFailed(let fileName, _):
            return "Could not save your update to \(fileName). Please try again."
        case .entryNotFound:
            return "The selected entry could not be found."
        case .healthDataUnavailable:
            return "Apple Health data is unavailable on this device."
        }
    }
}

// MARK: - Protocols

public protocol ActivityDataSource: Sendable {
    var sourceKind: ActivitySourceKind { get }
    func requestAuthorizationIfNeeded() async
    func fetchSnapshot(for today: LocalDay) async -> ActivitySnapshot
}

public protocol LocalStore: Sendable {
    func loadWorkouts() throws -> [WorkoutEntry]
    func saveWorkout(_ entry: WorkoutEntry) throws
    func deleteWorkout(id: UUID) throws

    func loadCheckIn(for day: LocalDay) throws -> DailyCheckIn?
    func loadCheckIns() throws -> [DailyCheckIn]
    func saveCheckIn(_ checkIn: DailyCheckIn) throws
    func clearCheckIn(for day: LocalDay) throws

    func loadWeighIns() throws -> [WeighInEntry]
    func saveWeighIn(_ entry: WeighInEntry) throws
    func deleteWeighIn(id: UUID) throws
}

public protocol Milestone2Store: Sendable {
    func loadProfile() throws -> UserProfile?
    func saveProfile(_ profile: UserProfile) throws
    func loadGoals() throws -> UserGoals
    func saveGoals(_ goals: UserGoals) throws
    func loadFeedback() throws -> [WorkoutFeedback]
    func saveFeedback(_ feedback: WorkoutFeedback) throws
    func loadProgressionState() throws -> ProgressionState
    func saveProgressionState(_ state: ProgressionState) throws
    func loadTemplateHistory() throws -> TemplateHistory
    func saveTemplateHistory(_ history: TemplateHistory) throws
    func loadSchemaMetadata() throws -> SchemaMetadata?
    func saveSchemaMetadata(_ metadata: SchemaMetadata) throws
}

public protocol ExerciseLibraryProviding: Sendable {
    var allExercises: [ExerciseItem] { get }
    func eligibleExercises(excluding limits: Set<MovementLimit>) -> [ExerciseItem]
    func eligibleExercises(
        excluding limits: Set<MovementLimit>,
        availableEquipment: Set<EquipmentItem>
    ) -> [ExerciseItem]
}

public extension ExerciseLibraryProviding {
    func eligibleExercises(
        excluding limits: Set<MovementLimit>,
        availableEquipment: Set<EquipmentItem>
    ) -> [ExerciseItem] {
        let activeEquipment = availableEquipment.isEmpty ? Set([EquipmentItem.none]) : availableEquipment
        return eligibleExercises(excluding: limits).filter { activeEquipment.contains($0.equipment) }
    }
}

public protocol ReasonGenerating: Sendable {
    func generateReason(for input: ReasonInput) async -> ReasonOutput
}

public protocol TemplateReasonGenerating: Sendable {
    func selectReason(
        for input: ReasonInput,
        history: TemplateHistory
    ) -> (output: ReasonOutput, updatedHistory: TemplateHistory)
}

public protocol DailyTipProviding: Sendable {
    func loadDailyTip(for today: LocalDay) async throws -> DailyTip
    func loadTemplateTip(for today: LocalDay) async throws -> DailyTipLoadResult
    func loadWorkoutPlanOnly(for today: LocalDay) async throws -> WorkoutPlan?
}

public struct DailyTipLoadResult: Sendable {
    public let tip: DailyTip
    public let activitySnapshot: ActivitySnapshot?
    public let reasonInput: ReasonInput?
    public let workouts: [WorkoutEntry]
    public let profile: UserProfile?

    public init(
        tip: DailyTip,
        activitySnapshot: ActivitySnapshot? = nil,
        reasonInput: ReasonInput? = nil,
        workouts: [WorkoutEntry] = [],
        profile: UserProfile? = nil
    ) {
        self.tip = tip
        self.activitySnapshot = activitySnapshot
        self.reasonInput = reasonInput
        self.workouts = workouts
        self.profile = profile
    }
}

public extension LocalStore {
    func loadCheckIns() throws -> [DailyCheckIn] { [] }
}

public extension DailyTipProviding {
    func loadTemplateTip(for today: LocalDay) async throws -> DailyTipLoadResult {
        let tip = try await loadDailyTip(for: today)
        return DailyTipLoadResult(tip: tip)
    }

    func loadWorkoutPlanOnly(for today: LocalDay) async throws -> WorkoutPlan? {
        try await loadDailyTip(for: today).workoutPlan
    }
}

// MARK: - Milestone 3 Types & Protocols

public enum Weekday: Int, Sendable, Codable, CodingKeyRepresentable, CaseIterable, Identifiable, Hashable {
    case sunday = 1, monday = 2, tuesday = 3, wednesday = 4, thursday = 5, friday = 6, saturday = 7
    public var id: Int { rawValue }

    public var shortLabel: String {
        switch self {
        case .sunday: return "Sun"
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        }
    }
}

public struct MoveGoals: Sendable, Equatable, Codable {
    public static let defaultKcal = 400
    public static let allowedRange = 100...5000

    public let defaultDailyKcal: Int
    public let weekdayOverrides: [Weekday: Int]
    public let updatedAt: Date

    public init(
        defaultDailyKcal: Int = MoveGoals.defaultKcal,
        weekdayOverrides: [Weekday: Int] = [:],
        updatedAt: Date = Date()
    ) {
        self.defaultDailyKcal = defaultDailyKcal
        self.weekdayOverrides = weekdayOverrides
        self.updatedAt = updatedAt
    }

    public func goal(for day: LocalDay, calendar: Calendar = .current) -> Int {
        guard let date = day.toDate(calendar: calendar),
              let weekday = Weekday(rawValue: calendar.component(.weekday, from: date)) else {
            return defaultDailyKcal
        }
        return weekdayOverrides[weekday] ?? defaultDailyKcal
    }

    public static func `default`(updatedAt: Date = Date()) -> MoveGoals {
        MoveGoals(defaultDailyKcal: defaultKcal, weekdayOverrides: [:], updatedAt: updatedAt)
    }
}

public struct PauseState: Sendable, Equatable, Codable {
    public let isPaused: Bool
    public let pausedFromDay: LocalDay?
    public let pausedUntilDay: LocalDay?
    public let updatedAt: Date

    public init(
        isPaused: Bool,
        pausedFromDay: LocalDay? = nil,
        pausedUntilDay: LocalDay? = nil,
        updatedAt: Date = Date()
    ) {
        self.isPaused = isPaused
        self.pausedFromDay = pausedFromDay
        self.pausedUntilDay = pausedUntilDay
        self.updatedAt = updatedAt
    }

    public func isPaused(on day: LocalDay) -> Bool {
        guard isPaused else { return false }
        if let from = pausedFromDay, day < from { return false }
        if let until = pausedUntilDay, day > until { return false }
        return true
    }

    public static func active(updatedAt: Date = Date()) -> PauseState {
        PauseState(isPaused: false, pausedFromDay: nil, pausedUntilDay: nil, updatedAt: updatedAt)
    }
}

public struct DailyMoveSummary: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let goalKcal: Int
    public let healthKitActiveKcal: Double?
    public let manualEstimateKcal: Double
    public let totalActiveKcal: Double
    public let isPaused: Bool
    public let hasEstimate: Bool
    public let missingWeightForEstimate: Bool
    public let deduplicatedWorkoutIds: [UUID]

    public init(
        day: LocalDay,
        goalKcal: Int,
        healthKitActiveKcal: Double?,
        manualEstimateKcal: Double,
        totalActiveKcal: Double,
        isPaused: Bool,
        hasEstimate: Bool,
        missingWeightForEstimate: Bool,
        deduplicatedWorkoutIds: [UUID]
    ) {
        self.day = day
        self.goalKcal = goalKcal
        self.healthKitActiveKcal = healthKitActiveKcal
        self.manualEstimateKcal = manualEstimateKcal
        self.totalActiveKcal = totalActiveKcal
        self.isPaused = isPaused
        self.hasEstimate = hasEstimate
        self.missingWeightForEstimate = missingWeightForEstimate
        self.deduplicatedWorkoutIds = deduplicatedWorkoutIds
    }

    public var progress: Double {
        guard goalKcal > 0 else { return 0 }
        return min(max(totalActiveKcal / Double(goalKcal), 0), 9.99)
    }

    public var isGoalMet: Bool {
        !isPaused && totalActiveKcal >= Double(goalKcal)
    }
}

public struct AppSecuritySettings: Sendable, Equatable, Codable {
    public let isBiometricLockEnabled: Bool
    public let hideWidgetNumbersWhenLocked: Bool
    public let updatedAt: Date

    public init(
        isBiometricLockEnabled: Bool = false,
        hideWidgetNumbersWhenLocked: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.isBiometricLockEnabled = isBiometricLockEnabled
        self.hideWidgetNumbersWhenLocked = hideWidgetNumbersWhenLocked
        self.updatedAt = updatedAt
    }

    public static func `default`(updatedAt: Date = Date()) -> AppSecuritySettings {
        AppSecuritySettings(isBiometricLockEnabled: false, hideWidgetNumbersWhenLocked: true, updatedAt: updatedAt)
    }
}

public enum HistoryPeriod: String, Sendable, Codable, CaseIterable, Identifiable {
    case day, week, month
    public var id: String { rawValue }
}

public struct DailyHistoryRecord: Sendable, Equatable, Codable, Identifiable {
    public var id: String { day.isoString }
    public let day: LocalDay
    public let activeKcal: Double
    public let goalKcal: Int
    public let isPaused: Bool
    public let steps: Int?
    public let distanceMeters: Double?
    public let workoutCount: Int
    public let hasEstimate: Bool

    public init(
        day: LocalDay,
        activeKcal: Double,
        goalKcal: Int,
        isPaused: Bool,
        steps: Int?,
        distanceMeters: Double?,
        workoutCount: Int,
        hasEstimate: Bool
    ) {
        self.day = day
        self.activeKcal = activeKcal
        self.goalKcal = goalKcal
        self.isPaused = isPaused
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.workoutCount = workoutCount
        self.hasEstimate = hasEstimate
    }
}

public struct TrendComparison: Sendable, Equatable, Codable {
    public let metricLabel: String
    public let currentAverage: Double
    public let previousAverage: Double
    public let deltaPercent: Double?
    public let periodDays: Int

    public init(
        metricLabel: String,
        currentAverage: Double,
        previousAverage: Double,
        deltaPercent: Double?,
        periodDays: Int
    ) {
        self.metricLabel = metricLabel
        self.currentAverage = currentAverage
        self.previousAverage = previousAverage
        self.deltaPercent = deltaPercent
        self.periodDays = periodDays
    }
}

public struct AwardItem: Sendable, Equatable, Codable, Identifiable {
    public let id: String
    public let title: String
    public let detail: String
    public let earnedOn: LocalDay?

    public init(id: String, title: String, detail: String, earnedOn: LocalDay?) {
        self.id = id
        self.title = title
        self.detail = detail
        self.earnedOn = earnedOn
    }
}

public struct SummaryPreferences: Sendable, Equatable, Codable {
    public var showMoveProgress: Bool
    public var showDailyTip: Bool
    public var showSteps: Bool
    public var showWeeklyWorkouts: Bool
    public var showTrends: Bool
    public var showAwards: Bool
    public var showWeighIn: Bool

    public init(
        showMoveProgress: Bool = true,
        showDailyTip: Bool = true,
        showSteps: Bool = true,
        showWeeklyWorkouts: Bool = true,
        showTrends: Bool = true,
        showAwards: Bool = true,
        showWeighIn: Bool = true
    ) {
        self.showMoveProgress = showMoveProgress
        self.showDailyTip = showDailyTip
        self.showSteps = showSteps
        self.showWeeklyWorkouts = showWeeklyWorkouts
        self.showTrends = showTrends
        self.showAwards = showAwards
        self.showWeighIn = showWeighIn
    }

    public static let `default` = SummaryPreferences()
}

public struct WidgetSnapshot: Sendable, Equatable, Codable {
    public let day: LocalDay
    public let action: RecommendationAction
    public let isSafetyHold: Bool
    public let isLocked: Bool
    public let updatedAt: Date

    public init(
        day: LocalDay,
        action: RecommendationAction,
        isSafetyHold: Bool,
        isLocked: Bool,
        updatedAt: Date = Date()
    ) {
        self.day = day
        self.action = action
        self.isSafetyHold = isSafetyHold
        self.isLocked = isLocked
        self.updatedAt = updatedAt
    }
}

public struct RoutePoint: Sendable, Equatable, Codable {
    public let latitude: Double
    public let longitude: Double
    public let timestamp: Date

    public init(latitude: Double, longitude: Double, timestamp: Date) {
        self.latitude = latitude
        self.longitude = longitude
        self.timestamp = timestamp
    }
}

public struct WorkoutRoute: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let workoutId: UUID
    public let kind: WorkoutKind
    public let day: LocalDay
    public let durationSeconds: Int
    public let distanceMeters: Double
    public let points: [RoutePoint]

    public init(
        id: UUID = UUID(),
        workoutId: UUID,
        kind: WorkoutKind,
        day: LocalDay,
        durationSeconds: Int,
        distanceMeters: Double,
        points: [RoutePoint]
    ) {
        self.id = id
        self.workoutId = workoutId
        self.kind = kind
        self.day = day
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.points = points
    }
}

public struct HeartRateSample: Sendable, Equatable, Codable {
    public let bpm: Int
    public let timestamp: Date

    public init(bpm: Int, timestamp: Date) {
        self.bpm = bpm
        self.timestamp = timestamp
    }
}

public struct WorkoutHeartRateLog: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let workoutId: UUID
    public let averageBpm: Int
    public let maxBpm: Int
    public let minBpm: Int
    public let samples: [HeartRateSample]

    public init(
        id: UUID = UUID(),
        workoutId: UUID,
        averageBpm: Int,
        maxBpm: Int,
        minBpm: Int,
        samples: [HeartRateSample]
    ) {
        self.id = id
        self.workoutId = workoutId
        self.averageBpm = averageBpm
        self.maxBpm = maxBpm
        self.minBpm = minBpm
        self.samples = samples
    }
}

public protocol Milestone3Store: Sendable {
    func loadMoveGoals() throws -> MoveGoals
    func saveMoveGoals(_ goals: MoveGoals) throws
    func loadPauseState() throws -> PauseState
    func savePauseState(_ state: PauseState) throws
    func loadSecuritySettings() throws -> AppSecuritySettings
    func saveSecuritySettings(_ settings: AppSecuritySettings) throws
    func loadActivityHistory() throws -> [DailyHistoryRecord]
    func saveActivityHistory(_ records: [DailyHistoryRecord]) throws
    func loadAwards() throws -> [AwardItem]
    func saveAwards(_ awards: [AwardItem]) throws
    func loadSummaryPreferences() throws -> SummaryPreferences
    func saveSummaryPreferences(_ prefs: SummaryPreferences) throws
    func loadRoutes() throws -> [WorkoutRoute]
    func saveRoute(_ route: WorkoutRoute) throws
    func loadHeartRateLogs() throws -> [WorkoutHeartRateLog]
    func saveHeartRateLog(_ log: WorkoutHeartRateLog) throws
}

public protocol CalorieEstimating: Sendable {
    func estimateNetActiveKcal(kind: WorkoutKind, durationMinutes: Int, weightKg: Double) -> Double?
}
