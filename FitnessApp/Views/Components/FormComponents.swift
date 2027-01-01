import SwiftUI

public struct DarkStyledTextField: View {
    private let placeholder: String
    @Binding private var text: String
    private let keyboard: UIKeyboardType
    private let trailingLabel: String?

    public init(
        _ placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        trailingLabel: String? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.keyboard = keyboard
        self.trailingLabel = trailingLabel
    }

    public var body: some View {
        HStack {
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(ThemeColors.textTertiary)
            )
            .keyboardType(keyboard)
            .font(ThemeTypography.bodyMD)
            .foregroundStyle(ThemeColors.textPrimary)

            if let trailingLabel {
                Text(trailingLabel)
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
        .padding(.horizontal, ThemeSpacing.md)
        .frame(minHeight: ThemeSizes.touchTargetMin)
        .background(ThemeColors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.input, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ThemeRadii.input, style: .continuous)
                .stroke(ThemeColors.divider, lineWidth: 1)
        )
    }
}

public struct NoticeCard: View {
    private let text: String
    private let accent: Color

    public init(_ text: String, accent: Color = ThemeColors.semanticWarning) {
        self.text = text
        self.accent = accent
    }

    public var body: some View {
        HStack(alignment: .top, spacing: ThemeSpacing.sm) {
            Rectangle()
                .fill(accent)
                .frame(width: 4)
            Text(text)
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(ThemeSpacing.md)
        .background(ThemeColors.surface1)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.chip, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
    }
}

public struct HorizontalFlowRow<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = ThemeSpacing.sm, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacing) {
                content
            }
        }
    }
}
