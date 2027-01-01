import FitnessContracts

extension ExperienceLevel {
    var displayTitle: String {
        switch self {
        case .new: return "New (2×8)"
        case .some: return "Some (2×10)"
        case .regular: return "Regular (2×12)"
        case .other: return "Other"
        }
    }
}

extension EquipmentAccess {
    var displayTitle: String {
        switch self {
        case .gym: return "Gym"
        case .homeNoEquipment: return "At Home (no equipment)"
        case .other: return "Other"
        }
    }
}

extension EquipmentItem {
    var displayTitle: String {
        switch self {
        case .none: return "None"
        case .dumbbells: return "Dumbbells"
        case .resistanceBand: return "Resistance band"
        case .stabilityBall: return "Stability ball"
        case .kettlebell: return "Kettlebell"
        }
    }
}

extension ExerciseCategory {
    var displayTitle: String {
        switch self {
        case .strength: return "Strength"
        case .stretching: return "Stretching"
        case .yoga: return "Yoga"
        case .cardio: return "Cardio"
        }
    }
}

extension MovementLimit {
    var displayTitle: String {
        switch self {
        case .knee: return "Knee"
        case .lowerBack: return "Lower back"
        case .shoulder: return "Shoulder"
        case .otherOrUnsure: return "Other or unsure"
        }
    }
}

extension OptionalGender {
    var displayTitle: String {
        switch self {
        case .woman: return "Woman"
        case .man: return "Man"
        case .nonBinary: return "Non-binary"
        case .preferNotToSay: return "Prefer not to say"
        case .other: return "Other"
        }
    }
}

extension WorkoutFocus {
    var displayTitle: String {
        switch self {
        case .fullBodyStrength: return "Full Body Strength"
        case .mobilityAndStretch: return "Mobility & Stretch"
        case .cardioAndConditioning: return "Cardio & Conditioning"
        case .balancedMix: return "Balanced Mix"
        }
    }

    var subtitle: String {
        switch self {
        case .fullBodyStrength: return "Squats, hinges, push & core stability"
        case .mobilityAndStretch: return "Gentle guided holds and yoga flows"
        case .cardioAndConditioning: return "Low-impact heart-rate intervals"
        case .balancedMix: return "Strength, mobility & light cardio"
        }
    }
}

extension WorkoutFeedbackRating {
    var displayTitle: String {
        switch self {
        case .tooEasy: return "Too easy"
        case .justRight: return "Just right"
        case .tooHard: return "Too hard"
        case .pain: return "Pain"
        }
    }
}
