import SwiftUI
import FitnessContracts
import FitnessData

public struct HistoryView: View {
    @Bindable private var viewModel: HistoryViewModel

    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                periodSelector
                dateNavigationRow

                if let error = viewModel.errorMessage {
                    FitBodyCard {
                        Text(error)
                            .font(ThemeTypography.bodyMD)
                            .foregroundStyle(ThemeColors.errorOnLight)
                    }
                }

                if viewModel.isLoading && viewModel.periodSummary == nil {
                    ProgressView()
                        .tint(ThemeColors.accentVolt)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, ThemeSpacing.xxl)
                } else if let summary = viewModel.periodSummary {
                    if summary.isEmpty {
                        emptyPeriodCard
                    } else {
                        totalsSection(summary)
                        if !summary.workouts.isEmpty {
                            workoutsSection(summary.workouts)
                        }
                    }
                }
            }
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.vertical, ThemeSpacing.xl)
        }
        .background(ThemeColors.canvas.ignoresSafeArea())
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await viewModel.load()
            }
        }
    }

    private var periodSelector: some View {
        HStack(spacing: ThemeSpacing.sm) {
            ForEach(HistoryPeriod.allCases) { period in
                Button(periodLabel(for: period)) {
                    viewModel.selectPeriod(period)
                }
                .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedPeriod == period))
            }
        }
    }

    private var dateNavigationRow: some View {
        HStack(spacing: ThemeSpacing.md) {
            Button {
                viewModel.stepBackward()
            } label: {
                Image(systemName: "chevron.left")
                    .font(ThemeTypography.buttonMD)
                    .foregroundStyle(ThemeColors.textPrimary)
            }
            .buttonStyle(IconTouchTargetButtonStyle())
            .accessibilityLabel("Previous period")

            Spacer()

            Text(viewModel.periodTitle)
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textPrimary)
                .multilineTextAlignment(.center)

            Spacer()

            Button {
                viewModel.stepForward()
            } label: {
                Image(systemName: "chevron.right")
                    .font(ThemeTypography.buttonMD)
                    .foregroundStyle(viewModel.canStepForward ? ThemeColors.textPrimary : ThemeColors.trackOnDark)
            }
            .buttonStyle(IconTouchTargetButtonStyle())
            .disabled(!viewModel.canStepForward)
            .accessibilityLabel("Next period")
        }
        .padding(.vertical, ThemeSpacing.xs)
    }

    private var emptyPeriodCard: some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("No recorded activity")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text("No activity or workouts were recorded for this period.")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
    }

    private func totalsSection(_ summary: PeriodLogSummary) -> some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            FitBodyCard {
                VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                    HStack(alignment: .center, spacing: ThemeSpacing.sm) {
                        Text("ACTIVE CALORIES")
                            .font(ThemeTypography.headingMD)
                            .foregroundStyle(ThemeColors.textPrimary)

                        Spacer()

                        if summary.hasEstimate {
                            Text("Estimate")
                                .font(ThemeTypography.captionStrong)
                                .foregroundStyle(ThemeColors.textPrimary)
                                .padding(.horizontal, ThemeSpacing.sm)
                                .padding(.vertical, ThemeSpacing.xxs)
                                .background(ThemeColors.surface2)
                                .clipShape(Capsule())
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: ThemeSpacing.xs) {
                        Text("\(Int(summary.totalActiveKcal.rounded()).formatted())")
                            .font(ThemeTypography.metricDisplay)
                            .foregroundStyle(ThemeColors.textPrimary)

                        if summary.totalGoalKcal > 0 {
                            Text("/ \(summary.totalGoalKcal.formatted()) kcal")
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textSecondary)
                        } else {
                            Text("kcal")
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textSecondary)
                        }
                    }

                    if summary.pausedDaysCount > 0 {
                        Text("\(summary.pausedDaysCount) paused \(summary.pausedDaysCount == 1 ? "day" : "days") in this period")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }
                }
            }

            metricCard(
                title: "STEPS",
                value: summary.totalSteps.map { $0.formatted() } ?? "Unavailable"
            )

            metricCard(
                title: "DISTANCE",
                value: formattedDistance(summary.totalDistanceMeters)
            )

            metricCard(
                title: "WORKOUTS",
                value: "\(summary.workoutCount)"
            )
        }
    }

    private func workoutsSection(_ workouts: [WorkoutEntry]) -> some View {
        LazyVStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text("LOGGED WORKOUTS")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            ForEach(workouts) { workout in
                FitBodyCard {
                    HStack(alignment: .center, spacing: ThemeSpacing.md) {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                            Text(workout.kind.rawValue.capitalized)
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textPrimary)
                            Text(workout.day.isoString)
                                .font(ThemeTypography.captionMD)
                                .foregroundStyle(ThemeColors.textSecondary)
                        }

                        Spacer()

                        Text("\(workout.durationMinutes) min")
                            .font(ThemeTypography.bodyStrong)
                            .foregroundStyle(ThemeColors.textPrimary)
                    }
                }
            }
        }
    }

    private func metricCard(title: String, value: String) -> some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text(title)
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text(value)
                    .font(ThemeTypography.metricDisplay)
                    .foregroundStyle(ThemeColors.textPrimary)
            }
        }
    }

    private func periodLabel(for period: HistoryPeriod) -> String {
        switch period {
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Month"
        }
    }

    private func formattedDistance(_ meters: Double?) -> String {
        guard let meters else { return "Unavailable" }
        let km = meters / 1000.0
        return String(format: "%.2f km", km)
    }
}
