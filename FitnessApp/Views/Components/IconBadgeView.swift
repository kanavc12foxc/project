import SwiftUI

public struct IconBadgeView: View {
    public let systemName: String
    public let size: CGFloat

    public init(systemName: String, size: CGFloat = 36) {
        self.systemName = systemName
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(ThemeColors.accentVolt)
                .frame(width: size, height: size)

            Image(systemName: systemName)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(ThemeColors.textPrimary)
        }
        .accessibilityHidden(true)
    }
}
