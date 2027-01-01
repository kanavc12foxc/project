import SwiftUI

public struct MenuToggleRow: View {
    public let title: String
    public let subtitle: String?
    @Binding public var isOn: Bool
    public let onLightSurface: Bool

    public init(
        title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>,
        onLightSurface: Bool = true
    ) {
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
        self.onLightSurface = onLightSurface
    }

    public var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                Text(title)
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(onLightSurface ? ThemeColors.textPrimary : ThemeColors.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(onLightSurface ? ThemeColors.textSecondary : ThemeColors.textSecondary)
                }
            }
        }
        .tint(ThemeColors.accentVolt)
        .padding(ThemeSpacing.lg)
        .frame(minHeight: ThemeSizes.touchTargetMin)
        .background(onLightSurface ? ThemeColors.surface1 : ThemeColors.trackOnDark)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
    }
}
