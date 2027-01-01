import SwiftUI
import FitnessContracts

public struct LogWorkoutView: View {
    @Bindable private var viewModel: LogWorkoutViewModel
    @FocusState private var isDurationFocused: Bool
    @State private var showClearPainConfirmation = false
    @State private var showClearTooHardConfirmation = false
    @State private var expandedExerciseId: String?
    @State private var showGuidedWorkout = false

    public init(viewModel: LogWorkoutViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                    Text("LOG WORKOUT")
                        .font(ThemeTypography.heroDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text("Everyday walking steps come automatically from Apple Health. Log intentional workout sessions here.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }

                if viewModel.isAnySafetyHoldActive {
                    SafetyPauseCard(
                        message: "Please pause workouts and talk to a healthcare or exercise professional before resuming."
                    )
                } else if let cooldownUntil = viewModel.guidedWorkoutCooldownUntil {
                    FitBodyCard(padding: ThemeSpacing.md) {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                            Text("RECOVERY WINDOW")
                                .font(ThemeTypography.headingMD)
                                .foregroundStyle(ThemeColors.accentVolt)
                            Text("Nice work completing your guided workout. Your next workout unlocks at \(cooldownUntil.formatted(date: .abbreviated, time: .shortened)).")
                                .font(ThemeTypography.bodyMD)
                                .foregroundStyle(ThemeColors.textSecondary)
                        }
                    }
                } else if let plan = viewModel.todayWorkoutPlan {
                    todayPlanSection(plan)
                }

                progressionStatusCard

                VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    DatePicker(
                        "Date",
                        selection: $viewModel.selectedDate,
                        in: viewModel.allowedDateRange,
                        displayedComponents: .date
                    )
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .tint(ThemeColors.accentVolt)

                    Text("Type")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: ThemeSpacing.sm) {
                            ForEach(WorkoutKind.allCases) { kind in
                                Button(kind.rawValue.capitalized) {
                                    viewModel.selectedKind = kind
                                }
                                .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedKind == kind))
                            }
                        }
                    }

                    if viewModel.selectedKind == .other {
                        DarkStyledTextField("Describe workout type", text: $viewModel.otherKindText)
                    }

                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text("Duration (minutes, 1–300)")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)

                        HStack(spacing: ThemeSpacing.sm) {
                            DarkStyledTextField("30", text: $viewModel.durationText, keyboard: .numberPad)
                                .focused($isDurationFocused)

                            if isDurationFocused {
                                Button("Done") {
                                    isDurationFocused = false
                                }
                                .buttonStyle(FilterChipButtonStyle(isSelected: false))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text("Post-workout feedback (optional)")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 120), spacing: ThemeSpacing.sm)],
                            alignment: .leading,
                            spacing: ThemeSpacing.sm
                        ) {
                            ForEach(WorkoutFeedbackRating.allCases) { rating in
                                Button(rating.displayTitle) {
                                    isDurationFocused = false
                                    viewModel.toggleFeedbackSelection(rating)
                                }
                                .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedFeedback == rating))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }

                    if let error = viewModel.inlineError {
                        Text(error)
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.errorOnDark)
                    }

                    Button("Save workout") {
                        isDurationFocused = false
                        viewModel.saveWorkout()
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                }

                if !viewModel.isAnySafetyHoldActive {
                    exerciseGallerySection
                }

                savedWorkoutsSection
            }
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.vertical, ThemeSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ThemeColors.canvas.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isDurationFocused = false
                }
            }
        }
        .onAppear {
            expandedExerciseId = nil
            viewModel.load()
            Task {
                await viewModel.loadTodayPlan()
            }
        }
        .alert(
            "Clear pain pause?",
            isPresented: $showClearPainConfirmation
        ) {
            Button("Confirm clearance") {
                viewModel.clearPainPause()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only clear this pause if pain has resolved or a healthcare professional cleared you to resume.")
        }
        .alert(
            "Clear too-hard pause?",
            isPresented: $showClearTooHardConfirmation
        ) {
            Button("Confirm clearance") {
                viewModel.clearTooHardPause()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only clear this pause after asking a healthcare or exercise professional.")
        }
        .fullScreenCover(isPresented: $showGuidedWorkout) {
            if let plan = viewModel.todayWorkoutPlan {
                GuidedWorkoutView(
                    plan: plan,
                    onLogSession: { minutes, isPartial in
                        viewModel.logGuidedWorkout(durationMinutes: minutes, isPartial: isPartial)
                    },
                    onSubmitFeedback: { workoutId, rating in
                        if let entry = viewModel.workouts.first(where: { $0.id == workoutId }) {
                            viewModel.submitFeedback(rating, for: entry)
                        }
                    }
                )
            }
        }
    }

    private var progressionStatusCard: some View {
        FitBodyCard {
            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                Text("Progression")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text(viewModel.progressionStatusText)
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)

                if viewModel.progressionState.isPausedForPain {
                    Text("Pain feedback paused progression. Talk to a healthcare professional before resuming, then clear the pause when ready.")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    Button("Clear pain pause") {
                        showClearPainConfirmation = true
                    }
                    .buttonStyle(SecondaryPillButtonStyle())
                } else if viewModel.progressionState.isPausedForTooHard {
                    Text("2 × 8 felt too hard. Pause this exercise and ask a healthcare or exercise professional before continuing.")
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    Button("Clear too-hard pause") {
                        showClearTooHardConfirmation = true
                    }
                    .buttonStyle(SecondaryPillButtonStyle())
                } else {
                    if let suggestion = viewModel.progressionState.pendingSuggestion {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                            Text("Suggested harder step: \(suggestion.sets) sets × \(suggestion.reps) reps")
                                .font(ThemeTypography.captionMD)
                                .foregroundStyle(ThemeColors.textPrimary)

                            HStack(spacing: ThemeSpacing.sm) {
                                Button("Confirm \(suggestion.sets)×\(suggestion.reps)") {
                                    viewModel.acceptProgressionSuggestion()
                                }
                                .buttonStyle(PrimaryPillButtonStyle())

                                Button("Keep current") {
                                    viewModel.dismissProgressionSuggestion()
                                }
                                .buttonStyle(SecondaryPillButtonStyle())
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text("Manual pick:")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: ThemeSpacing.sm),
                                GridItem(.flexible(), spacing: ThemeSpacing.sm)
                            ],
                            alignment: .leading,
                            spacing: ThemeSpacing.sm
                        ) {
                            Button("2 sets") {
                                viewModel.setManualPrescription(sets: 2, reps: viewModel.progressionState.reps)
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.progressionState.sets == 2))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button("3 sets") {
                                viewModel.setManualPrescription(sets: 3, reps: viewModel.progressionState.reps)
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.progressionState.sets == 3))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button("-1 rep") {
                                viewModel.setManualPrescription(
                                    sets: viewModel.progressionState.sets,
                                    reps: max(8, viewModel.progressionState.reps - 1)
                                )
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: false))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button("+1 rep") {
                                viewModel.setManualPrescription(
                                    sets: viewModel.progressionState.sets,
                                    reps: min(15, viewModel.progressionState.reps + 1)
                                )
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: false))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func todayPlanSection(_ plan: WorkoutPlan) -> some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            HStack {
                Text("Today's workout plan")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.accentVolt)
                Spacer()
                Text(plan.targetRIRLabel)
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }

            Button("Start guided workout") {
                showGuidedWorkout = true
            }
            .buttonStyle(PrimaryPillButtonStyle(usesVolt: true))

            ForEach(plan.exercises) { item in
                let cardKey = "plan-\(item.id)"
                let subtitle = item.exercise.usesTimer
                    ? "\(item.exercise.category.displayTitle) · \(item.sets) sets × \(item.exercise.defaultDurationSeconds ?? item.holdSeconds)s timer"
                    : "\(item.exercise.category.displayTitle) · \(item.sets) sets × \(item.reps) reps"
                compactExerciseCard(
                    cardKey: cardKey,
                    exercise: item.exercise,
                    subtitle: subtitle,
                    timerSeconds: item.exercise.usesTimer ? (item.exercise.defaultDurationSeconds ?? item.holdSeconds) : nil
                )
            }

            Text(plan.sourceNote)
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)
        }
    }

    private var exerciseGallerySection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text("Exercise library")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Equipment (updates plan)")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: ThemeSpacing.sm) {
                        ForEach(EquipmentItem.allCases) { item in
                            Button(item.displayTitle) {
                                isDurationFocused = false
                                Task {
                                    await viewModel.toggleEquipment(item)
                                }
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedEquipment.contains(item)))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Type")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: ThemeSpacing.sm) {
                        Button("All") {
                            isDurationFocused = false
                            viewModel.selectedCategory = nil
                            expandedExerciseId = nil
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedCategory == nil))

                        ForEach(ExerciseCategory.allCases) { category in
                            Button(category.displayTitle) {
                                isDurationFocused = false
                                viewModel.selectedCategory = category
                                expandedExerciseId = nil
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedCategory == category))
                        }
                    }
                }
            }

            let filteredExercises = viewModel.filteredLibraryExercises
            if filteredExercises.isEmpty {
                FitBodyCard(padding: ThemeSpacing.md) {
                    Text("No exercises match the selected equipment, type, and movement limits.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    ForEach(filteredExercises) { exercise in
                        let cardKey = "lib-\(exercise.id)"
                        let prescription = exercise.usesTimer
                            ? "\(exercise.defaultDurationSeconds ?? 30)s timer"
                            : "\(viewModel.progressionState.sets) × \(viewModel.progressionState.reps) reps"
                        let subtitle = "\(exercise.category.displayTitle) · \(exercise.equipment.displayTitle) · \(prescription)"
                        compactExerciseCard(
                            cardKey: cardKey,
                            exercise: exercise,
                            subtitle: subtitle,
                            timerSeconds: exercise.usesTimer ? (exercise.defaultDurationSeconds ?? 30) : nil
                        )
                    }
                }
            }
        }
    }

    private func compactExerciseCard(
        cardKey: String,
        exercise: ExerciseItem,
        subtitle: String,
        timerSeconds: Int?
    ) -> some View {
        let isExpanded = expandedExerciseId == cardKey
        return FitBodyCard(padding: ThemeSpacing.md) {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                Button {
                    isDurationFocused = false
                    withAnimation(.easeInOut(duration: 0.2)) {
                        expandedExerciseId = isExpanded ? nil : cardKey
                    }
                } label: {
                    HStack(spacing: ThemeSpacing.md) {
                        Image("exercise-\(exercise.id)")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .background(ThemeColors.surface1)
                            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.badge, style: .continuous))

                        VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                            Text(exercise.name)
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textPrimary)
                                .lineLimit(1)

                            Text(subtitle)
                                .font(ThemeTypography.captionMD)
                                .foregroundStyle(ThemeColors.textSecondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "Collapse \(exercise.name)" : "Expand \(exercise.name)")

                if isExpanded {
                    AnimatedExerciseImageView(exerciseId: exercise.id)
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .background(Color(white: 0.96))
                        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.badge, style: .continuous))

                    if let timerSeconds {
                        ExerciseCountdownTimerView(totalSeconds: timerSeconds)
                    }

                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text("Steps")
                            .font(ThemeTypography.captionStrong)
                            .foregroundStyle(ThemeColors.textSecondary)

                        ForEach(Array(exercise.steps.enumerated()), id: \.offset) { index, step in
                            Text("\(index + 1). \(step)")
                                .font(ThemeTypography.bodyMD)
                                .foregroundStyle(ThemeColors.textPrimary)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text("Safety note")
                            .font(ThemeTypography.captionStrong)
                            .foregroundStyle(ThemeColors.textSecondary)
                        Text(exercise.safetyNote)
                            .font(ThemeTypography.bodyMD)
                            .foregroundStyle(ThemeColors.textPrimary)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
        }
    }

    private var savedWorkoutsSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Saved workouts")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            if viewModel.workouts.isEmpty {
                Text("No workouts logged yet.")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            } else {
                let latestWorkoutId = viewModel.workouts.first?.id
                ForEach(viewModel.workouts) { entry in
                    FitBodyCard(padding: ThemeSpacing.md) {
                        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                            HStack {
                                VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                                    Text("\(entry.kind.rawValue.capitalized)\(entry.otherNote.map { " (\($0))" } ?? "") · \(entry.durationMinutes) min")
                                        .font(ThemeTypography.bodyStrong)
                                        .foregroundStyle(ThemeColors.textPrimary)
                                    Text(entry.day.isoString)
                                        .font(ThemeTypography.captionMD)
                                        .foregroundStyle(ThemeColors.textSecondary)
                                    if let feedback = viewModel.feedbackByWorkoutId[entry.id] {
                                        Text("Feedback: \(feedback.rating.displayTitle)")
                                            .font(ThemeTypography.captionMD)
                                            .foregroundStyle(ThemeColors.textSecondary)
                                    }
                                }
                                Spacer()
                                Button {
                                    viewModel.deleteWorkout(id: entry.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(ThemeColors.textPrimary)
                                }
                                .buttonStyle(IconTouchTargetButtonStyle())
                                .accessibilityLabel("Delete workout")
                            }

                            if entry.id == latestWorkoutId, viewModel.feedbackByWorkoutId[entry.id] == nil {
                                VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                                    Text("Rate latest workout")
                                        .font(ThemeTypography.captionStrong)
                                        .foregroundStyle(ThemeColors.textSecondary)

                                    LazyVGrid(
                                        columns: [GridItem(.adaptive(minimum: 120), spacing: ThemeSpacing.sm)],
                                        alignment: .leading,
                                        spacing: ThemeSpacing.sm
                                    ) {
                                        ForEach(WorkoutFeedbackRating.allCases) { rating in
                                            Button(rating.displayTitle) {
                                                viewModel.submitFeedback(rating, for: entry)
                                            }
                                            .buttonStyle(FilterChipButtonStyle(isSelected: false))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ExerciseCountdownTimerView: View {
    let totalSeconds: Int
    @State private var remainingSeconds: Int
    @State private var isRunning = false

    init(totalSeconds: Int) {
        self.totalSeconds = max(5, totalSeconds)
        self._remainingSeconds = State(initialValue: max(5, totalSeconds))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Countdown timer")
                .font(ThemeTypography.captionStrong)
                .foregroundStyle(ThemeColors.accentVolt)

            HStack(spacing: ThemeSpacing.md) {
                Text(formattedTime)
                    .font(ThemeTypography.metricDisplay)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .monospacedDigit()

                Spacer()

                Button(isRunning ? "Pause" : (remainingSeconds == 0 ? "Done" : "Start")) {
                    if remainingSeconds == 0 {
                        remainingSeconds = totalSeconds
                        isRunning = true
                    } else {
                        isRunning.toggle()
                    }
                }
                .buttonStyle(FilterChipButtonStyle(isSelected: isRunning))

                Button("Reset") {
                    isRunning = false
                    remainingSeconds = totalSeconds
                }
                .buttonStyle(FilterChipButtonStyle(isSelected: false))
            }
        }
        .padding(ThemeSpacing.md)
        .background(ThemeColors.canvas)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.chip, style: .continuous))
        .task(id: isRunning) {
            guard isRunning else { return }
            while !Task.isCancelled && isRunning {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled && isRunning else { break }
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        isRunning = false
                    }
                } else {
                    isRunning = false
                }
            }
        }
    }

    private var formattedTime: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

#Preview {
    LogWorkoutView(
        viewModel: LogWorkoutViewModel(store: PreviewLocalStore())
    )
}
