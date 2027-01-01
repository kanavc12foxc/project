import SwiftUI
import UIKit

public enum ThemeColors {
    // NRC-inspired dark-first palette (no Nike name, logo, or proprietary fonts).
    public static let canvas = Color(hex: 0x000000)
    public static let canvasElevated = Color(hex: 0x0A0A0A)
    public static let surface1 = Color(hex: 0x1A1A1A)
    public static let surface2 = Color(hex: 0x2B2B2B)
    public static let divider = Color(hex: 0x333333)

    public static let accentVolt = Color(hex: 0xCCFF00)
    public static let accentVoltPressed = Color(hex: 0x9FCC00)
    public static let accentFire = Color(hex: 0xFA5400)
    public static let accentDanger = Color(hex: 0xE50916)
    public static let semanticWarning = Color(hex: 0xFFC400)

    public static let textPrimary = Color(hex: 0xFFFFFF)
    public static let textOnLight = Color(hex: 0x000000)
    public static let textSecondary = Color(hex: 0xB3B3B3)
    public static let textTertiary = Color(hex: 0x8E8E8E)
    public static let textQuaternary = Color(hex: 0x5C5C5C)
    public static let trackSubtle = Color.white.opacity(0.1)

    public static let trackOnDark = trackSubtle
    public static let errorOnDark = Color(hex: 0xFF6B6B)
    public static let errorOnLight = accentDanger
    public static let hairline = divider
    public static let hairlineOnDark = divider
}

public enum ThemeUIColors {
    public static let canvas = UIColor.black
    public static let surface1 = UIColor(red: 0x1A / 255.0, green: 0x1A / 255.0, blue: 0x1A / 255.0, alpha: 1.0)
    public static let accentVolt = UIColor(red: 0xCC / 255.0, green: 0xFF / 255.0, blue: 0x00 / 255.0, alpha: 1.0)
    public static let divider = UIColor(red: 0x33 / 255.0, green: 0x33 / 255.0, blue: 0x33 / 255.0, alpha: 1.0)
    public static let tabInactive = UIColor(red: 0x5C / 255.0, green: 0x5C / 255.0, blue: 0x5C / 255.0, alpha: 1.0)
    public static let tabInactiveLabel = UIColor(red: 0x8E / 255.0, green: 0x8E / 255.0, blue: 0x8E / 255.0, alpha: 1.0)
    public static let accentLavender = surface1
    public static let textPrimaryOnLight = UIColor.white
}

public enum ThemeSpacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
}

public enum ThemeRadii {
    public static let bar: CGFloat = 4
    public static let input: CGFloat = 8
    public static let card: CGFloat = 16
    public static let chip: CGFloat = 12
    public static let badge: CGFloat = 12
    public static let cta: CGFloat = 32
    public static let pill: CGFloat = 999
}

public enum ThemeSizes {
    public static let touchTargetMin: CGFloat = 44
    public static let progressBarHeight: CGFloat = 8
    public static let hairlineHeight: CGFloat = 1
    public static let borderWidth: CGFloat = 1
}

public enum ThemeTypography {
    public static let timerDisplay: Font = condensed(size: 88, weight: .heavy).monospacedDigit()
    public static let statDisplay: Font = condensed(size: 64, weight: .heavy).monospacedDigit()
    public static let heroDisplay: Font = condensed(size: 48, weight: .heavy)
    public static let metricDisplay: Font = condensed(size: 36, weight: .heavy).monospacedDigit()
    public static let titleLG: Font = condensed(size: 32, weight: .heavy)
    public static let titleMD: Font = condensed(size: 22, weight: .bold)
    public static let headingMD: Font = condensed(size: 13, weight: .bold)

    public static let cardTitle: Font = .system(size: 17, weight: .bold)
    public static let bodyMD: Font = .system(size: 15, weight: .regular)
    public static let bodyStrong: Font = .system(size: 15, weight: .semibold)
    public static let buttonMD: Font = condensed(size: 17, weight: .heavy)
    public static let buttonSM: Font = condensed(size: 14, weight: .bold)
    public static let captionMD: Font = .system(size: 13, weight: .regular)
    public static let captionStrong: Font = .system(size: 11, weight: .semibold)

    private static func condensed(size: CGFloat, weight: Font.Weight) -> Font {
        .system(size: size, weight: weight, design: .default).width(.condensed)
    }
}

private extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1.0)
    }
}
