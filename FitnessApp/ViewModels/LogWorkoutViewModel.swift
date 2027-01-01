import Foundation
import SwiftUI
import FitnessContracts
import FitnessData

@MainActor
@Observable
public final class LogWorkoutViewModel {
    public typealias ApplyFeedbackHandler = @Sendable (UUID, WorkoutFeedbackRating, LocalDay) throws -> ProgressionState
    public typealias ClearPainHoldHandler = @Sendable () throws -> ProgressionState
    public typealias ProgressionActionHandler = @Sendable () throws -> ProgressionState
    public typealias ManualProgressionHandler = @Sendable (Int, Int) throws -> ProgressionState

    private let store: any LocalStore
    private let milestone2Store: (any Milestone2Store)?
    private let tipProvider: (any DailyTipProviding)?
    private let applyFeedbackHandler: ApplyFeedbackHandler?
    private let clearPainHoldHandler: ClearPainHoldHandler?
    private let clearTooHardHoldHandler: ProgressionActionHandler?
    private let acceptSuggestionHandler: ProgressionActionHandler?
    private let dismissSuggestionHandler: ProgressionActionHandler?
    private let setManualProgressionHandler: ManualProgressionHandler?
    private let todayProvider: @Sendable () -> LocalDay
    private var lastLoadedDay: LocalDay

    public var selectedDate: Date
    public var selectedKind: WorkoutKind = .strength
    public var otherKindText: String = ""
    public var durationText: String = "30"
    public var selectedFeedback: WorkoutFeedbackRating?
    public var selectedCategory: ExerciseCategory?

    public private(set) var selectedEquipment: Set<EquipmentItem> = [.none]
    public private(set) var activeMovementLimits: Set<MovementLimit> = []
    public private(set) var workouts: [WorkoutEntry] = []
    public private(set) var feedbackByWorkoutId: [UUID: WorkoutFeedback] = [:]
    public private(set) var progressionState: ProgressionState = .initial()
    public private(set) var todayWorkoutPlan: WorkoutPlan?
    public private(set) var guidedWorkoutCooldownUntil: Date?
    public private(set) var isAnySafetyHoldActive = false
    public private(set) var inlineError: String?
    public let allExercises: [ExerciseItem] = ExerciseLibrary().allExercises

