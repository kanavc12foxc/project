import SwiftUI

public struct PrimaryPillButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let usesVolt: Bool

    public init(usesVolt: Bool = false) {
        self.usesVolt = usesVolt
    }

    public func makeBody(configuration: Configuration) -> some View {
        let baseColor = usesVolt ? ThemeColors.accentVolt : ThemeColors.textPrimary
        let pressedColor = usesVolt ? ThemeColors.accentVoltPressed : Color.white.opacity(0.88)
        configuration.label
            .font(ThemeTypography.buttonMD)
            .textCase(.uppercase)
            .tracking(0.5)
            .foregroundStyle(ThemeColors.textOnLight)
            .padding(.horizontal, ThemeSpacing.xl)
            .frame(minHeight: 56)
            .frame(maxWidth: .infinity)
            .background(configuration.isPressed ? pressedColor : baseColor)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.cta, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.98 : 1.0))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct SecondaryPillButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ThemeTypography.buttonMD)
            .textCase(.uppercase)
            .tracking(0.5)
            .foregroundStyle(ThemeColors.textPrimary)
            .padding(.horizontal, ThemeSpacing.xl)
            .frame(minHeight: 56)
            .frame(maxWidth: .infinity)
            .background(configuration.isPressed ? ThemeColors.surface2 : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.cta, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ThemeRadii.cta, style: .continuous)
                    .stroke(ThemeColors.textPrimary, lineWidth: 2)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.98 : 1.0))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct DestructivePillButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ThemeTypography.buttonMD)
            .textCase(.uppercase)
            .tracking(0.5)
            .foregroundStyle(ThemeColors.textPrimary)
            .padding(.horizontal, ThemeSpacing.xl)
            .frame(minHeight: 56)
            .frame(maxWidth: .infinity)
            .background(ThemeColors.accentDanger.opacity(configuration.isPressed ? 0.85 : 1.0))
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.cta, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.98 : 1.0))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct LightSecondaryPillButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        SecondaryPillButtonStyle().makeBody(configuration: configuration)
    }
}

public struct FilterChipButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let isSelected: Bool

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ThemeTypography.buttonSM)
            .foregroundStyle(isSelected ? ThemeColors.textOnLight : ThemeColors.textPrimary)
            .padding(.horizontal, ThemeSpacing.lg)
            .frame(minWidth: ThemeSizes.touchTargetMin, minHeight: ThemeSizes.touchTargetMin)
            .background(isSelected ? ThemeColors.accentVolt : ThemeColors.surface2)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? ThemeColors.accentVolt : ThemeColors.divider, lineWidth: 1)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct IconTouchTargetButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: ThemeSizes.touchTargetMin, minHeight: ThemeSizes.touchTargetMin)
            .contentShape(Rectangle())
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.95 : 1.0))
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
