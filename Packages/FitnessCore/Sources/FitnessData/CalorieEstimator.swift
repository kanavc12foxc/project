import Foundation
import FitnessContracts

/// Estimates net active calories burned using the 2024 Adult Compendium of Physical Activities
/// (Herrmann et al., J Sport Health Sci 2024): `max(0, MET - 1.0) * 3.5 * weightKg * durationMinutes / 200.0`.
public struct CalorieEstimator: CalorieEstimating, Sendable {
    public init() {}

    public func estimateNetActiveKcal(kind: WorkoutKind, durationMinutes: Int, weightKg: Double) -> Double? {
        guard weightKg.isFinite, weightKg > 0, durationMinutes > 0 else {
            return nil
        }
        let met = metValue(for: kind)
        return max(0.0, met - 1.0) * 3.5 * weightKg * Double(durationMinutes) / 200.0
    }

    private func metValue(for kind: WorkoutKind) -> Double {
        switch kind {
        case .strength: return 3.5
        case .cardio: return 6.0
        case .sport: return 5.0
        case .other: return 3.0
        case .walk: return 3.5
        case .run: return 8.3
        case .cycle: return 5.8
        }
    }
}
