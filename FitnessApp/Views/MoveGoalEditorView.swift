import SwiftUI
import FitnessContracts

public struct MoveGoalEditorView: View {
    private static let orderedWeekdays: [Weekday] = [
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ]

    @Environment(\.dismiss) private var dismiss
    @State private var defaultKcalText: String
    @State private var weekdayOverrides: [Weekday: String]
    @State private var pauseUntilDate: Date
    @State private var isPaused: Bool
    @State private var pausedFromDay: LocalDay?
    @State private var pausedUntilDay: LocalDay?
    @State private var inlineError: String?

    private let today: LocalDay
    private let onSaveGoals: (MoveGoals) async -> Bool
    private let onPause: (LocalDay?) async -> Bool
    private let onResume: () async -> Bool

    public init(
        initialGoals: MoveGoals,
        initialPauseState: PauseState,
        today: LocalDay = .from(Date()),
        onSaveGoals: @escaping (MoveGoals) async -> Bool,
        onPause: @escaping (LocalDay?) async -> Bool,
        onResume: @escaping () async -> Bool
    ) {
        self.today = today
        self.onSaveGoals = onSaveGoals
        self.onPause = onPause
        self.onResume = onResume

        _defaultKcalText = State(initialValue: "\(initialGoals.defaultDailyKcal)")
        var initialOverrides: [Weekday: String] = [:]
        for (day, kcal) in initialGoals.weekdayOverrides {
            initialOverrides[day] = "\(kcal)"
        }
        _weekdayOverrides = State(initialValue: initialOverrides)

        let todayDate = today.toDate() ?? Date()
        let initialUntilDate = initialPauseState.pausedUntilDay?.toDate() ?? todayDate
        _pauseUntilDate = State(initialValue: max(todayDate, initialUntilDate))
        _isPaused = State(initialValue: initialPauseState.isPaused(on: today))
        _pausedFromDay = State(initialValue: initialPauseState.pausedFromDay)
        _pausedUntilDay = State(initialValue: initialPauseState.pausedUntilDay)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                    headerSection
                    defaultGoalSection
                    weekdayOverridesSection
                    pauseSection

                    if let inlineError {
                        Text(inlineError)
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.errorOnDark)
                    }

