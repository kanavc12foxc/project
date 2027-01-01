import FitnessContracts
import Foundation

public struct TemplateReasonGenerator: TemplateReasonGenerating, ReasonGenerating, Sendable {
    public init() {}

    public func generateReason(for input: ReasonInput) async -> ReasonOutput {
        selectReason(for: input, history: TemplateHistory()).output
    }

    public func selectReason(
        for input: ReasonInput,
        history: TemplateHistory
    ) -> (output: ReasonOutput, updatedHistory: TemplateHistory) {
        let situation = TemplateCatalog.situation(for: input)

        if let staticMessage = TemplateCatalog.staticHoldMessage(for: situation) {
            return (
                output: ReasonOutput(oneLineReason: staticMessage, source: .safetyStatic),
                updatedHistory: history
            )
        }

        let ruleVariants = TemplateCatalog.ruleVariants(for: situation)
        let stepKind = StepComparisonKind(comparison: input.stepSummary.comparison)
        let stepVariants = TemplateCatalog.stepVariants(for: stepKind)

        var nextHistory = history
        let selectedRule = selectVariant(
            from: ruleVariants,
            key: situation.rawValue,
            history: &nextHistory
        )
        let selectedStep = selectVariant(
            from: stepVariants,
            key: stepKind.historyKey,
            history: &nextHistory
        )

        let combined = TemplateCatalog.compose(
            ruleClause: selectedRule.render(input),
            stepClause: selectedStep.render(input.stepSummary)
        )

        return (
            output: ReasonOutput(oneLineReason: combined, source: .template),
            updatedHistory: nextHistory
        )
    }

    private func selectVariant<V: Identifiable>(
        from variants: [V],
        key: String,
        history: inout TemplateHistory
    ) -> V where V.ID == String {
        precondition(!variants.isEmpty, "Template variants must not be empty for key \(key)")

        let windowSize = min(variants.count - 1, 5)
        let recent = history.recentIdsBySituation[key] ?? []
        let blocked = Set(recent.suffix(windowSize))

        let chosen: V
        if let fresh = variants.first(where: { !blocked.contains($0.id) }) {
            chosen = fresh
        } else {
            // Deterministic fallback if external history was corrupted or exceeded windowSize.
            let lastIndexById = Dictionary(
                recent.enumerated().map { ($0.element, $0.offset) },
                uniquingKeysWith: { _, latest in latest }
            )
            chosen = variants.min { lhs, rhs in
                (lastIndexById[lhs.id] ?? -1) < (lastIndexById[rhs.id] ?? -1)
            } ?? variants[0]
        }

        if windowSize > 0 {
            history.recentIdsBySituation[key] = Array((recent + [chosen.id]).suffix(windowSize))
        }

        return chosen
    }
}
