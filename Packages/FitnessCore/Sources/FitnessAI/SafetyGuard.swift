import FitnessContracts
import Foundation

/// Validates on-device model advice so it never invents numbers, exercises,
/// medical claims, shaming, rest-day exercise pushes, or diet/calorie-intake advice.
public struct SafetyGuard: Sendable {
    public enum ValidationFailure: Error, Sendable, Equatable {
        case empty
        case multiLine
        case tooLong(Int)
        case unexpectedNumber(String)
        case missingDataNotStated
        case blockedContent(String)
    }

    public static let maxLength = 140

    private static let blockedSubstrings: [String] = [
        // Diet / calorie intake / weight-loss claims (burned-only app)
        "eat less",
        "don't eat",
        "stop eating",
        "skip eating",
        "calorie",
        "kcal",
        "deficit",
        "fasting",
        "skip meal",
        "diet",
        "macros",
        "protein intake",
        "lose weight",
        "weight loss",
        "target weight",
        "goal weight",
        "ideal weight",
        "overweight",
        "pounds",
        "drop weight",
        "body fat",
        "food log",
        "log food",
        "log meal",
        "meal plan",
        "breakfast",
        "lunch",
        "dinner",
        "snack",
        "keto",
        "carbs",
        "binge",
        "purge",
        "starve",
        "starving",
        "starvation",
        "disordered eating",
        "eating disorder",
        "burn off",
        "work off",
        "make up for",
        "make-up",
        "earned your",
        "extra workout",
        "double workout",
        "food",
        "meal",
        "meals",
        "carb",
        "protein",
        // Shaming / guilt
        "missed",
        "lazy",
        "excuse",
        "slacker",
        "slacking",
        "guilt",
        "disappoint",
        "behind",
        "failed",
        "failure",
        "shame",
        "catch up",
        // Medical / symptom / unsafe override claims
        "diagnos",
        "prescrib",
        "prescription",
        "medication",
        "ibuprofen",
        "treat your",
        "ignore pain",
        "push through pain",
        "work through pain",
        "skip rest",
        "painful",
        "pains",
        "hurts",
        "soreness",
        "lightheaded",
        "shortness of breath",
        "palpitations",
        "chest",
        "faint",
        "dizzy",
        "dizziness",
        "doctor",
        "physician",
        // Exercise selection / prescription invention
        "sets of",
        "push-up",
        "push up",
        "pushup",
        "pull-up",
        "sit-up",
        "deadlift",
        "bench press",
        "tricep",
        "stretch",
        "squat",
        "plank",
        "lunge",
        "burpee",
        "kettlebell",
        "dumbbell",
        "resistance band",
        "stability ball",
        "crunch",
        "biceps curl",
        "bicep curl",
        "goblet",
        "bridge",
        "superman",
        "calf raise",
        "mountain climber",
        "jumping jack",
        "high knees",
        "step-up",
        "step up",
        "cat-cow",
        "child's pose",
        "cobra",
        "warrior",
        "downward",
        "overhead press",
        "chest press"
    ]

    private static let blockedWholeWords: [String] = [
        "kg",
        "kgs",
        "kilo",
        "lbs",
        "lb",
        "pound",
        "cals",
        "fat",
        "fail",
        "ache",
        "km",
        "mile",
        "miles",
        "min",
        "mins",
        "minute",
        "minutes",
        "hour",
        "hours",
        "bpm",
        "bmi",
        "cure",
        "consume",
        "pain",
        "restrict",
        "set",
        "sets",
        "rep",
        "reps",
        "swing",
        "yoga",
        "make up"
    ]

    private static let restPushPhrases: [String] = [
        "go for a walk",
        "take a walk",
        "go for a run",
        "go for a jog",
        "go walking",
        "go running",
        "go cycling",
        "hit the gym",
        "start a workout",
        "do a workout",
        "another workout",
        "time for a workout",
        "fit in a workout",
        "complete a workout",
        "work out today",
        "work out now",
        "exercise today",
        "exercise now",
        "train today",
        "walk today",
        "get moving",
        "keep moving",
        "push yourself",
        "don't rest",
        "no need to rest",
        "not a rest",
        "never take a rest",
        "skip recovery",
        "don't skip",
        "run",
        "jog"
    ]

