import SwiftUI
import FitnessContracts

public struct ExerciseDetailView: View {
    @Environment(\.dismiss) private var dismiss
    private let item: PrescribedExercise
    private let targetRIRLabel: String

    public init(item: PrescribedExercise, targetRIRLabel: String) {
        self.item = item
        self.targetRIRLabel = targetRIRLabel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ThemeSpacing.lg) {
                    VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                        Text(item.exercise.name)
                            .font(ThemeTypography.titleLG)
                            .foregroundStyle(ThemeColors.textPrimary)

                        Text(prescriptionText)
                            .font(ThemeTypography.bodyStrong)
                            .foregroundStyle(ThemeColors.accentVolt)
                    }

                    drawingCard

                    VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                        Text("Steps")
                            .font(ThemeTypography.headingMD)
                            .foregroundStyle(ThemeColors.accentVolt)

                        ForEach(Array(item.exercise.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: ThemeSpacing.sm) {
                                Text("\(index + 1).")
                                    .font(ThemeTypography.bodyStrong)
                                    .foregroundStyle(ThemeColors.accentVolt)
                                Text(step)
                                    .font(ThemeTypography.bodyMD)
                                    .foregroundStyle(ThemeColors.textPrimary)
                            }
                        }
                    }

                    FitBodyCard {
                        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
                            Text("Safety note")
                                .font(ThemeTypography.headingMD)
                                .foregroundStyle(ThemeColors.textPrimary)

                            Text(item.exercise.safetyNote)
                                .font(ThemeTypography.bodyMD)
                                .foregroundStyle(ThemeColors.textPrimary)

                            if let exclusion = item.exercise.exclusionReason {
                                Text("Movement note: \(exclusion)")
                                    .font(ThemeTypography.captionMD)
                                    .foregroundStyle(ThemeColors.textSecondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, ThemeSpacing.lg)
                .padding(.vertical, ThemeSpacing.xl)
            }
            .background(ThemeColors.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(ThemeColors.textPrimary)
                }
            }
        }
    }

    private var prescriptionText: String {
        if item.exercise.isTimedHold {
            // Hold durations are UNREVIEWED until checked by a qualified trainer.
            return "\(item.sets) sets × \(item.holdSeconds)s hold per side · \(targetRIRLabel)"
        }
        return "\(item.sets) sets × \(item.reps) reps · \(targetRIRLabel)"
    }

    private var drawingCard: some View {
        VStack(alignment: .leading, spacing: ThemeSpacing.xs) {
            FitBodyCard(padding: ThemeSpacing.sm) {
                if UIImage(named: "exercise-\(item.exercise.id)-f1") != nil || UIImage(named: "exercise-\(item.exercise.id)") != nil {
                    AnimatedExerciseImageView(exerciseId: item.exercise.id)
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .background(Color(white: 0.96))
                        .clipShape(RoundedRectangle(cornerRadius: ThemeRadii.badge, style: .continuous))
                        .accessibilityLabel("Exercise illustration for \(item.exercise.name)")
                } else {
                    ExerciseStickFigureView(exerciseId: item.exercise.id)
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                }
            }
        }
    }
}

private struct ExerciseStickFigureView: View {
    let exerciseId: String

    var body: some View {
        Canvas { context, size in
            let stroke = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            let w = size.width
            let h = size.height
            let floorY = h * 0.84

            var floorPath = Path()
            floorPath.move(to: CGPoint(x: w * 0.14, y: floorY))
            floorPath.addLine(to: CGPoint(x: w * 0.86, y: floorY))
            context.stroke(floorPath, with: .color(ThemeColors.hairline), style: StrokeStyle(lineWidth: 2))

            var figure = Path()
            switch exerciseId {
            case "bodyweightSquat":
                figure.addEllipse(in: CGRect(x: w * 0.44, y: h * 0.22, width: 16, height: 16))
                figure.move(to: CGPoint(x: w * 0.48, y: h * 0.34))
                figure.addLine(to: CGPoint(x: w * 0.40, y: h * 0.56))
                figure.addLine(to: CGPoint(x: w * 0.56, y: h * 0.62))
                figure.addLine(to: CGPoint(x: w * 0.52, y: floorY))
                figure.move(to: CGPoint(x: w * 0.46, y: h * 0.40))
                figure.addLine(to: CGPoint(x: w * 0.62, y: h * 0.40))

            case "gluteBridge":
                figure.addEllipse(in: CGRect(x: w * 0.22, y: floorY - 16, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.29, y: floorY - 4))
                figure.addLine(to: CGPoint(x: w * 0.52, y: h * 0.54))
                figure.addLine(to: CGPoint(x: w * 0.68, y: h * 0.58))
                figure.addLine(to: CGPoint(x: w * 0.72, y: floorY))

            case "bentKneePushUp":
                figure.addEllipse(in: CGRect(x: w * 0.68, y: h * 0.42, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.68, y: h * 0.52))
                figure.addLine(to: CGPoint(x: w * 0.34, y: floorY - 6))
                figure.addLine(to: CGPoint(x: w * 0.22, y: floorY - 14))
                figure.move(to: CGPoint(x: w * 0.64, y: h * 0.54))
                figure.addLine(to: CGPoint(x: w * 0.66, y: floorY))

            case "supermans":
                figure.addEllipse(in: CGRect(x: w * 0.66, y: h * 0.58, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.78, y: h * 0.60))
                figure.addLine(to: CGPoint(x: w * 0.66, y: h * 0.68))
                figure.addLine(to: CGPoint(x: w * 0.48, y: floorY - 4))
                figure.addLine(to: CGPoint(x: w * 0.24, y: h * 0.66))

            case "crunch":
                figure.addEllipse(in: CGRect(x: w * 0.26, y: h * 0.54, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.34, y: h * 0.64))
                figure.addLine(to: CGPoint(x: w * 0.48, y: floorY - 2))
                figure.addLine(to: CGPoint(x: w * 0.62, y: h * 0.56))
                figure.addLine(to: CGPoint(x: w * 0.72, y: floorY))

            case "sidePlankModified":
                figure.addEllipse(in: CGRect(x: w * 0.66, y: h * 0.40, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.66, y: h * 0.50))
                figure.addLine(to: CGPoint(x: w * 0.32, y: floorY - 8))
                figure.addLine(to: CGPoint(x: w * 0.22, y: floorY - 4))
                figure.move(to: CGPoint(x: w * 0.62, y: h * 0.52))
                figure.addLine(to: CGPoint(x: w * 0.62, y: floorY))
                figure.addLine(to: CGPoint(x: w * 0.70, y: floorY))

            default:
                figure.move(to: CGPoint(x: w * 0.68, y: h * 0.16))
                figure.addLine(to: CGPoint(x: w * 0.68, y: floorY))
                figure.addEllipse(in: CGRect(x: w * 0.42, y: h * 0.20, width: 14, height: 14))
                figure.move(to: CGPoint(x: w * 0.46, y: h * 0.32))
                figure.addLine(to: CGPoint(x: w * 0.46, y: h * 0.60))
                figure.addLine(to: CGPoint(x: w * 0.46, y: floorY - 6))
                figure.move(to: CGPoint(x: w * 0.46, y: h * 0.40))
                figure.addLine(to: CGPoint(x: w * 0.68, y: h * 0.38))
            }

            context.stroke(figure, with: .color(ThemeColors.textPrimary), style: stroke)
        }
        .accessibilityLabel("Simple stick figure drawing for \(exerciseId), unreviewed")
    }
}