    public init(
        store: any LocalStore,
        milestone2Store: (any Milestone2Store)? = nil,
        tipProvider: (any DailyTipProviding)? = nil,
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) },
        applyFeedbackHandler: ApplyFeedbackHandler? = nil,
        clearPainHoldHandler: ClearPainHoldHandler? = nil,
        clearTooHardHoldHandler: ProgressionActionHandler? = nil,
        acceptSuggestionHandler: ProgressionActionHandler? = nil,
        dismissSuggestionHandler: ProgressionActionHandler? = nil,
        setManualProgressionHandler: ManualProgressionHandler? = nil
    ) {
        self.store = store
        self.milestone2Store = milestone2Store ?? (store as? any Milestone2Store)
        self.tipProvider = tipProvider
        self.todayProvider = todayProvider
        self.applyFeedbackHandler = applyFeedbackHandler
        self.clearPainHoldHandler = clearPainHoldHandler
        self.clearTooHardHoldHandler = clearTooHardHoldHandler
        self.acceptSuggestionHandler = acceptSuggestionHandler
        self.dismissSuggestionHandler = dismissSuggestionHandler
        self.setManualProgressionHandler = setManualProgressionHandler
        let today = todayProvider()
        self.lastLoadedDay = today
        self.selectedDate = today.toDate() ?? Date()
    }

    public var allowedDateRange: ClosedRange<Date> {
        let today = todayProvider()
        let earliest = today.adding(days: -7)
        let start = earliest.toDate() ?? Date()
        let end = today.toDate() ?? Date()
        return start...end
    }

    public var progressionStatusText: String {
        if progressionState.isPausedForPain {
            return "Paused for pain · held at \(progressionState.sets) sets × \(progressionState.reps) reps · 2-3 RIR"
        }
        if progressionState.isPausedForTooHard {
            return "Paused at 2 × 8 (too hard) · ask a healthcare or exercise professional"
        }
        return "\(progressionState.sets) sets × \(progressionState.reps) reps · 2-3 RIR"
    }

    public var filteredLibraryExercises: [ExerciseItem] {
        allExercises.filter { exercise in
            let matchesEquipment = selectedEquipment.contains(exercise.equipment)
            let matchesCategory = selectedCategory == nil || exercise.category == selectedCategory
            let matchesLimits = exercise.excludedBy.isDisjoint(with: activeMovementLimits)
            return matchesEquipment && matchesCategory && matchesLimits
        }
    }

    public func toggleEquipment(_ item: EquipmentItem) async {
        var next = selectedEquipment
        if item == .none {
            // "None" is mutually exclusive with all other equipment items.
            next = [.none]
        } else {
            next.remove(.none)
            if next.contains(item) {
                next.remove(item)
            } else {
                next.insert(item)
            }
            if next.isEmpty {
                next = [.none]
            }
        }
        selectedEquipment = next

        if let milestone2Store, let profile = try? milestone2Store.loadProfile() {
            let updated = UserProfile(
                age: profile.age,
                weightKg: profile.weightKg,
                experienceLevel: profile.experienceLevel,
                experienceOtherText: profile.experienceOtherText,
                equipment: profile.equipment,
                availableEquipment: next,
                equipmentOtherText: profile.equipmentOtherText,
                movementLimits: profile.movementLimits,
                movementLimitOtherText: profile.movementLimitOtherText,
                gender: profile.gender,
                genderOtherText: profile.genderOtherText
            )
            try? milestone2Store.saveProfile(updated)
        }
        await loadTodayPlan()
    }

    public func toggleFeedbackSelection(_ rating: WorkoutFeedbackRating) {
        if selectedFeedback == rating {
            selectedFeedback = nil
        } else {
            selectedFeedback = rating
        }
    }

    public func load() {
        let today = todayProvider()
        if today != lastLoadedDay {
            selectedDate = today.toDate() ?? Date()
            lastLoadedDay = today
        }
        inlineError = nil
        do {
            let loaded = try store.loadWorkouts()
            workouts = loaded.sorted {
                if $0.day != $1.day { return $0.day > $1.day }
                return $0.createdAt > $1.createdAt
            }

            let todayCheckIn = try store.loadCheckIn(for: today)
            var holdActive = (todayCheckIn?.status == .painOrUnwell)

            if let milestone2Store {
                progressionState = try milestone2Store.loadProgressionState()
                let profile = try milestone2Store.loadProfile()
                if let profile {
                    selectedEquipment = profile.availableEquipment
                    activeMovementLimits = profile.movementLimits
                } else {
                    activeMovementLimits = []
                }
                if progressionState.isPausedForPain
                    || progressionState.isPausedForTooHard
                    || (profile?.movementLimits.contains(.otherOrUnsure) == true) {
                    holdActive = true
                }
                let feedbackEntries = try milestone2Store.loadFeedback()
                var latestByWorkout: [UUID: WorkoutFeedback] = [:]
                for entry in feedbackEntries.sorted(by: { $0.createdAt < $1.createdAt }) {
                    latestByWorkout[entry.workoutId] = entry
                }
                feedbackByWorkoutId = latestByWorkout
            }
            guidedWorkoutCooldownUntil = RuleEngine.guidedWorkoutCooldownUntil(workouts: workouts)

            isAnySafetyHoldActive = holdActive
            if holdActive || guidedWorkoutCooldownUntil != nil {
                todayWorkoutPlan = nil
            }
        } catch {
            inlineError = error.localizedDescription
        }
    }

    public func loadTodayPlan() async {
        guard !isAnySafetyHoldActive, guidedWorkoutCooldownUntil == nil, let tipProvider else {
            todayWorkoutPlan = nil
            return
        }
        do {
            let plan = try await tipProvider.loadWorkoutPlanOnly(for: todayProvider())
            todayWorkoutPlan = (isAnySafetyHoldActive || guidedWorkoutCooldownUntil != nil) ? nil : plan
        } catch {
            todayWorkoutPlan = nil
        }
    }

    @discardableResult
    public func saveWorkout() -> Bool {
        let trimmed = durationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let minutes = Int(trimmed), (1...300).contains(minutes) else {
            inlineError = "Enter a duration between 1 and 300 minutes."
            return false
        }

        let today = todayProvider()
        let chosenDay = LocalDay.from(selectedDate)
        let earliest = today.adding(days: -7)
        guard chosenDay >= earliest && chosenDay <= today else {
            inlineError = "Workout date must be within the last 7 days."
            return false
        }

        let trimmedNote = selectedKind == .other ? otherKindText.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let entry = WorkoutEntry(
            day: chosenDay,
            kind: selectedKind,
            durationMinutes: minutes,
            otherNote: trimmedNote.isEmpty ? nil : trimmedNote
        )
        do {
            try store.saveWorkout(entry)
            if let rating = selectedFeedback {
                try persistFeedback(rating, workoutId: entry.id, day: chosenDay)
            }
            selectedFeedback = nil
            otherKindText = ""
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            loadWorkoutsOnlyAfterPartialSave()
            return false
        }
    }

    @discardableResult
    public func logGuidedWorkout(durationMinutes: Int, isPartial: Bool = false) -> UUID? {
        let clamped = max(1, min(300, durationMinutes))
        let entry = WorkoutEntry(
            day: todayProvider(),
            kind: .strength,
            durationMinutes: clamped,
            otherNote: isPartial ? "Partial guided workout" : RuleEngine.guidedPlanNote
        )
        do {
            try store.saveWorkout(entry)
            load()
            return entry.id
        } catch {
            inlineError = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func submitFeedback(_ rating: WorkoutFeedbackRating, for workout: WorkoutEntry) -> Bool {
        do {
            try persistFeedback(rating, workoutId: workout.id, day: workout.day)
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func clearPainPause() -> Bool {
        do {
            if let clearPainHoldHandler {
                progressionState = try clearPainHoldHandler()
            }
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func clearTooHardPause() -> Bool {
        do {
            if let clearTooHardHoldHandler {
                progressionState = try clearTooHardHoldHandler()
            }
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func acceptProgressionSuggestion() -> Bool {
        guard !progressionState.isPausedForPain, !progressionState.isPausedForTooHard else {
            return false
        }
        do {
            if let acceptSuggestionHandler {
                progressionState = try acceptSuggestionHandler()
            }
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func dismissProgressionSuggestion() -> Bool {
        do {
            if let dismissSuggestionHandler {
                progressionState = try dismissSuggestionHandler()
            }
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func setManualPrescription(sets: Int, reps: Int) -> Bool {
        guard !progressionState.isPausedForPain, !progressionState.isPausedForTooHard else {
            return false
        }
        do {
            if let setManualProgressionHandler {
                progressionState = try setManualProgressionHandler(sets, reps)
            }
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    public func deleteWorkout(id: UUID) {
        do {
            try store.deleteWorkout(id: id)
            inlineError = nil
            load()
        } catch {
            inlineError = error.localizedDescription
        }
    }

    private func persistFeedback(_ rating: WorkoutFeedbackRating, workoutId: UUID, day: LocalDay) throws {
        if let applyFeedbackHandler {
            progressionState = try applyFeedbackHandler(workoutId, rating, day)
        } else if let milestone2Store {
            let feedback = WorkoutFeedback(workoutId: workoutId, day: day, rating: rating)
            try milestone2Store.saveFeedback(feedback)
        }
    }

    private func loadWorkoutsOnlyAfterPartialSave() {
        if let loaded = try? store.loadWorkouts() {
            workouts = loaded.sorted {
                if $0.day != $1.day { return $0.day > $1.day }
                return $0.createdAt > $1.createdAt
            }
        }
    }
}
