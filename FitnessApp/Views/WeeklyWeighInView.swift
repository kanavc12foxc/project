import SwiftUI
import FitnessContracts

public struct WeeklyWeighInView: View {
    @Bindable private var viewModel: WeeklyWeighInViewModel
    @FocusState private var isWeightFocused: Bool

    public init(viewModel: WeeklyWeighInViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                    Text("WEEKLY WEIGH-IN")
                        .font(ThemeTypography.heroDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text("Optional and stored only on this iPhone. Weigh-ins do not change your daily tip.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }

                VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    HStack(spacing: ThemeSpacing.sm) {
                        TextField("Weight (kg)", text: $viewModel.weightText)
                            .keyboardType(.decimalPad)
                            .focused($isWeightFocused)
                            .font(ThemeTypography.bodyMD)
                            .foregroundStyle(ThemeColors.textPrimary)
                            .padding(.horizontal, ThemeSpacing.md)
                            .frame(minHeight: 44)
                            .background(ThemeColors.surface1)
                            .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.chip, style: .continuous))

                        Text("kg")
                            .font(ThemeTypography.bodyStrong)
                            .foregroundStyle(ThemeColors.textPrimary)
                            .padding(.horizontal, ThemeSpacing.sm)

                        if isWeightFocused {
                            Button("Done") {
                                isWeightFocused = false
                            }
                            .buttonStyle(FilterChipButtonStyle(isSelected: false))
                        }
                    }

                    DatePicker(
                        "Date",
                        selection: $viewModel.selectedDate,
                        in: ...viewModel.maxSelectableDate,
                        displayedComponents: .date
                    )
                    .font(ThemeTypography.bodyStrong)
                    .foregroundStyle(ThemeColors.textPrimary)
                    .tint(ThemeColors.accentVolt)

                    if let error = viewModel.inlineError {
                        Text(error)
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.errorOnDark)
                    }

                    Button("Save weigh-in") {
                        isWeightFocused = false
                        viewModel.saveWeighIn()
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                }

                savedWeighInsSection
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
                    isWeightFocused = false
                }
            }
        }
        .onAppear {
            viewModel.load()
        }
    }

    private var savedWeighInsSection: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
            Text("Saved weigh-ins")
                .font(ThemeTypography.headingMD)
                .foregroundStyle(ThemeColors.accentVolt)

            if viewModel.weighIns.isEmpty {
                Text("No weigh-ins recorded yet.")
                    .font(ThemeTypography.bodyMD)
                    .foregroundStyle(ThemeColors.textSecondary)
            } else {
                ForEach(viewModel.weighIns) { entry in
                    FitBodyCard {
                        HStack {
                            VStack(alignment: .leading, spacing: ThemeSpacing.xxs) {
                                Text(viewModel.formattedWeight(for: entry))
                                    .font(ThemeTypography.bodyStrong)
                                    .foregroundStyle(ThemeColors.textPrimary)
                                Text(entry.day.isoString)
                                    .font(ThemeTypography.captionMD)
                                    .foregroundStyle(ThemeColors.textSecondary)
                            }
                            Spacer()
                            Button {
                                viewModel.deleteWeighIn(id: entry.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(ThemeColors.textPrimary)
                            }
                            .buttonStyle(IconTouchTargetButtonStyle())
                            .accessibilityLabel("Delete weigh-in")
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    WeeklyWeighInView(
        viewModel: WeeklyWeighInViewModel(store: PreviewLocalStore())
    )
}
