import SwiftUI
import FitnessContracts

/// Full-screen guided workout player opened from the personal plan on Workouts.
/// Shows one exercise at a time in order, with reps DONE button, timed-hold ring,
/// rest countdown, skip/pause, early-exit prompt, single automatic log on finish,
/// and optional feedback.
public struct GuidedWorkoutView: View {
    private enum Phase {
        case activeExercise
        case rest
        case finished
        case feedback
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let plan: WorkoutPlan
    private let onLogSession: (Int, Bool) -> UUID?
    private let onSubmitFeedback: (UUID, WorkoutFeedbackRating) -> Void

    @State private var exerciseIndex = 0
    @State private var setNumber = 1
    @State private var phase: Phase = .activeExercise
    @State private var isPaused = false
    @State private var showExitPrompt = false

    @State private var remainingSeconds = 30
    @State private var totalTimerSeconds = 30
    @State private var elapsedSeconds = 0
    @State private var completedSets = 0

    @State private var didLogSession = false
    @State private var loggedWorkoutId: UUID?
    @State private var selectedRating: WorkoutFeedbackRating = .justRight
    @State private var hapticTrigger = 0

    private let restDurationSeconds = 30

    public init(
        plan: WorkoutPlan,
        onLogSession: @escaping (Int, Bool) -> UUID?,
        onSubmitFeedback: @escaping (UUID, WorkoutFeedbackRating) -> Void
    ) {
        self.plan = plan
        self.onLogSession = onLogSession
        self.onSubmitFeedback = onSubmitFeedback
    }

    private var currentItem: PrescribedExercise? {
        guard plan.exercises.indices.contains(exerciseIndex) else { return nil }
        return plan.exercises[exerciseIndex]
    }

    private var totalSets: Int {
        plan.exercises.reduce(0) { $0 + $1.sets }
    }

    public var body: some View {
        ZStack {
            ThemeColors.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                if phase == .activeExercise || phase == .rest {
                    topBar
                        .padding(.horizontal, ThemeSpacing.xl)
                        .padding(.top, ThemeSpacing.sm)
                }

                switch phase {
                case .activeExercise:
                    activeExerciseView
                case .rest:
                    restView
                case .finished:
                    finishedView
                case .feedback:
                    feedbackView
                }
            }

            if showExitPrompt {
                exitPromptOverlay
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger)
        .onAppear {
            configureTimerForCurrentExercise()
        }
        .task(id: "\(phase)-\(isPaused)-\(showExitPrompt)") {
            guard !isPaused, !showExitPrompt, phase == .activeExercise || phase == .rest else { return }
            while !Task.isCancelled && !isPaused && !showExitPrompt {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled && !isPaused && !showExitPrompt else { break }
                elapsedSeconds += 1
                let isTimed = (phase == .rest) || (currentItem?.exercise.usesTimer == true)
                if isTimed && remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        advanceAfterSetOrRest()
                    }
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: ThemeSpacing.md) {
            Button {
                isPaused = true
                showExitPrompt = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(ThemeColors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(ThemeColors.surface1)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ThemeColors.divider, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Exit workout")

            GeometryReader { proxy in
                let fraction = totalSets > 0 ? CGFloat(completedSets) / CGFloat(totalSets) : 0
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ThemeColors.trackSubtle)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ThemeColors.accentVolt)
                        .frame(width: max(6, proxy.size.width * fraction))
                        .animation(reduceMotion ? nil : .linear(duration: 0.25), value: completedSets)
                }
            }
            .frame(height: 4)

            Text("\(min(exerciseIndex + 1, plan.exercises.count)) / \(plan.exercises.count)")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textSecondary)
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
        .frame(height: 48)
    }

