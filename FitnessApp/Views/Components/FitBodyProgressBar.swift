import SwiftUI

public struct FitBodyProgressBar: View {
    public let progress: Double
    public let isPaused: Bool
    public let onLightSurface: Bool

    public init(
        progress: Double,
        isPaused: Bool = false,
        onLightSurface: Bool = false
    ) {
        self.progress = progress
        self.isPaused = isPaused
        self.onLightSurface = onLightSurface
    }

    public var body: some View {
        let clamped = min(max(progress, 0), 1.0)
        ZStack(alignment: .leading) {
            Capsule()
                .fill(onLightSurface ? ThemeColors.hairline : ThemeColors.trackOnDark)
                .frame(height: ThemeSizes.progressBarHeight)

            Capsule()
                .fill(fillColor)
                .frame(height: ThemeSizes.progressBarHeight)
                .scaleEffect(x: clamped, y: 1, anchor: .leading)
        }
        .clipShape(Capsule())
        .frame(height: ThemeSizes.progressBarHeight)
    }

    private var fillColor: Color {
        if isPaused {
            return onLightSurface ? ThemeColors.textSecondary : ThemeColors.textSecondary
        }
        return onLightSurface ? ThemeColors.accentVolt : ThemeColors.accentVolt
    }
}
