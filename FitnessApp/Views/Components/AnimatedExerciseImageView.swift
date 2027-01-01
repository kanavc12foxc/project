import SwiftUI
import UIKit

/// Plays bundled multi-frame exercise illustrations (`exercise-<id>-f1/f2/f3`) in a
/// ping-pong loop when available, falling back to `exercise-<id>`.
/// Respects Reduce Motion by showing a single static frame.
public struct AnimatedExerciseImageView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let exerciseId: String
    private let frames: [UIImage]
    @State private var frameIndex = 0
    @State private var direction = 1

    public init(exerciseId: String) {
        self.exerciseId = exerciseId
        let numbered = [1, 2, 3].compactMap { UIImage(named: "exercise-\(exerciseId)-f\($0)") }
        if numbered.count >= 2 {
            self.frames = numbered
        } else if let single = UIImage(named: "exercise-\(exerciseId)") {
            self.frames = [single]
        } else {
            self.frames = []
        }
    }

    public var body: some View {
        Group {
            if let image = activeImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
        .task(id: reduceMotion) {
            guard !reduceMotion, frames.count >= 2 else {
                frameIndex = 0
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { break }
                var next = frameIndex + direction
                if next >= frames.count {
                    direction = -1
                    next = max(0, frames.count - 2)
                } else if next < 0 {
                    direction = 1
                    next = min(1, frames.count - 1)
                }
                frameIndex = next
            }
        }
    }

    private var activeImage: UIImage? {
        guard !frames.isEmpty else { return nil }
        return frames[min(frameIndex, frames.count - 1)]
    }
}