    @ViewBuilder
    private var activeExerciseView: some View {
        if let item = currentItem {
            VStack(spacing: ThemeSpacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isPaused ? "WORKOUT PAUSED" : "SET \(setNumber) OF \(item.sets) · \(item.exercise.category.rawValue.uppercased())")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(isPaused ? ThemeColors.semanticWarning : ThemeColors.accentVolt)

                    Text(item.exercise.name.uppercased())
                        .font(ThemeTypography.titleLG)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, ThemeSpacing.md)

                AnimatedExerciseImageView(exerciseId: item.exercise.id)
                    .frame(maxWidth: .infinity)
                    .frame(height: item.exercise.usesTimer ? 150 : 220)
                    .background(Color(white: 0.96))
                    .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))

                if isPaused {
                    pausedControls
                } else if item.exercise.usesTimer {
                    timerRing(
                        progress: totalTimerSeconds > 0 ? Double(remainingSeconds) / Double(totalTimerSeconds) : 0,
                        value: formatClock(remainingSeconds),
                        label: "HOLD · REMAINING",
                        color: ThemeColors.accentVolt
                    )
                    Text(item.exercise.shortCue)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                        .multilineTextAlignment(.center)
                    Spacer(minLength: 0)
                    Button {
                        isPaused = true
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(ThemeColors.textOnLight)
                            .frame(width: 72, height: 72)
                            .background(ThemeColors.textPrimary)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pause timer")
                } else {
                    VStack(spacing: 4) {
                        Text("\(item.reps)")
                            .font(ThemeTypography.statDisplay)
                            .foregroundStyle(ThemeColors.textPrimary)
                        Text("TARGET REPS")
                            .font(ThemeTypography.headingMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }
                    .padding(.top, ThemeSpacing.sm)

                    Text(item.exercise.shortCue)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                        .multilineTextAlignment(.center)

                    Spacer(minLength: 0)

                    HStack(spacing: ThemeSpacing.md) {
                        Button("DONE") {
                            hapticTrigger += 1
                            advanceAfterSetOrRest()
                        }
                        .buttonStyle(PrimaryPillButtonStyle())

                        Button {
                            isPaused = true
                            hapticTrigger += 1
                        } label: {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(ThemeColors.textOnLight)
                                .frame(width: 56, height: 56)
                                .background(ThemeColors.textPrimary)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Pause workout")
                    }
                }
            }
            .padding(.horizontal, ThemeSpacing.xl)
            .padding(.bottom, ThemeSpacing.xl)
        }
    }

    private var restView: some View {
        VStack(spacing: ThemeSpacing.lg) {
            VStack(spacing: 4) {
                Text(isPaused ? "WORKOUT PAUSED" : "RECOVERY")
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(isPaused ? ThemeColors.semanticWarning : ThemeColors.accentVolt)
                Text(isPaused ? "PAUSED" : "REST")
                    .font(ThemeTypography.titleLG)
                    .foregroundStyle(ThemeColors.textPrimary)
            }
            .padding(.top, ThemeSpacing.md)

            timerRing(
                progress: totalTimerSeconds > 0 ? Double(remainingSeconds) / Double(totalTimerSeconds) : 0,
                value: formatClock(remainingSeconds),
                label: isPaused ? "TIMER FROZEN" : "SECONDS LEFT",
                color: isPaused ? ThemeColors.textTertiary : ThemeColors.accentVolt
            )

            if let next = currentItem {
                HStack(spacing: ThemeSpacing.md) {
                    AnimatedExerciseImageView(exerciseId: next.exercise.id)
                        .frame(width: 52, height: 52)
                        .background(Color(white: 0.96))
                        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.badge, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("UP NEXT · SET \(setNumber) OF \(next.sets)")
                            .font(ThemeTypography.headingMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                        Text(next.exercise.name)
                            .font(ThemeTypography.cardTitle)
                            .foregroundStyle(ThemeColors.textPrimary)
                    }
                    Spacer()
                }
                .padding(ThemeSpacing.md)
                .background(ThemeColors.surface1)
                .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
            }

            Spacer(minLength: 0)

            if isPaused {
                pausedControls
            } else {
                HStack(spacing: ThemeSpacing.md) {
                    Button {
                        isPaused = true
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(ThemeColors.textOnLight)
                            .frame(width: 56, height: 56)
                            .background(ThemeColors.textPrimary)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pause rest")

                    Button("SKIP REST") {
                        advanceAfterSetOrRest()
                    }
                    .buttonStyle(SecondaryPillButtonStyle())
                }
            }
        }
        .padding(.horizontal, ThemeSpacing.xl)
        .padding(.bottom, ThemeSpacing.xl)
    }

    private var pausedControls: some View {
        VStack(spacing: ThemeSpacing.lg) {
            Spacer(minLength: 0)
            HStack(spacing: 36) {
                VStack(spacing: ThemeSpacing.sm) {
                    Button {
                        isPaused = false
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(ThemeColors.textOnLight)
                            .frame(width: 72, height: 72)
                            .background(ThemeColors.accentVolt)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Resume workout")
                    Text("RESUME")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }

                VStack(spacing: ThemeSpacing.sm) {
                    Button {
                        showExitPrompt = true
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(ThemeColors.textPrimary)
                            .frame(width: 72, height: 72)
                            .background(ThemeColors.accentDanger)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("End workout")
                    Text("END")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            }
            .padding(.bottom, ThemeSpacing.md)
        }
    }

    private var finishedView: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.lg) {
            Spacer()

            Text("LOGGED AUTOMATICALLY")
                .font(ThemeTypography.captionStrong)
                .foregroundStyle(ThemeColors.textOnLight)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(ThemeColors.accentVolt)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text("WORKOUT\nCOMPLETE")
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.accentVolt)

            Text("Saved once to your local workout history.")
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textSecondary)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(formatClock(elapsedSeconds))
                        .font(ThemeTypography.statDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                    Text("DURATION")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(completedSets)")
                        .font(ThemeTypography.statDisplay)
                        .foregroundStyle(ThemeColors.accentFire)
                    Text("SETS DONE")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
            }
            .padding(ThemeSpacing.lg)
            .background(ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))

            Spacer()

            Button("CONTINUE") {
                phase = .feedback
            }
            .buttonStyle(PrimaryPillButtonStyle())
            .padding(.bottom, ThemeSpacing.xl)
        }
        .padding(.horizontal, ThemeSpacing.xl)
    }

    private var feedbackView: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text("OPTIONAL CHECK-IN")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)
                .padding(.top, ThemeSpacing.xl)

            Text("HOW DID\nIT FEEL?")
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.textPrimary)

            Text("Selecting Pain pauses progression and shows safety guidance.")
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textSecondary)

            VStack(spacing: ThemeSpacing.sm) {
                feedbackRow(.tooEasy, "Too easy", "Ready for a small step up next week")
                feedbackRow(.justRight, "Just right", "Effort felt sustainable and controlled")
                feedbackRow(.tooHard, "Too hard", "Keep volume steady or dial back slightly")
                feedbackRow(.pain, "Pain", "Stops progression & shows safety guidance", caution: true)
            }
            .padding(.top, ThemeSpacing.sm)

            Spacer()

            Button("SAVE FEEDBACK") {
                if let id = loggedWorkoutId {
                    onSubmitFeedback(id, selectedRating)
                }
                dismiss()
            }
            .buttonStyle(PrimaryPillButtonStyle())

            Button("SKIP") {
                dismiss()
            }
            .font(ThemeTypography.buttonSM)
            .foregroundStyle(ThemeColors.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.bottom, ThemeSpacing.lg)
        }
        .padding(.horizontal, ThemeSpacing.xl)
    }

    private var exitPromptOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture {
                    showExitPrompt = false
                }

            VStack(spacing: ThemeSpacing.md) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(ThemeColors.textQuaternary)
                    .frame(width: 40, height: 4)
                    .padding(.top, 8)

                Text("END WORKOUT?")
                    .font(ThemeTypography.titleLG)
                    .foregroundStyle(ThemeColors.textPrimary)

                Text("You completed \(completedSets) of \(totalSets) sets. Save your partial progress or discard this session?")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
                    .multilineTextAlignment(.center)

                Button("SAVE PARTIAL WORKOUT") {
                    logOnceIfNeeded(isPartial: true)
                    showExitPrompt = false
                    dismiss()
                }
                .buttonStyle(PrimaryPillButtonStyle())

                Button("DISCARD SESSION") {
                    showExitPrompt = false
                    dismiss()
                }
                .buttonStyle(DestructivePillButtonStyle())

                Button("KEEP GOING") {
                    showExitPrompt = false
                    isPaused = false
                }
                .buttonStyle(SecondaryPillButtonStyle())
            }
            .padding(ThemeSpacing.lg)
            .padding(.bottom, ThemeSpacing.lg)
            .background(ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private func feedbackRow(_ rating: WorkoutFeedbackRating, _ title: String, _ subtitle: String, caution: Bool = false) -> some View {
        let on = selectedRating == rating
        return Button {
            selectedRating = rating
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ThemeTypography.cardTitle)
                        .foregroundStyle(ThemeColors.textPrimary)
                    Text(subtitle)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }
                Spacer()
                Circle()
                    .fill(on ? ThemeColors.accentVolt : Color.clear)
                    .frame(width: 24, height: 24)
                    .overlay(Circle().stroke(on ? ThemeColors.accentVolt : ThemeColors.textQuaternary, lineWidth: 1.5))
            }
            .padding(ThemeSpacing.lg)
            .background(on ? Color(hex: 0x141900) : ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous)
                    .stroke(on ? ThemeColors.accentVolt : (caution ? ThemeColors.accentDanger : Color.clear), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func timerRing(progress: Double, value: String, label: String, color: Color) -> some View {
        ZStack {
            Circle()
                .stroke(ThemeColors.trackSubtle, lineWidth: 6)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.9), value: progress)
            VStack(spacing: 4) {
                Text(value)
                    .font(ThemeTypography.timerDisplay)
                    .foregroundStyle(isPaused ? ThemeColors.textSecondary : ThemeColors.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(label)
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
        .frame(width: 248, height: 248)
    }

    private func advanceAfterSetOrRest() {
        guard let item = currentItem else {
            finishWorkout()
            return
        }

        if phase == .rest {
            phase = .activeExercise
            configureTimerForCurrentExercise()
            return
        }

        completedSets += 1
        if setNumber < item.sets {
            setNumber += 1
            phase = .rest
            totalTimerSeconds = restDurationSeconds
            remainingSeconds = restDurationSeconds
        } else if exerciseIndex + 1 < plan.exercises.count {
            exerciseIndex += 1
            setNumber = 1
            phase = .rest
            totalTimerSeconds = restDurationSeconds
            remainingSeconds = restDurationSeconds
        } else {
            finishWorkout()
        }
    }

    private func configureTimerForCurrentExercise() {
        guard let item = currentItem, item.exercise.usesTimer else { return }
        let secs = item.exercise.defaultDurationSeconds ?? item.holdSeconds
        totalTimerSeconds = max(5, secs)
        remainingSeconds = max(5, secs)
    }

    private func finishWorkout() {
        logOnceIfNeeded(isPartial: false)
        phase = .finished
        hapticTrigger += 1
    }

    private func logOnceIfNeeded(isPartial: Bool) {
        guard !didLogSession else { return }
        didLogSession = true
        let minutes = max(1, Int((Double(elapsedSeconds) / 60.0).rounded()))
        loggedWorkoutId = onLogSession(minutes, isPartial)
    }

    private func formatClock(_ total: Int) -> String {
        String(format: "%d:%02d", total / 60, total % 60)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}
