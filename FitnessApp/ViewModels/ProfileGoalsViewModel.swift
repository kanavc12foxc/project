import Foundation
import SwiftUI
import FitnessContracts
import FitnessData

@MainActor
@Observable
public final class ProfileGoalsViewModel {
    public static let privacyNoticeText = "All health, activity, workout, weight, route, and Bluetooth heart rate data stays encrypted on this iPhone only, excluded from backups, with zero network calls or analytics."

    private let store: any Milestone2Store
    private let localStore: (any LocalStore)?
    private let milestone3Store: (any Milestone3Store)?
    private let authenticator: any BiometricAuthenticating
    private let lockController: AppLockController?
    private let todayProvider: @Sendable () -> LocalDay

    public var ageText: String = ""
    public var weightText: String = ""
    public var selectedExperience: ExperienceLevel = .new
    public var experienceOtherText: String = ""
    public var selectedEquipment: EquipmentAccess = .homeNoEquipment
    public var equipmentOtherText: String = ""
    public private(set) var matchedEquipment: [EquipmentItem] = []
    public private(set) var confirmedOtherEquipment: Set<EquipmentItem> = []
    public var selectedMovementLimits: Set<MovementLimit> = []
    public var movementLimitOtherText: String = ""
    public var selectedGender: OptionalGender?
    public var genderOtherText: String = ""
    public var weeklyWorkoutTarget: Int = 2
    public var dailyStepGoalText: String = "7000"

    public let disclaimer: String = DailyTip.defaultDisclaimer
    public let privacyNotice: String = ProfileGoalsViewModel.privacyNoticeText

    public private(set) var isProfileComplete = false
    public private(set) var weighInHistory: [WeighInEntry] = []
    public private(set) var inlineError: String?
    public private(set) var savedMessage: String?
    public private(set) var isBiometricLockEnabled = false
    public private(set) var isUpdatingLock = false
    public private(set) var securityErrorMessage: String?

