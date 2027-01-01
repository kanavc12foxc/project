import SwiftUI
import FitnessContracts
import FitnessData

public struct TrendsAwardsView: View {
    @Bindable private var viewModel: HistoryViewModel

    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                periodToggle

                if let error = viewModel.errorMessage {
                    FitBodyCard {
                        Text(error)
                            .font(ThemeTypography.bodyMD)
                            .foregroundStyle(ThemeColors.errorOnLight)
                    }
                }

                if viewModel.isLoading && viewModel.trendsReport == nil {
                    ProgressView()
                        .tint(ThemeColors.accentVolt)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, ThemeSpacing.xxl)
                } else if let report = viewModel.trendsReport {
                    trendSectionCard(
                        title: "ACTIVE CALORIES",
                        section: report.activeKcal,
                        periodDays: report.periodDays
                    )

                    trendSectionCard(
                        title: "STEPS",
                        section: report.steps,
                        periodDays: report.periodDays
                    )
                }

                milestonesSection
            }
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.vertical, ThemeSpacing.xl)
        }
        .background(ThemeColors.canvas.ignoresSafeArea())
        .navigationTitle("Trends & Milestones")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await viewModel.load()
            }
        }
    }

    private var periodToggle: some View {
        HStack(spacing: ThemeSpacing.sm) {
            Button("7 days") {
                viewModel.selectTrendsPeriodDays(7)
            }
            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.trendsPeriodDays == 7))

            Button("30 days") {
                viewModel.selectTrendsPeriodDays(30)
            }
            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.trendsPeriodDays == 30))
        }
    }

    private func trendSectionCard(
        title: String,
        section: TrendSection,
        periodDays: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text(title)
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            Text(section.sentence)
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textPrimary)

            legendRow(periodDays: periodDays)

            TrendBarChart(
                currentBars: section.currentBars,
                previousBars: section.previousBars
            )
        }
        .padding(ThemeSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ThemeColors.canvas)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous)
                .stroke(ThemeColors.hairlineOnDark, lineWidth: ThemeSizes.borderWidth)
        )
    }

    private func legendRow(periodDays: Int) -> some View {
        HStack(spacing: ThemeSpacing.lg) {
            HStack(spacing: ThemeSpacing.xs) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(ThemeColors.accentVolt)
                    .frame(width: 12, height: 12)
                Text("Current \(periodDays)d")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textPrimary)
            }

            HStack(spacing: ThemeSpacing.xs) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(ThemeColors.surface2)
                    .frame(width: 12, height: 12)
                Text("Prior \(periodDays)d")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
    }

    private var milestonesSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text("MILESTONES")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            if viewModel.awards.isEmpty {
                FitBodyCard {
                    Text("No milestones available yet.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            } else {
                ForEach(viewModel.awards) { award in
                    FitBodyCard {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                            Text(award.title)
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textPrimary)

                            Text(award.detail)
                                .font(ThemeTypography.bodyMD)
                                .foregroundStyle(ThemeColors.textSecondary)

                            if let earnedOn = award.earnedOn {
                                Text("Earned \(earnedOn.isoString)")
                                    .font(ThemeTypography.captionStrong)
                                    .foregroundStyle(ThemeColors.textPrimary)
                            } else {
                                Text("Not yet earned")
                                    .font(ThemeTypography.captionMD)
                                    .foregroundStyle(ThemeColors.textSecondary)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Paired bar chart plotted on `ThemeColors.canvas` (#232323)
/// using `ThemeColors.accentVolt` (#E2F163, 12.72:1) for current period bars
/// and `ThemeColors.surface2` (#B3A0FF, 7.03:1) for prior period bars.
private struct TrendBarChart: View {
    let currentBars: [TrendBarPoint]
    let previousBars: [TrendBarPoint]

    private var maxValue: Double {
        let currentMax = currentBars.compactMap(\.value).max() ?? 0
        let previousMax = previousBars.compactMap(\.value).max() ?? 0
        return max(currentMax, previousMax, 1)
    }

    var body: some View {
        let count = min(currentBars.count, previousBars.count)
        let barHeight: CGFloat = 110
        let peakValue = maxValue

        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
            Canvas { context, size in
                guard count > 0 else { return }
                let groupSpacing: CGFloat = count > 14 ? 2 : ThemeSpacing.xs
                let pairSpacing: CGFloat = 1
                let totalGroupSpacing = groupSpacing * CGFloat(max(0, count - 1))
                let groupWidth = max(2, (size.width - totalGroupSpacing) / CGFloat(count))
                let barWidth = max(1, (groupWidth - pairSpacing) / 2)

                for index in 0..<count {
                    let x = CGFloat(index) * (groupWidth + groupSpacing)
                    let prevVal = max(0, previousBars[index].value ?? 0)
                    let currVal = max(0, currentBars[index].value ?? 0)
                    let prevHeight = scaledHeight(for: prevVal, maxValue: peakValue, maxHeight: size.height)
                    let currHeight = scaledHeight(for: currVal, maxValue: peakValue, maxHeight: size.height)

                    let prevRect = CGRect(x: x, y: size.height - prevHeight, width: barWidth, height: prevHeight)
                    let currRect = CGRect(x: x + barWidth + pairSpacing, y: size.height - currHeight, width: barWidth, height: currHeight)

                    context.fill(
                        Path(roundedRect: prevRect, cornerRadius: min(barWidth, prevHeight) / 2),
                        with: .color(ThemeColors.surface2)
                    )
                    context.fill(
                        Path(roundedRect: currRect, cornerRadius: min(barWidth, currHeight) / 2),
                        with: .color(ThemeColors.accentVolt)
                    )
                }
            }
            .frame(height: barHeight)
            .padding(.top, ThemeSpacing.sm)
            .background(ThemeColors.canvas)

            Rectangle()
                .fill(ThemeColors.trackOnDark)
                .frame(height: ThemeSizes.hairlineHeight)

            if let first = currentBars.first, let last = currentBars.last {
                HStack {
                    Text(first.label)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                    Spacer()
                    Text(last.label)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            }
        }
        .background(ThemeColors.canvas)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bar chart comparing current and prior period values")
    }

    private func scaledHeight(for value: Double, maxValue: Double, maxHeight: CGFloat) -> CGFloat {
        guard value > 0 else { return 2 }
        return max(4, CGFloat(value / maxValue) * maxHeight)
    }
}
