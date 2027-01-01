import SwiftUI
import FitnessContracts

public struct CustomSummarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SummaryPreferences
    @State private var saveErrorMessage: String?
    private let onSave: (SummaryPreferences) async -> Bool

    public init(
        initialPreferences: SummaryPreferences,
        onSave: @escaping (SummaryPreferences) async -> Bool
    ) {
        self._draft = State(initialValue: initialPreferences)
        self.onSave = onSave
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ThemeSpacing.md) {
                    Text("Choose which summary cards appear on Today.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)

                    MenuToggleRow(title: "Active calories", isOn: $draft.showMoveProgress)
                    MenuToggleRow(title: "Daily tip", isOn: $draft.showDailyTip)
                    MenuToggleRow(title: "Steps", isOn: $draft.showSteps)
                    MenuToggleRow(title: "Weekly workouts", isOn: $draft.showWeeklyWorkouts)
                    MenuToggleRow(title: "Trends", isOn: $draft.showTrends)
                    MenuToggleRow(title: "Milestones", isOn: $draft.showAwards)

                    if let saveErrorMessage {
                        Text(saveErrorMessage)
                            .font(ThemeTypography.captionMD)
                            .foregroundStyle(ThemeColors.errorOnDark)
                    }

                    Button("Save") {
                        saveErrorMessage = nil
                        Task {
                            let saved = await onSave(draft)
                            if saved {
                                dismiss()
                            } else {
                                saveErrorMessage = "Could not save summary preferences. Please try again."
                            }
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .padding(.top, ThemeSpacing.md)
                }
                .padding(.horizontal, ThemeSpacing.lg)
                .padding(.vertical, ThemeSpacing.xl)
            }
            .background(ThemeColors.canvas.ignoresSafeArea())
            .navigationTitle("Customize summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(ThemeColors.textPrimary)
                }
            }
        }
    }
}
