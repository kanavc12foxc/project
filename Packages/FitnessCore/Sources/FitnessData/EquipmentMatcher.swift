import Foundation
import FitnessContracts

/// Offline matcher that maps free-text equipment input (with synonyms and minor typos)
/// to supported `EquipmentItem` entries in the local library.
public enum EquipmentMatcher {
    private static let synonyms: [(EquipmentItem, [String])] = [
        (.dumbbells, ["dumbbell", "dumbbells", "dumbell", "dumbells", "db", "hand weight", "hand weights", "free weight", "free weights"]),
        (.resistanceBand, ["resistance band", "resistance bands", "band", "bands", "stretch band", "elastic band", "loop band", "theraband"]),
        (.stabilityBall, ["stability ball", "exercise ball", "swiss ball", "yoga ball", "gym ball", "pilates ball", "balance ball"]),
        (.kettlebell, ["kettlebell", "kettlebells", "kettle bell", "kettle bells", "kb", "ketelbell"])
    ]

    /// Returns unique matching items in canonical order. Empty when no supported item matches.
    public static func match(_ rawQuery: String) -> [EquipmentItem] {
        let normalized = rawQuery
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        guard !normalized.isEmpty else { return [] }

        let queryTokens = normalized.split(separator: " ").map(String.init)
        var matches: [EquipmentItem] = []

        for (item, terms) in synonyms {
            let didMatch = terms.contains { term in
                if normalized.contains(term) { return true }
                // Handle typos only for terms >= 5 chars so short words like "hand" don't fuzzy-match "band".
                if term.count >= 5 && abs(normalized.count - term.count) <= 2 && levenshtein(normalized, term) <= 2 {
                    return true
                }
                return queryTokens.contains { token in
                    guard token.count >= 5, term.count >= 5, !term.contains(" ") else { return false }
                    return levenshtein(token, term) <= 2
                }
            }
            if didMatch {
                matches.append(item)
            }
        }
        return matches
    }

    /// Maps the single-choice `EquipmentAccess` selection to the library's `EquipmentItem` set.
    public static func resolvedItems(
        access: EquipmentAccess,
        confirmedOtherItems: Set<EquipmentItem> = []
    ) -> Set<EquipmentItem> {
        switch access {
        case .gym:
            return Set(EquipmentItem.allCases)
        case .homeNoEquipment:
            return [.none]
        case .other:
            let nonNone = confirmedOtherItems.subtracting([.none])
            return nonNone.isEmpty ? [.none] : nonNone.union([.none])
        }
    }

    private static func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        var curr = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            curr[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,
                    curr[j - 1] + 1,
                    prev[j - 1] + cost
                )
            }
            prev = curr
        }
        return prev[b.count]
    }
}
