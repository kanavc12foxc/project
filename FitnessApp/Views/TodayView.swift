import SwiftUI
import FitnessContracts

public struct TodayView: View {
    private static let safetyFallbackMessage = "If you're experiencing pain, chest symptoms, fainting, feeling unwell, or signs of disordered eating, please pause exercise and talk to a qualified healthcare professional."

    @Environment(\.scenePhase) private var scenePhase
    @Bindable private var viewModel: TodayViewModel
    private let historyViewModel: HistoryViewModel?
    @State private var showClearPainConfirmation = false
    @State private var showMoveGoalEditor = false
    @State private var showCustomSummarySheet = false
    @State private var lastLoadAt: Date?
    private let onLogWorkoutTapped: () -> Void
    private let onOpenProfileTapped: () -> Void

    public init(
        viewModel: TodayViewModel,
        historyViewModel: HistoryViewModel? = nil,
        onLogWorkoutTapped: @escaping () -> Void = {},
        onOpenProfileTapped: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.historyViewModel = historyViewModel
        self.onLogWorkoutTapped = onLogWorkoutTapped
        self.onOpenProfileTapped = onOpenProfileTapped
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                    headerSection

                    if viewModel.isLoading && viewModel.tip == nil {
                        ProgressView()
                            .tint(ThemeColors.accentVolt)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, ThemeSpacing.xxl)
                    } else if let error = viewModel.errorMessage {
                        if viewModel.isSafetyCheckInActive {
                            SafetyPauseCard(message: Self.safetyFallbackMessage)
                        }
                        Text(error)
                            .font(ThemeTypography.bodyMD)
                            .foregroundStyle(ThemeColors.errorOnDark)
                    } else if let tip = viewModel.tip {
                        heroSection(tip)

                        if let mainAction = mainButtonConfig(for: tip) {
                            Button(mainAction.title, action: mainAction.action)
                                .buttonStyle(PrimaryPillButtonStyle())
                        }

                        if !viewModel.isSafetyHold {
                            if let historyViewModel {
                                stage4NavigationRow(historyViewModel: historyViewModel)
                            }

                            if viewModel.summaryPreferences.showMoveProgress,
                               let moveSummary = viewModel.moveSummary {
                                MoveProgressCard(
                                    summary: moveSummary,
                                    onEditGoalTapped: { showMoveGoalEditor = true },
                                    onConnectHealthKitTapped: {
                                        Task {
                                            await viewModel.connectHealthKitActiveEnergy()
                                        }
                                    },
                                    onOpenProfileTapped: onOpenProfileTapped
                                )
                            }

                            metricsBlock(tip)

                            if viewModel.summaryPreferences.showTrends,
                               let trendSentence = viewModel.recentTrendsSentence {
                                trendsSummaryCard(trendSentence)
                            }

                            if viewModel.summaryPreferences.showAwards {
                                milestonesSummaryCard(viewModel.awards)
                            }

                            Button("Customize summary") {
                                showCustomSummarySheet = true
                            }
                            .buttonStyle(SecondaryPillButtonStyle())
                        }
                    }

