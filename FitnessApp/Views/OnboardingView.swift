import SwiftUI
import FitnessContracts
import FitnessData
import FitnessAI

public struct OnboardingView: View {
    private enum Step: Int, CaseIterable {
        case welcome
        case age
        case weight
        case experience
        case equipment
        case movementLimits
        case gender
        case workoutFocus
        case daysPerWeek
        case minutesPerSession
        case stepGoal
        case summary
        case generatePlan
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let store: any Milestone2Store
    private let localStore: (any LocalStore)?
    private let onComplete: () -> Void

    @State private var step: Step = .welcome
    @State private var movingForward = true

    @State private var ageText = ""
    @State private var weightText = ""
    @State private var experience: ExperienceLevel = .new
    @State private var experienceOtherText = ""
    @State private var equipment: EquipmentAccess = .homeNoEquipment
    @State private var equipmentOtherText = ""
    @State private var matchedEquipment: [EquipmentItem] = []
    @State private var confirmedEquipment: Set<EquipmentItem> = []
    @State private var movementLimits: Set<MovementLimit> = []
    @State private var movementLimitsNoneSelected = false
    @State private var gender: OptionalGender?
    @State private var workoutFocus: WorkoutFocus = .fullBodyStrength
    @State private var daysPerWeek = 3
    @State private var minutesPerSession = 30
    @State private var stepGoal = 8000

    @State private var isGenerating = false
    @State private var generatedResult: GeneratedPlanResult?
    @State private var saveError: String?

    public init(
        store: any Milestone2Store,
        localStore: (any LocalStore)? = nil,
        onComplete: @escaping () -> Void
    ) {
        self.store = store
        self.localStore = localStore ?? (store as? any LocalStore)
        self.onComplete = onComplete
    }

    public var body: some View {
        ZStack {
            ThemeColors.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                if step != .welcome && !isGenerating && generatedResult == nil {
                    topProgressBar
                        .padding(.horizontal, ThemeSpacing.lg)
                        .padding(.top, ThemeSpacing.sm)
                }

                Group {
                    if isGenerating {
                        generatingView
                    } else if let result = generatedResult {
                        generatedResultView(result)
                    } else {
                        currentStepView
                            .id(step)
                            .transition(stepTransition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: step)
    }

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var topProgressBar: some View {
        HStack(spacing: ThemeSpacing.md) {
            Button {
                goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(ThemeColors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(ThemeColors.surface1)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ThemeColors.divider, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")

            GeometryReader { proxy in
                let fraction = CGFloat(step.rawValue) / CGFloat(Step.allCases.count - 1)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: ThemeRadii.bar)
                        .fill(ThemeColors.trackSubtle)
                    RoundedRectangle(cornerRadius: ThemeRadii.bar)
                        .fill(ThemeColors.accentVolt)
                        .frame(width: max(8, proxy.size.width * fraction))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: step)
                }
            }
            .frame(height: 8)

            Text("\(step.rawValue)/\(Step.allCases.count - 1)")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textSecondary)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .frame(height: 48)
    }

    @ViewBuilder
    private var currentStepView: some View {
        switch step {
        case .welcome: welcomePage
        case .age: agePage
        case .weight: weightPage
        case .experience: experiencePage
        case .equipment: equipmentPage
        case .movementLimits: movementLimitsPage
        case .gender: genderPage
        case .workoutFocus: workoutFocusPage
        case .daysPerWeek: daysPerWeekPage
        case .minutesPerSession: minutesPerSessionPage
        case .stepGoal: stepGoalPage
        case .summary: summaryPage
        case .generatePlan: generatePlanPage
        }
    }

    private func pageShell<Content: View>(
        eyebrow: String,
        title: String,
        subtitle: String,
        buttonTitle: String = "NEXT",
        canAdvance: Bool = true,
        usesVoltCTA: Bool = false,
        action: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    Text(eyebrow)
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.accentVolt)
                        .padding(.top, ThemeSpacing.lg)

                    Text(title)
                        .font(ThemeTypography.heroDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)

                    Text(subtitle)
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    content()
                        .padding(.top, ThemeSpacing.sm)
                }
                .padding(.horizontal, ThemeSpacing.lg)
                .padding(.bottom, ThemeSpacing.xl)
            }
            .scrollDismissesKeyboard(.interactively)

