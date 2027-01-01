import SwiftUI

public struct FitBodyCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(
        padding: CGFloat = ThemeSpacing.lg,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
    }
}