                    Text(viewModel.tip?.disclaimer ?? DailyTip.defaultDisclaimer)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
                .padding(.horizontal, ThemeSpacing.lg)
                .padding(.vertical, ThemeSpacing.xl)
            }
            .background(ThemeColors.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .onAppear {
            triggerLoadIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                triggerLoadIfNeeded()
            }
        }
        .alert(
            "Clear pain pause?",
            isPresented: $showClearPainConfirmation
        ) {
            Button("Confirm clearance") {
                Task {
                    await viewModel.clearPainHold()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only clear this pause if pain has resolved or a healthcare professional cleared you to resume.")
        }
        .sheet(isPresented: $showMoveGoalEditor) {
            MoveGoalEditorView(
                initialGoals: viewModel.moveGoals,
                initialPauseState: viewModel.pauseState,
                onSaveGoals: { goals in
                    await viewModel.saveMoveGoals(goals)
                },
                onPause: { untilDay in
                    await viewModel.pauseMoveGoal(until: untilDay)
                },
                onResume: {
                    await viewModel.resumeMoveGoal()
                }
            )
        }
        .sheet(isPresented: $showCustomSummarySheet) {
            CustomSummarySheet(
                initialPreferences: viewModel.summaryPreferences,
                onSave: { prefs in
                    await viewModel.saveSummaryPreferences(prefs)
                }
            )
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
            HStack(alignment: .center, spacing: ThemeSpacing.sm) {
                Text("TODAY")
                    .font(ThemeTypography.captionStrong)
                    .foregroundStyle(ThemeColors.accentVolt)

                Spacer()

                if viewModel.migrationErrorMessage == nil {
                    Button(viewModel.isSafetyCheckInActive ? "Clear pain" : "Pain / unwell") {
                        Task {
                            await viewModel.toggleSafetyCheckIn()
                        }
                    }
                    .buttonStyle(FilterChipButtonStyle(isSelected: false))
                    .accessibilityLabel(
                        viewModel.isSafetyCheckInActive
                            ? "Clear today's pain or unwell check-in"
                            : "Flag pain, chest symptoms, fainting, or feeling unwell"
                    )
                }
            }

            Text(heroTitle)
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.textPrimary)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var heroTitle: String {
        if let tip = viewModel.tip {
            switch tip.action {
            case .workout: return "WORKOUT"
            case .walk: return "WALK"
            case .rest: return "REST"
            }
        }
        return viewModel.isSafetyCheckInActive ? "REST" : "TODAY"
    }

    @ViewBuilder
    private func heroSection(_ tip: DailyTip) -> some View {
        if let safetyMessage = tip.safetyMessage {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                SafetyPauseCard(message: safetyMessage)

                if tip.matchedRule == .painFeedbackHold {
                    Button("Clear pain pause") {
                        showClearPainConfirmation = true
                    }
                    .buttonStyle(SecondaryPillButtonStyle())

                    Button("Open Workouts", action: onLogWorkoutTapped)
                        .buttonStyle(SecondaryPillButtonStyle())
                } else if tip.matchedRule == .tooHardFloorHold {
                    Button("Open Workouts", action: onLogWorkoutTapped)
                        .buttonStyle(SecondaryPillButtonStyle())
                } else if tip.matchedRule == .movementLimitHold || tip.matchedRule == .noEligibleExercises {
                    Button("Review profile", action: onOpenProfileTapped)
                        .buttonStyle(SecondaryPillButtonStyle())
                }
            }
        } else if tip.action == .workout && !tip.isProfileComplete {
            if viewModel.summaryPreferences.showDailyTip {
                VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    Text(tip.reason.oneLineReason)
                        .font(ThemeTypography.bodyStrong)
                        .foregroundStyle(ThemeColors.textPrimary)

                    profilePromptCard
                }
            }
        } else if viewModel.summaryPreferences.showDailyTip {
            Text(tip.reason.oneLineReason)
                .font(ThemeTypography.bodyStrong)
                .foregroundStyle(ThemeColors.textPrimary)
        }
    }

    private func stage4NavigationRow(historyViewModel: HistoryViewModel) -> some View {
        HStack(spacing: ThemeSpacing.sm) {
            NavigationLink {
                HistoryView(viewModel: historyViewModel)
            } label: {
                Text("History")
                    .font(ThemeTypography.buttonSM)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .padding(.horizontal, ThemeSpacing.lg)
                    .frame(minHeight: ThemeSizes.touchTargetMin)
                    .frame(maxWidth: .infinity)
                    .background(ThemeColors.surface2)
                    .clipShape(Capsule())
            }

            NavigationLink {
                TrendsAwardsView(viewModel: historyViewModel)
            } label: {
                Text("Trends & Milestones")
                    .font(ThemeTypography.buttonSM)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .padding(.horizontal, ThemeSpacing.lg)
                    .frame(minHeight: ThemeSizes.touchTargetMin)
                    .frame(maxWidth: .infinity)
                    .background(ThemeColors.surface2)
                    .clipShape(Capsule())
            }
        }
    }

    private func trendsSummaryCard(_ sentence: String) -> some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("TRENDS")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text(sentence)
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textPrimary)
            }
        }
    }

    private func milestonesSummaryCard(_ awards: [AwardItem]) -> some View {
        let earnedCount = awards.filter { $0.earnedOn != nil }.count
        let latestEarned = awards
            .filter { $0.earnedOn != nil }
            .sorted { ($0.earnedOn ?? LocalDay(year: 1970, month: 1, day: 1)) > ($1.earnedOn ?? LocalDay(year: 1970, month: 1, day: 1)) }
            .first

        return FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("MILESTONES")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text(awards.isEmpty ? "No milestones recorded yet." : "\(earnedCount) of \(awards.count) earned")
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)

                if let latestEarned, let earnedOn = latestEarned.earnedOn {
                    Text("Latest: \(latestEarned.title) (\(earnedOn.isoString))")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            }
        }
    }

    private func mainButtonConfig(for tip: DailyTip) -> (title: String, action: () -> Void)? {
        guard tip.safetyMessage == nil,
              !viewModel.isSafetyCheckInActive,
              viewModel.errorMessage == nil,
              viewModel.migrationErrorMessage == nil else {
            return nil
        }
        if tip.action == .workout && !tip.isProfileComplete {
            return ("Complete profile", onOpenProfileTapped)
        }
        if tip.action == .workout && tip.isProfileComplete && tip.workoutPlan != nil {
            return ("View workout", onLogWorkoutTapped)
        }
        return ("Log workout", onLogWorkoutTapped)
    }

    private var profilePromptCard: some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("Finish your profile")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text("Add your age (18+) and any movement limits to unlock today's beginner workout plan.")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
    }

    private func metricsBlock(_ tip: DailyTip) -> some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            if viewModel.summaryPreferences.showWeeklyWorkouts {
                statCard(
                    title: "WEEKLY WORKOUTS",
                    heroValue: "\(tip.weeklyWorkoutsCompleted)",
                    goalSuffix: "/ \(tip.weeklyWorkoutTarget)",
                    progress: tip.weeklyWorkoutTarget > 0
                        ? Double(tip.weeklyWorkoutsCompleted) / Double(tip.weeklyWorkoutTarget)
                        : nil
                )
            }

            if viewModel.summaryPreferences.showSteps {
                statCard(
                    title: "STEPS",
                    heroValue: tip.stepSummary.todaySteps.map { $0.formatted() } ?? "Unavailable",
                    goalSuffix: tip.stepSummary.todaySteps != nil ? "/ \(tip.dailyStepGoal.formatted())" : nil,
                    progress: tip.stepSummary.todaySteps.map {
                        tip.dailyStepGoal > 0 ? Double($0) / Double(tip.dailyStepGoal) : 0
                    }
                )

                statCard(
                    title: "DISTANCE",
                    heroValue: formattedDistance(tip.stepSummary.todayDistanceMeters),
                    goalSuffix: nil,
                    progress: nil
                )

                statCard(
                    title: "7-DAY AVERAGE",
                    heroValue: formattedAverage(tip.stepSummary),
                    goalSuffix: tip.stepSummary.sevenDayAverageSteps != nil ? "steps" : nil,
                    progress: nil
                )
            }

            if viewModel.summaryPreferences.showWeeklyWorkouts {
                statCard(
                    title: "RECENT WORKOUTS",
                    heroValue: recentWorkoutsText(tip),
                    goalSuffix: nil,
                    progress: nil,
                    useMetricFont: false
                )
            }
        }
    }

    private func statCard(
        title: String,
        heroValue: String,
        goalSuffix: String?,
        progress: Double?,
        useMetricFont: Bool = true
    ) -> some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                Text(title)
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                HStack(alignment: .firstTextBaseline, spacing: ThemeSpacing.xs) {
                    Text(heroValue)
                        .font(useMetricFont ? ThemeTypography.metricDisplay : ThemeTypography.bodyStrong)
                        .foregroundStyle(ThemeColors.textPrimary)

                    if let goalSuffix {
                        Text(goalSuffix)
                            .font(ThemeTypography.bodyStrong)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }
                }

                if let progress {
                    FitBodyProgressBar(
                        progress: progress,
                        isPaused: false,
                        onLightSurface: true
                    )
                }
            }
        }
    }

    private func formattedDistance(_ meters: Double?) -> String {
        guard let meters else { return "Unavailable" }
        let km = meters / 1000.0
        return String(format: "%.2f km", km)
    }

    private func formattedAverage(_ summary: StepSummary) -> String {
        guard let avg = summary.sevenDayAverageSteps else { return "Unavailable" }
        if summary.sevenDaySampleCount < 7 {
            return "\(avg.formatted()) (\(summary.sevenDaySampleCount)/7 days)"
        }
        return avg.formatted()
    }

    private func triggerLoadIfNeeded() {
        guard !viewModel.isLoading else { return }
        lastLoadAt = Date()
        Task {
            await viewModel.load()
        }
    }

    private func recentWorkoutsText(_ tip: DailyTip) -> String {
        let yesterday = tip.workedOutYesterday ? "Yes" : "No"
        let twoDaysAgo = tip.workedOutTwoDaysAgo ? "Yes" : "No"
        return "Yesterday: \(yesterday) · 2d ago: \(twoDaysAgo)"
    }
}

#Preview("Walk") {
    TodayView(
        viewModel: TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWalkTip),
            store: PreviewLocalStore()
        )
    )
}

#Preview("Workout Plan") {
    TodayView(
        viewModel: TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleWorkoutPlanTip),
            store: PreviewLocalStore()
        )
    )
}

#Preview("Profile Incomplete") {
    TodayView(
        viewModel: TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleProfileIncompleteTip),
            store: PreviewLocalStore()
        )
    )
}

#Preview("Safety Hold") {
    TodayView(
        viewModel: TodayViewModel(
            tipProvider: PreviewDailyTipProvider(tip: PreviewDailyTipProvider.sampleSafetyTip),
            store: PreviewLocalStore()
        )
    )
}
