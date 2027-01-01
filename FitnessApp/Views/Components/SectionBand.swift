import SwiftUI

public struct SectionBand<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.vertical, ThemeSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ThemeColors.surface2)
    }
}