                    Button("Save active calories goal") {
                        Task {
                            await saveAndDismiss()
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                }
                .padding(.horizontal, ThemeSpacing.lg)
                .padding(.vertical, ThemeSpacing.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ThemeColors.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .font(ThemeTypography.buttonSM)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .frame(minWidth: ThemeSizes.touchTargetMin, minHeight: ThemeSizes.touchTargetMin)
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
            Text("ACTIVE CALORIES GOAL")
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)

            Text("Set your daily burned-calorie goal (100–5,000 kcal) and optional weekday targets.")
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textSecondary)
        }
    }

    private var defaultGoalSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Default daily active calories goal")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            HStack(spacing: ThemeSpacing.sm) {
                Button {
                    adjustDefault(by: -50)
                } label: {
                    Image(systemName: "minus")
                        .foregroundStyle(ThemeColors.textPrimary)
                        .frame(width: ThemeSizes.touchTargetMin, height: ThemeSizes.touchTargetMin)
                        .background(ThemeColors.surface1)
                        .clipShape(Circle())
                }
                .buttonStyle(IconTouchTargetButtonStyle())
                .accessibilityLabel("Decrease default Active calories goal by 50 kilocalories")

                TextField("400", text: $defaultKcalText)
                    .keyboardType(.numberPad)
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, ThemeSpacing.md)
                    .frame(minHeight: ThemeSizes.touchTargetMin)
                    .background(ThemeColors.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.chip, style: .continuous))

                Text("kcal")
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)

                Button {
                    adjustDefault(by: 50)
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(ThemeColors.textPrimary)
                        .frame(width: ThemeSizes.touchTargetMin, height: ThemeSizes.touchTargetMin)
                        .background(ThemeColors.surface1)
                        .clipShape(Circle())
                }
                .buttonStyle(IconTouchTargetButtonStyle())
                .accessibilityLabel("Increase default Active calories goal by 50 kilocalories")
            }
        }
    }

    private var weekdayOverridesSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Goals by weekday")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            Text("Optional overrides for specific days of the week.")
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)

            VStack(spacing: ThemeSpacing.sm) {
                ForEach(Self.orderedWeekdays) { weekday in
                    weekdayRow(weekday)
                }
            }
        }
    }

    private func weekdayRow(_ weekday: Weekday) -> some View {
        let isCustom = weekdayOverrides[weekday] != nil
        return FitBodyCard(padding: ThemeSpacing.md) {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                HStack(spacing: ThemeSpacing.sm) {
                    Text(weekday.fullLabel)
                        .font(ThemeTypography.bodyStrong)
                        .foregroundStyle(ThemeColors.textPrimary)

                    Spacer()

                    Button(isCustom ? "Custom" : "Use default") {
                        if isCustom {
                            weekdayOverrides.removeValue(forKey: weekday)
                        } else {
                            let fallback = Int(defaultKcalText.trimmingCharacters(in: .whitespacesAndNewlines))
                                ?? MoveGoals.defaultKcal
                            let clamped = min(max(fallback, MoveGoals.allowedRange.lowerBound), MoveGoals.allowedRange.upperBound)
                            weekdayOverrides[weekday] = "\(clamped)"
                        }
                        inlineError = nil
                    }
                    .buttonStyle(FilterChipButtonStyle(isSelected: isCustom))
                }

                if isCustom {
                    HStack(spacing: ThemeSpacing.sm) {
                        TextField(
                            "400",
                            text: Binding(
                                get: { weekdayOverrides[weekday] ?? "\(MoveGoals.defaultKcal)" },
                                set: { weekdayOverrides[weekday] = $0 }
                            )
                        )
                        .keyboardType(.numberPad)
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .padding(.horizontal, ThemeSpacing.md)
                        .frame(minHeight: ThemeSizes.touchTargetMin)
                        .background(ThemeColors.surface1)
                        .overlay(
                            RoundedRectangle(cornerRadius: ThemeRadii.chip, style: .continuous)
                                .stroke(ThemeColors.hairline, lineWidth: ThemeSizes.borderWidth)
                        )

                        Text("kcal")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }
                }
            }
        }
    }

    private var pauseSection: some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                Text("Pause active calories goal")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                if isPaused {
                    Text(pausedStatusText)
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textPrimary)

                    Button("Resume active calories goal") {
                        Task {
                            if await onResume() {
                                isPaused = false
                                pausedFromDay = nil
                                pausedUntilDay = nil
                                inlineError = nil
                            }
                        }
                    }
                    .buttonStyle(SecondaryPillButtonStyle())
                } else {
                    Text("Taking a break? Paused days never break your streak.")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    Button("Pause indefinitely") {
                        Task {
                            if await onPause(nil) {
                                isPaused = true
                                pausedFromDay = today
                                pausedUntilDay = nil
                                inlineError = nil
                            }
                        }
                    }
                    .buttonStyle(SecondaryPillButtonStyle())

                    VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                        DatePicker(
                            "Pause through",
                            selection: $pauseUntilDate,
                            in: (today.toDate() ?? Date())...,
                            displayedComponents: .date
                        )
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .tint(ThemeColors.accentVolt)

                        Button("Pause until selected date") {
                            let untilDay = LocalDay.from(pauseUntilDate)
                            guard untilDay >= today else {
                                inlineError = FitnessError.invalidPauseRange.localizedDescription
                                return
                            }
                            Task {
                                if await onPause(untilDay) {
                                    isPaused = true
                                    pausedFromDay = today
                                    pausedUntilDay = untilDay
                                    inlineError = nil
                                }
                            }
                        }
                        .buttonStyle(SecondaryPillButtonStyle())
                    }
                }
            }
        }
    }

    private var pausedStatusText: String {
        if let until = pausedUntilDay {
            return "Active calories goal is paused through \(until.isoString). Paused days never break your streak."
        }
        if let from = pausedFromDay {
            return "Active calories goal is paused since \(from.isoString) until you resume."
        }
        return "Active calories goal is paused until you resume."
    }

    private func adjustDefault(by delta: Int) {
        let current = Int(defaultKcalText.trimmingCharacters(in: .whitespacesAndNewlines))
            ?? MoveGoals.defaultKcal
        let next = min(
            max(current + delta, MoveGoals.allowedRange.lowerBound),
            MoveGoals.allowedRange.upperBound
        )
        defaultKcalText = "\(next)"
        inlineError = nil
    }

    private func saveAndDismiss() async {
        inlineError = nil
        let trimmedDefault = defaultKcalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let defaultKcal = Int(trimmedDefault),
              MoveGoals.allowedRange.contains(defaultKcal) else {
            inlineError = FitnessError.invalidMoveGoal(kcal: Int(trimmedDefault) ?? 0).localizedDescription
            return
        }

        var parsedOverrides: [Weekday: Int] = [:]
        for (weekday, raw) in weekdayOverrides {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let kcal = Int(trimmed), MoveGoals.allowedRange.contains(kcal) else {
                inlineError = "\(weekday.fullLabel): \(FitnessError.invalidMoveGoal(kcal: Int(trimmed) ?? 0).localizedDescription)"
                return
            }
            parsedOverrides[weekday] = kcal
        }

        let updated = MoveGoals(
            defaultDailyKcal: defaultKcal,
            weekdayOverrides: parsedOverrides
        )
        if await onSaveGoals(updated) {
            dismiss()
        }
    }
}

private extension Weekday {
    var fullLabel: String {
        switch self {
        case .sunday: return "Sunday"
        case .monday: return "Monday"
        case .tuesday: return "Tuesday"
        case .wednesday: return "Wednesday"
        case .thursday: return "Thursday"
        case .friday: return "Friday"
        case .saturday: return "Saturday"
        }
    }
}

#Preview {
    MoveGoalEditorView(
        initialGoals: MoveGoals(defaultDailyKcal: 450, weekdayOverrides: [.monday: 500]),
        initialPauseState: .active(),
        onSaveGoals: { _ in true },
        onPause: { _ in true },
        onResume: { true }
    )
}
