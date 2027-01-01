import SwiftUI
import FitnessContracts

public struct MoveProgressCard: View {
    public let summary: DailyMoveSummary
    public let onEditGoalTapped: () -> Void
    public let onConnectHealthKitTapped: () -> Void
    public let onOpenProfileTapped: () -> Void

    public init(
        summary: DailyMoveSummary,
        onEditGoalTapped: @escaping () -> Void = {},
        onConnectHealthKitTapped: @escaping () -> Void = {},
        onOpenProfileTapped: @escaping () -> Void = {}
    ) {
        self.summary = summary
        self.onEditGoalTapped = onEditGoalTapped
        self.onConnectHealthKitTapped = onConnectHealthKitTapped
        self.onOpenProfileTapped = onOpenProfileTapped
    }

    public var body: some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                headerRow
                heroCaloriesRow
                progressBar

                if summary.isPaused {
                    Text("Active calories goal is paused. Paused days never break your streak.")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }

                if summary.hasEstimate {
                    estimateRow
                }

                if summary.missingWeightForEstimate {
                    missingWeightSection
                }

                healthKitSection
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: ThemeSpacing.sm) {
            Text("ACTIVE CALORIES")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textPrimary)

            if summary.isPaused {
                statusPill("Paused")
            } else if summary.isGoalMet {
                statusPill("Goal met")
            }

            Spacer()

            Button("Edit goal", action: onEditGoalTapped)
                .buttonStyle(FilterChipButtonStyle(isSelected: false))
                .accessibilityLabel("Edit active calories goal and weekday schedule")
        }
    }

    private var heroCaloriesRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThemeSpacing.xs) {
            Text("\(Int(summary.totalActiveKcal.rounded()))")
                .font(ThemeTypography.metricDisplay)
                .foregroundStyle(ThemeColors.textPrimary)

            Text("/ \(summary.goalKcal) kcal")
                .font(ThemeTypography.bodyStrong)
                .foregroundStyle(ThemeColors.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Active calories")
        .accessibilityValue("\(Int(summary.totalActiveKcal.rounded())) of \(summary.goalKcal) kilocalories")
    }

    private var progressBar: some View {
        FitBodyProgressBar(
            progress: summary.progress,
            isPaused: summary.isPaused,
            onLightSurface: true
        )
        .accessibilityElement()
        .accessibilityLabel("Active calories progress")
        .accessibilityValue(
            summary.isPaused
                ? "Paused"
                : "\(Int((min(summary.progress, 1.0) * 100).rounded())) percent"
        )
    }

    private var estimateRow: some View {
        HStack(spacing: ThemeSpacing.sm) {
            Text("Manual workouts: \(Int(summary.manualEstimateKcal.rounded())) kcal")
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textPrimary)

            statusPill("Estimate")
            Spacer()
        }
    }

    private var missingWeightSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Add your weight in Profile to estimate workout calories.")
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textPrimary)

            Button("Open Profile", action: onOpenProfileTapped)
                .buttonStyle(SecondaryPillButtonStyle())
        }
    }

    @ViewBuilder
    private var healthKitSection: some View {
        if let hkKcal = summary.healthKitActiveKcal {
            Text("Apple Health active energy: \(Int(hkKcal.rounded())) kcal")
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)
        } else {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("No active energy in Apple Health (iPhone alone does not record active calories without an Apple Watch).")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                Button("Connect Apple Health Active Energy", action: onConnectHealthKitTapped)
                    .buttonStyle(SecondaryPillButtonStyle())
            }
        }
    }

    private func statusPill(_ title: String) -> some View {
        Text(title)
            .font(ThemeTypography.captionStrong)
            .foregroundStyle(ThemeColors.textPrimary)
            .padding(.horizontal, ThemeSpacing.sm)
            .padding(.vertical, ThemeSpacing.xxs)
            .background(ThemeColors.surface2)
            .clipShape(Capsule())
    }
}

#Preview("No HealthKit Active Energy + Estimate") {
    MoveProgressCard(
        summary: DailyMoveSummary(
            day: LocalDay.from(Date()),
            goalKcal: 400,
            healthKitActiveKcal: nil,
            manualEstimateKcal: 185,
            totalActiveKcal: 185,
            isPaused: false,
            hasEstimate: true,
            missingWeightForEstimate: false,
            deduplicatedWorkoutIds: []
        )
    )
    .padding()
    .background(ThemeColors.canvas)
}

#Preview("Paused") {
    MoveProgressCard(
        summary: DailyMoveSummary(
            day: LocalDay.from(Date()),
            goalKcal: 400,
            healthKitActiveKcal: nil,
            manualEstimateKcal: 0,
            totalActiveKcal: 0,
            isPaused: true,
            hasEstimate: false,
            missingWeightForEstimate: false,
            deduplicatedWorkoutIds: []
        )
    )
    .padding()
    .background(ThemeColors.canvas)
}