            Button(buttonTitle) {
                if let action {
                    action()
                } else {
                    goNext()
                }
            }
            .buttonStyle(PrimaryPillButtonStyle(usesVolt: usesVoltCTA))
            .disabled(!canAdvance)
            .opacity(canAdvance ? 1.0 : 0.35)
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.bottom, ThemeSpacing.lg)
        }
    }

    private var welcomePage: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.lg) {
            Spacer()

            HStack(spacing: ThemeSpacing.sm) {
                tagPill("OFFLINE · PRIVATE", volt: true)
                tagPill("ADULTS 18+", volt: false)
            }

            Text("MOVE\nEVERY DAY.\nON DEVICE.")
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.textPrimary)

            Text("Daily guidance for walking, beginner workouts, and rest. Built around your week — never your weight target.")
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textSecondary)

            VStack(spacing: 0) {
                infoRow(title: "Adults 18+ only", detail: "Activity-only guidance. No diets or calorie deficits.", icon: "checkmark", color: ThemeColors.accentVolt)
                Divider().overlay(ThemeColors.divider)
                infoRow(title: "100% local & encrypted", detail: "Zero cloud sync, zero accounts, zero network calls.", icon: "lock.shield", color: ThemeColors.accentVolt)
            }
            .background(ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))

            NoticeCard(
                "No trainer or clinician has reviewed this app. Not a medical service. Stop if you feel pain.",
                accent: ThemeColors.semanticWarning
            )

            Spacer()

            Button("GET STARTED") { goNext() }
                .buttonStyle(PrimaryPillButtonStyle())
                .padding(.bottom, ThemeSpacing.lg)
        }
        .padding(.horizontal, ThemeSpacing.lg)
    }

    private var agePage: some View {
        let parsed = Int(ageText.trimmingCharacters(in: .whitespaces))
        let valid = parsed.map { (18...120).contains($0) } ?? false
        return pageShell(
            eyebrow: "ABOUT YOU",
            title: "HOW OLD\nARE YOU?",
            subtitle: "This app is designed for adults aged 18 and over. Stored only on this iPhone.",
            canAdvance: valid
        ) {
            Text("AGE (18+)")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textSecondary)
            styledTextField(
                placeholder: "34",
                text: $ageText,
                keyboard: .numberPad,
                trailingLabel: "YEARS"
            )
            if let parsed, parsed < 18 {
                Text("You must be at least 18 to use this app.")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.errorOnDark)
            }
        }
    }

    private var weightPage: some View {
        let valid = WeeklyWeighInViewModel.parseWeight(weightText) != nil
        return pageShell(
            eyebrow: "ABOUT YOU",
            title: "CURRENT\nWEIGHT",
            subtitle: "Used only to estimate workout energy burn. There is no target weight and no diet advice.",
            canAdvance: valid
        ) {
            Text("WEIGHT")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.textSecondary)
            styledTextField(
                placeholder: "74.5",
                text: $weightText,
                keyboard: .decimalPad,
                trailingLabel: "kg"
            )
            NoticeCard(
                "Logged locally with today's date. Energy figures are labeled Estimate.",
                accent: ThemeColors.textSecondary
            )
        }
    }

    private var experiencePage: some View {
        pageShell(
            eyebrow: "TRAINING BASE",
            title: "EXPERIENCE\nLEVEL",
            subtitle: "Sets your starting sets and reps. You confirm before anything gets harder."
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                optionRow("New (2×8)", "Getting started with structured movement", isSelected: experience == .new) {
                    experience = .new
                }
                optionRow("Some (2×10)", "Comfortable with basic bodyweight moves", isSelected: experience == .some) {
                    experience = .some
                }
                optionRow("Regular (2×12)", "Training consistently most weeks", isSelected: experience == .regular) {
                    experience = .regular
                }
                optionRow("Other", "Tell us what fits best in your profile", isSelected: experience == .other) {
                    experience = .other
                }
                if experience == .other {
                    styledTextField(
                        placeholder: "Describe your experience",
                        text: $experienceOtherText,
                        keyboard: .default,
                        trailingLabel: nil
                    )
                }
            }
        }
    }

    private var equipmentPage: some View {
        let canProceed: Bool = {
            if equipment != .other { return true }
            return !confirmedEquipment.isEmpty
        }()

        return pageShell(
            eyebrow: "SETUP",
            title: "WHAT GEAR\nDO YOU HAVE?",
            subtitle: "We only pick exercises that match what you have available.",
            canAdvance: canProceed
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                optionRow("Gym", "Dumbbells, bands, ball, kettlebells & bodyweight", isSelected: equipment == .gym) {
                    equipment = .gym
                    confirmedEquipment = []
                }
                optionRow("At Home (no equipment)", "Bodyweight strength, mobility & cardio", isSelected: equipment == .homeNoEquipment) {
                    equipment = .homeNoEquipment
                    confirmedEquipment = []
                }
                optionRow("Other", "Type an item to check our offline list", isSelected: equipment == .other) {
                    equipment = .other
                }

                if equipment == .other {
                    styledTextField(
                        placeholder: "e.g. dumbbells, band, kettlebell",
                        text: $equipmentOtherText,
                        keyboard: .default,
                        trailingLabel: "OFFLINE"
                    )
                    .onChange(of: equipmentOtherText) { _, newValue in
                        matchedEquipment = EquipmentMatcher.match(newValue)
                        confirmedEquipment = confirmedEquipment.intersection(matchedEquipment)
                    }

                    let trimmed = equipmentOtherText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        if !matchedEquipment.isEmpty {
                            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                                Text("TAP TO CONFIRM MATCH")
                                    .font(ThemeTypography.headingMD)
                                    .foregroundStyle(ThemeColors.textSecondary)
                                HorizontalFlowRow(spacing: ThemeSpacing.sm) {
                                    ForEach(matchedEquipment) { item in
                                        Button(item.displayTitle) {
                                            if confirmedEquipment.contains(item) {
                                                confirmedEquipment.remove(item)
                                            } else {
                                                confirmedEquipment.insert(item)
                                            }
                                        }
                                        .buttonStyle(FilterChipButtonStyle(isSelected: confirmedEquipment.contains(item)))
                                    }
                                }
                            }
                            .padding(ThemeSpacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ThemeColors.surface1)
                            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
                        } else {
                            VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                                NoticeCard(
                                    "No match for \"\(trimmed)\" in our offline library. Switch to bodyweight moves for now.",
                                    accent: ThemeColors.semanticWarning
                                )
                                Button("USE AT HOME (NO EQUIPMENT)") {
                                    equipment = .homeNoEquipment
                                    equipmentOtherText = ""
                                    matchedEquipment = []
                                    confirmedEquipment = []
                                }
                                .buttonStyle(SecondaryPillButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    private var movementLimitsPage: some View {
        let canProceed = movementLimitsNoneSelected || !movementLimits.isEmpty
        return pageShell(
            eyebrow: "SAFETY CHECK",
            title: "MOVEMENT\nLIMITS",
            subtitle: "Select any joints or areas to protect. Choosing None clears all others.",
            canAdvance: canProceed
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                optionRow("Knee", "Avoid deep knee-load moves", isSelected: movementLimits.contains(.knee), multi: true) {
                    toggleLimit(.knee)
                }
                optionRow("Lower back", "Skip heavy spinal hinge moves", isSelected: movementLimits.contains(.lowerBack), multi: true) {
                    toggleLimit(.lowerBack)
                }
                optionRow("Shoulder", "Swap overhead pressing moves", isSelected: movementLimits.contains(.shoulder), multi: true) {
                    toggleLimit(.shoulder)
                }
                Divider().overlay(ThemeColors.divider).padding(.vertical, 2)
                optionRow("None", "Clears all other selections", isSelected: movementLimitsNoneSelected) {
                    movementLimits.removeAll()
                    movementLimitsNoneSelected = true
                }
                optionRow(
                    "Other or unsure",
                    "Pauses plan until you speak with a professional",
                    isSelected: movementLimits.contains(.otherOrUnsure),
                    multi: true,
                    cautionBorder: true
                ) {
                    toggleLimit(.otherOrUnsure)
                }
            }
        }
    }

    private var genderPage: some View {
        pageShell(
            eyebrow: "OPTIONAL",
            title: "GENDER",
            subtitle: "Optional profile field. Leaving this blank does not change your workouts or daily tips."
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                optionRow("Man", nil, isSelected: gender == .man) { gender = .man }
                optionRow("Woman", nil, isSelected: gender == .woman) { gender = .woman }
                optionRow("Skip", "Prefer not to say", isSelected: gender == nil) { gender = nil }
            }
        }
    }

    private var workoutFocusPage: some View {
        pageShell(
            eyebrow: "YOUR PLAN",
            title: "WORKOUT\nFOCUS",
            subtitle: "Choose your main emphasis. You can update this anytime in Profile."
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                ForEach(WorkoutFocus.allCases) { focus in
                    optionRow(focus.displayTitle, focus.subtitle, isSelected: workoutFocus == focus) {
                        workoutFocus = focus
                    }
                }
            }
        }
    }

    private var daysPerWeekPage: some View {
        pageShell(
            eyebrow: "SCHEDULE",
            title: "DAYS PER\nWEEK",
            subtitle: "Once you hit your weekly goal, Today suggests walks or rest — never make-up sessions."
        ) {
            VStack(spacing: ThemeSpacing.xl) {
                VStack(spacing: ThemeSpacing.xs) {
                    Text("\(daysPerWeek)")
                        .font(ThemeTypography.statDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                    Text("DAYS PER WEEK")
                        .font(ThemeTypography.headingMD)
                        .foregroundStyle(ThemeColors.accentVolt)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, ThemeSpacing.xl)

                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { day in
                        let on = daysPerWeek == day
                        Button {
                            daysPerWeek = day
                        } label: {
                            Text("\(day)")
                                .font(ThemeTypography.titleMD)
                                .foregroundStyle(on ? ThemeColors.textOnLight : ThemeColors.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(on ? ThemeColors.accentVolt : ThemeColors.surface1)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(on ? ThemeColors.accentVolt : ThemeColors.divider, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var minutesPerSessionPage: some View {
        pageShell(
            eyebrow: "SCHEDULE",
            title: "MINUTES\nPER SESSION",
            subtitle: "Pick a session length you can repeat consistently on busy weeks."
        ) {
            VStack(spacing: ThemeSpacing.sm) {
                optionRow("15 min", "Quick 3-exercise circuit", isSelected: minutesPerSession == 15) { minutesPerSession = 15 }
                optionRow("20 min", "Focused 4-exercise session", isSelected: minutesPerSession == 20) { minutesPerSession = 20 }
                optionRow("30 min", "Balanced 5-exercise full body", isSelected: minutesPerSession == 30) { minutesPerSession = 30 }
                optionRow("45 min", "Extended strength + mobility finish", isSelected: minutesPerSession == 45) { minutesPerSession = 45 }
            }
        }
    }

    private var stepGoalPage: some View {
        let presets = [5000, 6000, 8000, 10000, 12000]
        return pageShell(
            eyebrow: "DAILY MOVEMENT",
            title: "DAILY\nSTEP GOAL",
            subtitle: "Shapes your walk tip and Today progress bar. Never triggers guilt alerts."
        ) {
            VStack(spacing: ThemeSpacing.xl) {
                HStack(spacing: ThemeSpacing.lg) {
                    Button {
                        stepGoal = max(1000, stepGoal - 500)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ThemeColors.textPrimary)
                            .frame(width: 48, height: 48)
                            .background(ThemeColors.surface2)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(ThemeColors.divider, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Decrease step goal")

                    VStack(spacing: 4) {
                        Text(stepGoal.formatted())
                            .font(ThemeTypography.statDisplay)
                            .foregroundStyle(ThemeColors.textPrimary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text("STEPS PER DAY")
                            .font(ThemeTypography.headingMD)
                            .foregroundStyle(ThemeColors.accentVolt)
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        stepGoal = min(30000, stepGoal + 500)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ThemeColors.textPrimary)
                            .frame(width: 48, height: 48)
                            .background(ThemeColors.surface2)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(ThemeColors.divider, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Increase step goal")
                }
                .padding(.top, ThemeSpacing.xl)

                HorizontalFlowRow(spacing: ThemeSpacing.sm) {
                    ForEach(presets, id: \.self) { value in
                        Button(value.formatted()) {
                            stepGoal = value
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: stepGoal == value))
                    }
                }
            }
        }
    }

    private var summaryPage: some View {
        let items: [(String, String, Step)] = [
            ("Age", "\(ageText) years", .age),
            ("Weight", "\(weightText) kg", .weight),
            ("Experience", experience.displayTitle, .experience),
            ("Equipment", equipmentSummaryText, .equipment),
            ("Movement limits", limitsSummaryText, .movementLimits),
            ("Gender", gender?.displayTitle ?? "Skip", .gender),
            ("Workout focus", workoutFocus.displayTitle, .workoutFocus),
            ("Schedule", "\(daysPerWeek) days/wk · \(minutesPerSession) min", .daysPerWeek),
            ("Daily step goal", "\(stepGoal.formatted()) steps", .stepGoal)
        ]

        return pageShell(
            eyebrow: "REVIEW",
            title: "REVIEW\nPROFILE",
            subtitle: "Everything stays encrypted on this iPhone and editable in Profile.",
            buttonTitle: "CONTINUE"
        ) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.0)
                                .font(ThemeTypography.captionStrong)
                                .foregroundStyle(ThemeColors.textTertiary)
                            Text(item.1)
                                .font(ThemeTypography.bodyStrong)
                                .foregroundStyle(ThemeColors.textPrimary)
                        }
                        Spacer()
                        Button("EDIT") {
                            movingForward = false
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                                step = item.2
                            }
                        }
                        .font(ThemeTypography.buttonSM)
                        .foregroundStyle(ThemeColors.accentVolt)
                        .frame(minWidth: 44, minHeight: 44)
                    }
                    .padding(.horizontal, ThemeSpacing.md)
                    if idx < items.count - 1 {
                        Divider().overlay(ThemeColors.divider)
                    }
                }
            }
            .background(ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
        }
    }

    private var generatePlanPage: some View {
        pageShell(
            eyebrow: "READY TO BUILD",
            title: "BUILD YOUR\nFIRST PLAN",
            subtitle: "We select only verified exercises from our offline library that match your equipment and movement limits.",
            buttonTitle: "GENERATE MY PLAN",
            usesVoltCTA: true,
            action: {
                Task { await saveAndGeneratePlan() }
            }
        ) {
            VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                VStack(spacing: ThemeSpacing.sm) {
                    summaryLine("Focus", workoutFocus.displayTitle)
                    summaryLine("Schedule", "\(daysPerWeek) days/wk · \(minutesPerSession) min")
                    summaryLine("Equipment", equipmentSummaryText)
                    summaryLine("Limits filtered", limitsSummaryText)
                }
                .padding(ThemeSpacing.md)
                .background(ThemeColors.surface1)
                .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))

                NoticeCard(
                    "No trainer or clinician has reviewed this plan. Generated locally on this device with zero network calls.",
                    accent: ThemeColors.semanticWarning
                )

                if let saveError {
                    Text(saveError)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.errorOnDark)
                }
            }
        }
    }

    private var generatingView: some View {
        VStack(spacing: ThemeSpacing.xl) {
            ZStack {
                Circle()
                    .stroke(ThemeColors.trackSubtle, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: 0.68)
                    .stroke(ThemeColors.accentVolt, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("ON DEVICE")
                    .font(ThemeTypography.titleMD)
                    .foregroundStyle(ThemeColors.accentVolt)
            }
            .frame(width: 196, height: 196)

            VStack(spacing: ThemeSpacing.sm) {
                Text("BUILDING\nYOUR PLAN")
                    .font(ThemeTypography.heroDisplay)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Filtering offline exercises for your equipment and movement limits...")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, ThemeSpacing.xl)
        }
    }

    private func generatedResultView(_ result: GeneratedPlanResult) -> some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.lg) {
            if result.isPausedForMovementLimit {
                Text("SAFETY PAUSE")
                    .font(ThemeTypography.titleLG)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .padding(.top, ThemeSpacing.lg)

                SafetyPauseCard(
                    title: "Talk to a professional first",
                    message: "Because you selected \"Other or unsure\" under movement limits, workout plans and daily coaching are paused. Check in with a doctor or physical therapist before starting a new routine."
                )

                Spacer()

                Button("GO TO APP") { onComplete() }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .padding(.bottom, ThemeSpacing.lg)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                        HStack {
                            Text("YOUR PLAN")
                                .font(ThemeTypography.titleLG)
                                .foregroundStyle(ThemeColors.textPrimary)
                            Spacer()
                            if result.usedTemplateFallback {
                                tagPill("TEMPLATE", volt: false)
                            }
                        }
                        .padding(.top, ThemeSpacing.lg)

                        if result.usedTemplateFallback, let notice = result.notice {
                            NoticeCard(notice, accent: ThemeColors.semanticWarning)
                        }

                        if let plan = result.plan {
                            ForEach(plan.exercises) { item in
                                HStack(spacing: ThemeSpacing.md) {
                                    AnimatedExerciseImageView(exerciseId: item.exercise.id)
                                        .frame(width: 52, height: 52)
                                        .background(Color(white: 0.96))
                                        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.badge, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.exercise.name)
                                            .font(ThemeTypography.cardTitle)
                                            .foregroundStyle(ThemeColors.textPrimary)
                                        Text(item.exercise.usesTimer ? "\(item.sets) sets × \(item.holdSeconds)s hold" : "\(item.sets) sets × \(item.reps) reps")
                                            .font(ThemeTypography.captionMD)
                                            .foregroundStyle(ThemeColors.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(ThemeSpacing.md)
                                .background(ThemeColors.surface1)
                                .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
                            }
                        }
                    }
                    .padding(.bottom, ThemeSpacing.xl)
                }

                Button("START WITH THIS PLAN") { onComplete() }
                    .buttonStyle(PrimaryPillButtonStyle(usesVolt: true))
                    .padding(.bottom, ThemeSpacing.lg)
            }
        }
        .padding(.horizontal, ThemeSpacing.lg)
    }

    private func goNext() {
        guard let next = Step(rawValue: step.rawValue + 1) else { return }
        movingForward = true
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            step = next
        }
    }

    private func goBack() {
        guard let prev = Step(rawValue: step.rawValue - 1) else { return }
        movingForward = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            step = prev
        }
    }

    private func toggleLimit(_ limit: MovementLimit) {
        movementLimitsNoneSelected = false
        if movementLimits.contains(limit) {
            movementLimits.remove(limit)
        } else {
            movementLimits.insert(limit)
        }
    }

    private var equipmentSummaryText: String {
        switch equipment {
        case .gym: return "Gym"
        case .homeNoEquipment: return "At Home (no equipment)"
        case .other:
            let names = confirmedEquipment.map(\.displayTitle).sorted().joined(separator: ", ")
            return names.isEmpty ? "Other" : "Other (\(names))"
        }
    }

    private var limitsSummaryText: String {
        if movementLimits.isEmpty { return "None" }
        return movementLimits.map(\.displayTitle).sorted().joined(separator: ", ")
    }

    private func saveAndGeneratePlan() async {
        saveError = nil
        guard let age = Int(ageText.trimmingCharacters(in: .whitespaces)), (18...120).contains(age),
              let weightKg = WeeklyWeighInViewModel.parseWeight(weightText) else {
            saveError = "Please check your age (18+) and weight."
            return
        }

        let resolvedItems = EquipmentMatcher.resolvedItems(
            access: equipment,
            confirmedOtherItems: confirmedEquipment
        )
        let profile = UserProfile(
            age: age,
            weightKg: weightKg,
            experienceLevel: experience,
            experienceOtherText: experience == .other ? experienceOtherText.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            equipment: equipment,
            availableEquipment: resolvedItems,
            equipmentOtherText: equipment == .other ? equipmentOtherText.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            movementLimits: movementLimits,
            gender: gender,
            workoutFocus: workoutFocus,
            minutesPerSession: minutesPerSession,
            hasCompletedOnboarding: true
        )
        let goals = UserGoals(
            weeklyWorkoutTarget: daysPerWeek,
            dailyStepGoal: stepGoal,
            isUserCustomized: true
        )
        let progression = ProgressionState.initial(experience: experience)

        do {
            try store.saveProfile(profile)
            try store.saveGoals(goals)
            try store.saveProgressionState(progression)
            try localStore?.saveWeighIn(WeighInEntry(day: .from(Date()), weightKg: weightKg, enteredUnit: .kg))
        } catch {
            saveError = error.localizedDescription
            return
        }

        isGenerating = true
        let library = ExerciseLibrary()
        let eligible = library.eligibleExercises(excluding: profile.movementLimits, availableEquipment: profile.availableEquipment)
        let generator = OnDevicePlanGenerator()
        let result = await generator.generatePlan(
            day: .from(Date()),
            eligibleExercises: eligible,
            profile: profile,
            progression: progression
        )
        try? await Task.sleep(for: .milliseconds(350))
        isGenerating = false
        generatedResult = result
    }

    private func optionRow(
        _ title: String,
        _ subtitle: String?,
        isSelected: Bool,
        multi: Bool = false,
        cautionBorder: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: ThemeSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ThemeTypography.cardTitle)
                        .foregroundStyle(ThemeColors.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer()
                ZStack {
                    if multi {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? ThemeColors.accentVolt : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(isSelected ? ThemeColors.accentVolt : ThemeColors.textQuaternary, lineWidth: 1.5)
                            )
                    } else {
                        Circle()
                            .fill(isSelected ? ThemeColors.accentVolt : Color.clear)
                            .overlay(Circle().stroke(isSelected ? ThemeColors.accentVolt : ThemeColors.textQuaternary, lineWidth: 1.5))
                    }
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ThemeColors.textOnLight)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(ThemeSpacing.lg)
            .frame(minHeight: 60)
            .background(isSelected ? Color(hex: 0x141900) : ThemeColors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ThemeRadii.card, style: .continuous)
                    .stroke(isSelected ? ThemeColors.accentVolt : (cautionBorder ? ThemeColors.accentDanger : Color.clear), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func styledTextField(
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        trailingLabel: String?
    ) -> some View {
        HStack {
            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(ThemeColors.textTertiary)
            )
            .keyboardType(keyboard)
            .font(ThemeTypography.bodyStrong)
            .foregroundStyle(ThemeColors.textPrimary)

            if let trailingLabel {
                Text(trailingLabel)
                    .font(ThemeTypography.headingMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
        }
        .padding(.horizontal, ThemeSpacing.lg)
        .frame(minHeight: 56)
        .background(ThemeColors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.input, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ThemeRadii.input, style: .continuous)
                .stroke(ThemeColors.accentVolt.opacity(0.6), lineWidth: 1.5)
        )
    }

    private func infoRow(title: String, detail: String, icon: String, color: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)
                Text(detail)
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            }
            Spacer()
            Image(systemName: icon)
                .foregroundStyle(color)
        }
        .padding(ThemeSpacing.md)
    }

    private func summaryLine(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)
            Spacer()
            Text(value)
                .font(ThemeTypography.bodyStrong)
                .foregroundStyle(ThemeColors.textPrimary)
        }
    }

    private func tagPill(_ text: String, volt: Bool) -> some View {
        Text(text)
            .font(ThemeTypography.captionStrong)
            .foregroundStyle(volt ? ThemeColors.textOnLight : ThemeColors.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(volt ? ThemeColors.accentVolt : ThemeColors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