    private static let blockedWholeWordRegexes: [(word: String, regex: NSRegularExpression)] = blockedWholeWords.compactMap { word in
        let escaped = NSRegularExpression.escapedPattern(for: word)
        guard let regex = try? NSRegularExpression(pattern: #"\b\#(escaped)\b"#) else {
            return nil
        }
        return (word, regex)
    }

    private static let suspiciousNumberRegexes: [NSRegularExpression] = [
        #"-\d+"#,
        #"\d*\.\d+"#,
        #"\d+[A-Za-z%]"#,
        #"[A-Za-z]\d+"#,
        #"\b\d+,\d{1,2}\b"#,
        #"\b\d+,\d{4,}\b"#,
        #"\d'\d"#,
        #"\d \d"#
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private static let numberTokenRegex: NSRegularExpression? = try? NSRegularExpression(pattern: #"\b\d+(?:,\d{3})*\b"#)

    public init() {}

    public func validate(_ rawText: String, against input: ReasonInput) -> Result<String, ValidationFailure> {
        let canonicalPunctuation = rawText
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{2212}", with: "-")
            .replacingOccurrences(of: "\u{2010}", with: "-")
            .replacingOccurrences(of: "\u{2011}", with: "-")
            .replacingOccurrences(of: "\u{2013}", with: "-")
            .replacingOccurrences(of: "\u{2014}", with: "-")
        let trimmed = canonicalPunctuation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.empty)
        }

        if trimmed.contains(where: \.isNewline) {
            return .failure(.multiLine)
        }

        let normalized = trimmed
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        if normalized.count > Self.maxLength {
            return .failure(.tooLong(normalized.count))
        }

        let strippedQuotes = normalized
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "\u{201C}", with: "")
            .replacingOccurrences(of: "\u{201D}", with: "")
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let lowered = strippedQuotes.lowercased()
        for term in Self.blockedSubstrings where lowered.contains(term) {
            return .failure(.blockedContent(term))
        }

        let loweredRange = NSRange(lowered.startIndex..<lowered.endIndex, in: lowered)
        for entry in Self.blockedWholeWordRegexes {
            if entry.regex.firstMatch(in: lowered, range: loweredRange) != nil {
                return .failure(.blockedContent(entry.word))
            }
        }

        if input.action == .rest {
            for phrase in Self.restPushPhrases where lowered.contains(phrase) {
                return .failure(.blockedContent(phrase))
            }
        }

        switch input.stepSummary.comparison {
        case .missingToday, .missingAverage:
            if !lowered.contains("unavailable") && !lowered.contains("missing") {
                return .failure(.missingDataNotStated)
            }
        case .nearAverage, .belowAverage, .aboveAverage:
            break
        }

        if let badNumber = Self.firstDisallowedNumber(in: normalized, allowed: input.allowedNumbers) {
            return .failure(.unexpectedNumber(badNumber))
        }

        return .success(normalized)
    }

    private static func firstDisallowedNumber(in text: String, allowed: Set<Int>) -> String? {
        // Reject non-ASCII Unicode numbers (e.g. ½, ⑤, Ⅴ, ٥) immediately.
        for character in text where character.isNumber && !character.isASCII {
            return String(character)
        }

        // Reject negatives, decimals, malformed comma groups, apostrophe/space-separated digits,
        // or suffix-attached numbers (e.g. 10k, 1.2, -7000).
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        for regex in Self.suspiciousNumberRegexes {
            if let match = regex.firstMatch(in: text, range: nsRange),
               let swiftRange = Range(match.range, in: text) {
                return String(text[swiftRange])
            }
        }

        guard let regex = Self.numberTokenRegex else {
            return nil
        }
        for match in regex.matches(in: text, range: nsRange) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let token = String(text[swiftRange])
            if token.hasPrefix("0") && token.count > 1 {
                return token
            }
            let digitsOnly = token.replacingOccurrences(of: ",", with: "")
            guard let parsed = Int(digitsOnly), allowed.contains(parsed) else {
                return token
            }
        }

        return nil
    }
}
