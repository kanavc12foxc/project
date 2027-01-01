import SwiftUI
import FitnessContracts

public struct ProfileGoalsView: View {
    private enum Field: Hashable {
        case age
        case weight
        case stepGoal
        case experienceOther
        case equipmentOther
        case movementLimitOther
        case genderOther
    }

    @Bindable private var viewModel: ProfileGoalsViewModel
    @FocusState private var focusedField: Field?

    public init(viewModel: ProfileGoalsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                headerSection
                profileInputsSection
                movementLimitsSection
                optionalGenderSection
                goalsSection

                if let error = viewModel.inlineError {
                    Text(error)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.errorOnDark)
                }

                if let saved = viewModel.savedMessage {
                    FitBodyCard(padding: ThemeSpacing.md) {
                        Text(saved)
                            .font(ThemeTypography.captionStrong)
                            .foregroundStyle(ThemeColors.textPrimary)
                    }
                }

                Button("Save profile & goals") {
                    focusedField = nil
                    viewModel.save()
                }
                .buttonStyle(PrimaryPillButtonStyle())

                securitySection
                privacyNoticeSection

                Text(viewModel.disclaimer)
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)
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
                    focusedField = nil
                }
            }
        }
        .onAppear {
            viewModel.load()
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
            Text("PROFILE")
                .font(ThemeTypography.heroDisplay)
                .foregroundStyle(ThemeColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text("Personalized workouts for adults aged 18+. Saved only on this iPhone.")
                .font(ThemeTypography.bodyMD)
                .foregroundStyle(ThemeColors.textSecondary)
        }
    }

    private var profileInputsSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Age (18–120)")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                HStack(spacing: ThemeSpacing.sm) {
                    DarkStyledTextField("Age", text: $viewModel.ageText, keyboard: .numberPad)
                        .focused($focusedField, equals: .age)

                    if focusedField == .age {
                        Button("Done") {
                            focusedField = nil
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: false))
                    }
                }
            }

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Weight")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                HStack(spacing: ThemeSpacing.sm) {
                    DarkStyledTextField("74.5", text: $viewModel.weightText, keyboard: .decimalPad, trailingLabel: "kg")
                        .focused($focusedField, equals: .weight)

                    if focusedField == .weight {
                        Button("Done") {
                            focusedField = nil
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: false))
                    }
                }

                if !viewModel.weighInHistory.isEmpty {
                    FitBodyCard(padding: ThemeSpacing.md) {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                            Text("Saved weigh-ins (\(viewModel.weighInHistory.count))")
                                .font(ThemeTypography.captionStrong)
                                .foregroundStyle(ThemeColors.textSecondary)

                            ForEach(viewModel.weighInHistory.prefix(5)) { entry in
                                HStack {
                                    Text(entry.day.isoString)
                                        .font(ThemeTypography.captionMD)
                                        .foregroundStyle(ThemeColors.textSecondary)
                                    Spacer()
                                    Text(String(format: "%.1f kg", entry.weightKg))
                                        .font(ThemeTypography.captionStrong)
                                        .foregroundStyle(ThemeColors.textPrimary)
                                }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                // Start values are UNREVIEWED until checked by a qualified trainer.
                Text("Experience level")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 145), spacing: ThemeSpacing.sm)],
                    alignment: .leading,
                    spacing: ThemeSpacing.sm
                ) {
                    ForEach(ExperienceLevel.allCases) { level in
                        Button(level.displayTitle) {
                            focusedField = nil
                            viewModel.selectedExperience = level
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedExperience == level))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if viewModel.selectedExperience == .other {
                    DarkStyledTextField("Describe experience", text: $viewModel.experienceOtherText)
                        .focused($focusedField, equals: .experienceOther)
                }
            }

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Equipment")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 145), spacing: ThemeSpacing.sm)],
                    alignment: .leading,
                    spacing: ThemeSpacing.sm
                ) {
                    ForEach(EquipmentAccess.allCases) { access in
                        Button(access.displayTitle) {
                            focusedField = nil
                            viewModel.selectedEquipment = access
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedEquipment == access))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if viewModel.selectedEquipment == .other {
                    DarkStyledTextField(
                        "e.g. dumbbells, band, kettlebell",
                        text: Binding(
                            get: { viewModel.equipmentOtherText },
                            set: { viewModel.updateEquipmentOtherQuery($0) }
                        ),
                        trailingLabel: "OFFLINE"
                    )
                    .focused($focusedField, equals: .equipmentOther)

                    let trimmed = viewModel.equipmentOtherText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        if !viewModel.matchedEquipment.isEmpty {
                            HorizontalFlowRow {
                                ForEach(viewModel.matchedEquipment) { item in
                                    Button(item.displayTitle) {
                                        viewModel.toggleConfirmedEquipment(item)
                                    }
                                    .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.confirmedOtherEquipment.contains(item)))
                                }
                            }
                        } else {
                            NoticeCard("No match for \"\(trimmed)\" in our offline library. Switch to At Home (no equipment) for bodyweight moves.")
                        }
                    }
                }
            }
        }
    }

    private var movementLimitsSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Movement limits")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            Text("Select any areas to avoid. Selecting \"Other or unsure\" pauses workout plans until you ask a professional.")
                .font(ThemeTypography.captionMD)
                .foregroundStyle(ThemeColors.textSecondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145), spacing: ThemeSpacing.sm)],
                alignment: .leading,
                spacing: ThemeSpacing.sm
            ) {
                ForEach(MovementLimit.allCases) { limit in
                    Button(limit.displayTitle) {
                        focusedField = nil
                        viewModel.toggleMovementLimit(limit)
                    }
                    .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedMovementLimits.contains(limit)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if viewModel.selectedMovementLimits.contains(.otherOrUnsure) {
                DarkStyledTextField("Describe limit (pauses plans until check)", text: $viewModel.movementLimitOtherText)
                    .focused($focusedField, equals: .movementLimitOther)
            }
        }
    }

    private var optionalGenderSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Gender (optional)")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            Text("Informational only; does not change your workout or step rules.")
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
                ForEach([OptionalGender.man, OptionalGender.woman]) { gender in
                    Button(gender.displayTitle) {
                        focusedField = nil
                        viewModel.selectGender(gender)
                    }
                    .buttonStyle(FilterChipButtonStyle(isSelected: viewModel.selectedGender == gender))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.md) {
            Text("Goals")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            FitBodyCard(padding: ThemeSpacing.md) {
                HStack {
                    VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                        Text("Weekly workout target")
                            .font(ThemeTypography.bodyStrong)
                            .foregroundStyle(ThemeColors.textPrimary)
                        Text("\(viewModel.weeklyWorkoutTarget) workouts / week (1–7)")
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: ThemeSpacing.sm) {
                        Button {
                            focusedField = nil
                            viewModel.decrementWeeklyTarget()
                        } label: {
                            Image(systemName: "minus")
                                .foregroundStyle(ThemeColors.textPrimary)
                                .frame(width: ThemeSizes.touchTargetMin, height: ThemeSizes.touchTargetMin)
                                .background(ThemeColors.surface2)
                                .clipShape(Circle())
                        }
                        .buttonStyle(IconTouchTargetButtonStyle())
                        .accessibilityLabel("Decrease weekly workout target")

                        Button {
                            focusedField = nil
                            viewModel.incrementWeeklyTarget()
                        } label: {
                            Image(systemName: "plus")
                                .foregroundStyle(ThemeColors.textPrimary)
                                .frame(width: ThemeSizes.touchTargetMin, height: ThemeSizes.touchTargetMin)
                                .background(ThemeColors.surface2)
                                .clipShape(Circle())
                        }
                        .buttonStyle(IconTouchTargetButtonStyle())
                        .accessibilityLabel("Increase weekly workout target")
                    }
                }
            }

            VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                Text("Daily step goal (1,000–30,000)")
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.textSecondary)

                HStack(spacing: ThemeSpacing.sm) {
                    DarkStyledTextField("7000", text: $viewModel.dailyStepGoalText, keyboard: .numberPad)
                        .focused($focusedField, equals: .stepGoal)

                    if focusedField == .stepGoal {
                        Button("Done") {
                            focusedField = nil
                        }
                        .buttonStyle(FilterChipButtonStyle(isSelected: false))
                    }
                }
            }
        }
    }

    private var securitySection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Security")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            MenuToggleRow(
                title: "Face ID / Passcode lock",
                subtitle: "Masks your health and activity data until you unlock.",
                isOn: Binding(
                    get: { viewModel.isBiometricLockEnabled },
                    set: { newValue in
                        focusedField = nil
                        Task {
                            await viewModel.setBiometricLockEnabled(newValue)
                        }
                    }
                ),
                onLightSurface: true
            )
            .disabled(viewModel.isUpdatingLock)

            if let securityError = viewModel.securityErrorMessage {
                Text(securityError)
                    .font(ThemeTypography.captionMD)
                    .foregroundStyle(ThemeColors.errorOnDark)
            }
        }
    }

    private var privacyNoticeSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Privacy Notice")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            FitBodyCard(padding: ThemeSpacing.md) {
                Text(viewModel.privacyNotice)
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textPrimary)
            }
        }
    }
}

#Preview {
    ProfileGoalsView(
        viewModel: ProfileGoalsViewModel(store: PreviewLocalStore())
    )
}
