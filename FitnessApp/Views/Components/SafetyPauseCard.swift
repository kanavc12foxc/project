import SwiftUI

public struct SafetyPauseCard: View {
    public let title: String
    public let message: String
    public let buttonTitle: String?
    public let action: (() -> Void)?

    public init(
        title: String = "Safety pause",
        message: String,
        buttonTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.buttonTitle = buttonTitle
        self.action = action
    }

    public var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(ThemeColors.errorOnLight)
                .frame(width: 5)

            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                HStack(spacing: ThemeSpacing.sm) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ThemeColors.errorOnLight)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.errorOnLight)
                }

                Text(message)
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let buttonTitle, let action {
                    Button(buttonTitle, action: action)
                        .buttonStyle(SecondaryPillButtonStyle())
                        .padding(.top, ThemeSpacing.xs)
                }
            }
            .padding(ThemeSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(red: 0x1C / 255.0, green: 0x0D / 255.0, blue: 0x0E / 255.0))
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