    public init(
        store: any Milestone2Store,
        localStore: (any LocalStore)? = nil,
        milestone3Store: (any Milestone3Store)? = nil,
        authenticator: any BiometricAuthenticating = LocalAuthenticationBiometricAuthenticator(),
        lockController: AppLockController? = nil,
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) }
    ) {
        self.store = store
        self.localStore = localStore ?? (store as? any LocalStore)
        self.milestone3Store = milestone3Store
        self.authenticator = authenticator
        self.lockController = lockController
        self.todayProvider = todayProvider
    }

    public func load() {
        inlineError = nil
        do {
            let profile = try store.loadProfile()
            let goals = try store.loadGoals()
            let sortedWeighIns = (try localStore?.loadWeighIns() ?? []).sorted {
                if $0.day != $1.day { return $0.day > $1.day }
                return $0.createdAt > $1.createdAt
            }
            weighInHistory = sortedWeighIns
            let latestWeighIn = sortedWeighIns.first

            if let profile {
                ageText = "\(profile.age)"
                let resolvedWeight: Double
                if let latestWeighIn, latestWeighIn.createdAt >= profile.updatedAt {
                    resolvedWeight = latestWeighIn.weightKg
                } else {
                    resolvedWeight = profile.weightKg
                }
                weightText = String(format: "%.1f", resolvedWeight)
                selectedExperience = profile.experienceLevel
                experienceOtherText = profile.experienceOtherText ?? ""
                selectedEquipment = profile.equipment
                equipmentOtherText = profile.equipmentOtherText ?? ""
                matchedEquipment = EquipmentMatcher.match(equipmentOtherText)
                confirmedOtherEquipment = profile.availableEquipment.subtracting([.none])
                selectedMovementLimits = profile.movementLimits
                movementLimitOtherText = profile.movementLimitOtherText ?? ""
                // Only Man and Woman are offered; any other saved value becomes unselected.
                if profile.gender == .man || profile.gender == .woman {
                    selectedGender = profile.gender
                } else {
                    selectedGender = nil
                }
                genderOtherText = ""
                isProfileComplete = true
            } else {
                ageText = ""
                weightText = latestWeighIn.map { String(format: "%.1f", $0.weightKg) } ?? ""
                selectedExperience = .new
                experienceOtherText = ""
                selectedEquipment = .homeNoEquipment
                equipmentOtherText = ""
                matchedEquipment = []
                confirmedOtherEquipment = []
                selectedMovementLimits = []
                movementLimitOtherText = ""
                selectedGender = nil
                genderOtherText = ""
                isProfileComplete = false
            }

            weeklyWorkoutTarget = goals.weeklyWorkoutTarget
            dailyStepGoalText = "\(goals.dailyStepGoal)"

            if let milestone3Store {
                let security = try milestone3Store.loadSecuritySettings()
                isBiometricLockEnabled = security.isBiometricLockEnabled
                lockController?.setLockEnabled(
                    security.isBiometricLockEnabled,
                    unlocked: lockController?.isUnlocked ?? true
                )
            }
        } catch {
            inlineError = error.localizedDescription
        }
    }

    public func setBiometricLockEnabled(_ enabled: Bool) async {
        guard enabled != isBiometricLockEnabled, !isUpdatingLock else { return }
        securityErrorMessage = nil
        isUpdatingLock = true
        defer { isUpdatingLock = false }

        if enabled {
            let result = await authenticator.authenticate(
                reason: "Enable Face ID or Passcode lock for your fitness data."
            )
            switch result {
            case .failure(let error):
                isBiometricLockEnabled = false
                securityErrorMessage = error.localizedDescription
                return
            case .success:
                break
            }
        }

        let updated = AppSecuritySettings(
            isBiometricLockEnabled: enabled,
            hideWidgetNumbersWhenLocked: true
        )
        do {
            try milestone3Store?.saveSecuritySettings(updated)
            isBiometricLockEnabled = enabled
            lockController?.setLockEnabled(enabled, unlocked: true)
        } catch {
            securityErrorMessage = error.localizedDescription
        }
    }

    public func updateEquipmentOtherQuery(_ raw: String) {
        equipmentOtherText = raw
        matchedEquipment = EquipmentMatcher.match(raw)
        confirmedOtherEquipment = confirmedOtherEquipment.intersection(matchedEquipment)
        savedMessage = nil
    }

    public func toggleConfirmedEquipment(_ item: EquipmentItem) {
        if confirmedOtherEquipment.contains(item) {
            confirmedOtherEquipment.remove(item)
        } else {
            confirmedOtherEquipment.insert(item)
        }
        savedMessage = nil
    }

    public func toggleMovementLimit(_ limit: MovementLimit) {
        if selectedMovementLimits.contains(limit) {
            selectedMovementLimits.remove(limit)
        } else {
            selectedMovementLimits.insert(limit)
        }
        savedMessage = nil
    }

    public func selectGender(_ gender: OptionalGender?) {
        if let gender, (gender == .man || gender == .woman) {
            selectedGender = (selectedGender == gender) ? nil : gender
        } else {
            selectedGender = nil
        }
        savedMessage = nil
    }

    public func decrementWeeklyTarget() {
        if weeklyWorkoutTarget > 1 {
            weeklyWorkoutTarget -= 1
        }
        savedMessage = nil
    }

    public func incrementWeeklyTarget() {
        if weeklyWorkoutTarget < 7 {
            weeklyWorkoutTarget += 1
        }
        savedMessage = nil
    }

    @discardableResult
    public func save() -> Bool {
        inlineError = nil
        savedMessage = nil

        let trimmedAge = ageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let age = Int(trimmedAge), (18...120).contains(age) else {
            inlineError = FitnessError.invalidAge(age: Int(trimmedAge) ?? 0).localizedDescription
            return false
        }

        guard let weightKg = WeeklyWeighInViewModel.parseWeight(weightText) else {
            inlineError = FitnessError.invalidWeight(weightKg: 0).localizedDescription
            return false
        }

        guard (1...7).contains(weeklyWorkoutTarget) else {
            inlineError = FitnessError.invalidWeeklyTarget(target: weeklyWorkoutTarget).localizedDescription
            return false
        }

        guard let stepGoal = Self.parseStepGoal(dailyStepGoalText), (1000...30000).contains(stepGoal) else {
            inlineError = FitnessError.invalidDailyStepGoal(steps: Self.parseStepGoal(dailyStepGoalText) ?? 0).localizedDescription
            return false
        }

        if selectedEquipment == .other && confirmedOtherEquipment.isEmpty {
            inlineError = "Confirm a matching equipment item or switch to At Home (no equipment)."
            return false
        }

        let sanitizedGender: OptionalGender? = (selectedGender == .man || selectedGender == .woman) ? selectedGender : nil
        let goals = UserGoals(
            weeklyWorkoutTarget: weeklyWorkoutTarget,
            dailyStepGoal: stepGoal,
            isUserCustomized: true
        )

        do {
            let existingProfile = try store.loadProfile()
            let resolvedItems = EquipmentMatcher.resolvedItems(
                access: selectedEquipment,
                confirmedOtherItems: confirmedOtherEquipment
            )
            let profile = UserProfile(
                age: age,
                weightKg: weightKg,
                experienceLevel: selectedExperience,
                experienceOtherText: selectedExperience == .other ? Self.trimmedOrNil(experienceOtherText) : nil,
                equipment: selectedEquipment,
                availableEquipment: resolvedItems,
                equipmentOtherText: selectedEquipment == .other ? Self.trimmedOrNil(equipmentOtherText) : nil,
                movementLimits: selectedMovementLimits,
                movementLimitOtherText: selectedMovementLimits.contains(.otherOrUnsure) ? Self.trimmedOrNil(movementLimitOtherText) : nil,
                gender: sanitizedGender,
                genderOtherText: nil,
                workoutFocus: existingProfile?.workoutFocus,
                minutesPerSession: existingProfile?.minutesPerSession,
                hasCompletedOnboarding: true
            )
            try store.saveProfile(profile)
            try store.saveGoals(goals)
            if let localStore {
                let latestWeight = weighInHistory.first?.weightKg
                if latestWeight == nil || abs((latestWeight ?? 0) - weightKg) > 0.001 {
                    let entry = WeighInEntry(
                        day: todayProvider(),
                        weightKg: weightKg,
                        enteredUnit: .kg
                    )
                    try localStore.saveWeighIn(entry)
                    weighInHistory = try localStore.loadWeighIns().sorted {
                        if $0.day != $1.day { return $0.day > $1.day }
                        return $0.createdAt > $1.createdAt
                    }
                }
            }
            // Apply experience starting sets/reps only when no workout feedback exists yet
            // and no safety pause is active, so existing progress is preserved.
            if try store.loadFeedback().isEmpty {
                let currentProgression = try store.loadProgressionState()
                if !currentProgression.isPausedForPain,
                   !currentProgression.isPausedForTooHard,
                   currentProgression.pendingSuggestion == nil {
                    try store.saveProgressionState(
                        ProgressionState.initial(experience: selectedExperience)
                    )
                }
            }
            isProfileComplete = true
            weightText = String(format: "%.1f", weightKg)
            dailyStepGoalText = "\(stepGoal)"
            if selectedMovementLimits.contains(.otherOrUnsure) {
                savedMessage = "Profile saved. Workout plans stay paused while \"Other or unsure\" is selected."
            } else {
                savedMessage = "Profile and goals saved."
            }
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    public static func parseStepGoal(_ raw: String) -> Int? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !cleaned.isEmpty else { return nil }
        return Int(cleaned)
    }

    private static func trimmedOrNil(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
