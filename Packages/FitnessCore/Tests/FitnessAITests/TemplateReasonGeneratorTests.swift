import FitnessAI
import FitnessContracts
import Foundation
import Testing

@Suite("TemplateReasonGenerator Tests")
struct TemplateReasonGeneratorTests {
    private struct MatrixScenario {
        let name: String
        let stepSummary: StepSummary
        let expectedPartialSampleText: String?
    }

    private let generator = TemplateReasonGenerator()
    private let testDay = LocalDay(year: 2026, month: 12, day: 29)

    // MARK: - Catalog Completeness

    @Test("Catalog defines >= 3 variants per actionable situation and >= 2 per step comparison")
    func catalogVariantCounts() {
        for situation in TemplateSituation.holdCases {
            #expect(TemplateCatalog.staticHoldMessage(for: situation) != nil)
            #expect(TemplateCatalog.ruleVariants(for: situation).isEmpty)
        }

        for situation in TemplateSituation.actionableCases {
            let variants = TemplateCatalog.ruleVariants(for: situation)
            #expect(variants.count >= 3, "Expected >= 3 variants for \(situation.rawValue)")
            let uniqueIDs = Set(variants.map(\.id))
            #expect(uniqueIDs.count == variants.count, "Duplicate rule variant IDs in \(situation.rawValue)")
        }

        for kind in StepComparisonKind.allCases {
            let variants = TemplateCatalog.stepVariants(for: kind)
            #expect(variants.count >= 2, "Expected >= 2 step variants for \(kind.rawValue)")
            let uniqueIDs = Set(variants.map(\.id))
            #expect(uniqueIDs.count == variants.count, "Duplicate step variant IDs in \(kind.rawValue)")
        }
    }

    // MARK: - Static Hold Messages

    @Test("All 4 hold situations emit static safety messages, do not coach steps, and do not mutate history")
    func holdSituationsStaticAndNoHistoryMutation() {
        let holdCases: [(MatchedRule, Bool)] = [
            (.safetyHold, true),
            (.painFeedbackHold, true),
            (.movementLimitHold, true),
            (.noEligibleExercises, true)
        ]

        let initialHistory = TemplateHistory(recentIdsBySituation: [
            "noRecentWorkout": ["nrw_1"]
        ])

        for (rule, isProfileComplete) in holdCases {
            let input = makeInput(
                action: .rest,
                matchedRule: rule,
                stepSummary: StepSummary(
                    todaySteps: 4200,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 5000,
                    sevenDaySampleCount: 7,
                    comparison: .belowAverage(deltaSteps: -800, percentDiff: -16)
                ),
                isProfileComplete: isProfileComplete
            )

            let (output, updatedHistory) = generator.selectReason(for: input, history: initialHistory)
            #expect(output.source == .safetyStatic)
            #expect(updatedHistory == initialHistory)
            assertCommonFormatting(output.oneLineReason, context: "hold:\(rule.rawValue)")
            #expect(output.oneLineReason.lowercased().contains("professional"))
            #expect(!output.oneLineReason.contains("4200"))
            #expect(!output.oneLineReason.contains("5000"))
            #expect(!output.oneLineReason.contains("800"))
            assertZeroNumericTokens(output.oneLineReason, context: "hold:\(rule.rawValue)")
            assertRestDoesNotPushExercise(output.oneLineReason, context: "hold:\(rule.rawValue)")
            assertNoDietWeightExtremeShamingTerms(output.oneLineReason, context: "hold:\(rule.rawValue)")
        }
    }

    // MARK: - Exhaustive Matrix Tests

    @Test("Exhaustive (ruleVariant x stepVariant) matrix passes SafetyGuard and formatting across all scenarios")
    func exhaustiveMatrixAcrossAllScenarios() throws {
        let scenarios: [MatrixScenario] = [
            MatrixScenario(
                name: "missingToday",
                stepSummary: StepSummary(
                    todaySteps: nil,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 5000,
                    sevenDaySampleCount: 7,
                    comparison: .missingToday
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "missingAverage",
                stepSummary: StepSummary(
                    todaySteps: 3000,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: nil,
                    sevenDaySampleCount: 0,
                    comparison: .missingAverage
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "normal_nearAverage",
                stepSummary: StepSummary(
                    todaySteps: 5100,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 5000,
                    sevenDaySampleCount: 7,
                    comparison: .nearAverage(deltaSteps: 100, percentDiff: 2)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "normal_belowAverage",
                stepSummary: StepSummary(
                    todaySteps: 4200,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 5000,
                    sevenDaySampleCount: 7,
                    comparison: .belowAverage(deltaSteps: -800, percentDiff: -16)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "normal_aboveAverage",
                stepSummary: StepSummary(
                    todaySteps: 6500,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 5000,
                    sevenDaySampleCount: 7,
                    comparison: .aboveAverage(deltaSteps: 1500, percentDiff: 30)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "partial_3of7_nearAverage",
                stepSummary: StepSummary(
                    todaySteps: 4400,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 4500,
                    sevenDaySampleCount: 3,
                    comparison: .nearAverage(deltaSteps: -100, percentDiff: -2)
                ),
                expectedPartialSampleText: "3/7 days"
            ),
            MatrixScenario(
                name: "partial_3of7_belowAverage",
                stepSummary: StepSummary(
                    todaySteps: 3000,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 4500,
                    sevenDaySampleCount: 3,
                    comparison: .belowAverage(deltaSteps: -1500, percentDiff: -33)
                ),
                expectedPartialSampleText: "3/7 days"
            ),
            MatrixScenario(
                name: "partial_3of7_aboveAverage",
                stepSummary: StepSummary(
                    todaySteps: 6000,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 4500,
                    sevenDaySampleCount: 3,
                    comparison: .aboveAverage(deltaSteps: 1500, percentDiff: 33)
                ),
                expectedPartialSampleText: "3/7 days"
            ),
            MatrixScenario(
                name: "zeroAverage_zeroToday",
                stepSummary: StepSummary(
                    todaySteps: 0,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 0,
                    sevenDaySampleCount: 7,
                    comparison: .nearAverage(deltaSteps: 0, percentDiff: 0)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "zeroAverage_positiveToday",
                stepSummary: StepSummary(
                    todaySteps: 4200,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 0,
                    sevenDaySampleCount: 7,
                    comparison: .aboveAverage(deltaSteps: 4200, percentDiff: nil)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "worstCaseLargeNumbers_below",
                stepSummary: StepSummary(
                    todaySteps: 99999,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 99999,
                    sevenDaySampleCount: 7,
                    comparison: .belowAverage(deltaSteps: -99999, percentDiff: -99)
                ),
                expectedPartialSampleText: nil
            ),
            MatrixScenario(
                name: "worstCaseLargeNumbers_above",
                stepSummary: StepSummary(
                    todaySteps: 99999,
                    todayDistanceMeters: nil,
                    sevenDayAverageSteps: 99999,
                    sevenDaySampleCount: 7,
                    comparison: .aboveAverage(deltaSteps: 99999, percentDiff: 99)
                ),
                expectedPartialSampleText: nil
            )
        ]

        let ruleConfigs: [(TemplateSituation, RecommendationAction, MatchedRule, Bool)] = [
            (.twoConsecutiveWorkoutDays, .rest, .twoConsecutiveWorkoutDays, true),
            (.weeklyTargetMet, .walk, .weeklyTargetMet, true),
            (.noRecentWorkout, .workout, .noRecentWorkout, true),
            (.singleRecentWorkout, .walk, .singleRecentWorkout, true),
            (.profileIncomplete, .workout, .noRecentWorkout, false)
        ]

        for scenario in scenarios {
            let stepKind = StepComparisonKind(comparison: scenario.stepSummary.comparison)
            let stepVariants = TemplateCatalog.stepVariants(for: stepKind)
            let isWorstCase = scenario.name.hasPrefix("worstCase")
            let weeklyCompleted = isWorstCase ? 7 : 2
            let weeklyTarget = isWorstCase ? 7 : 2
            let stepGoal = isWorstCase ? 30000 : 7000

            for (situation, action, matchedRule, isProfileComplete) in ruleConfigs {
                let input = makeInput(
                    action: action,
                    matchedRule: matchedRule,
                    stepSummary: scenario.stepSummary,
                    weeklyWorkoutsCompleted: weeklyCompleted,
                    weeklyWorkoutTarget: weeklyTarget,
                    dailyStepGoal: stepGoal,
                    isProfileComplete: isProfileComplete
                )
                let ruleVariants = TemplateCatalog.ruleVariants(for: situation)

                for ruleVariant in ruleVariants {
                    for stepVariant in stepVariants {
                        let rendered = TemplateCatalog.compose(
                            ruleClause: ruleVariant.render(input),
                            stepClause: stepVariant.render(scenario.stepSummary)
                        )
                        let context = "\(scenario.name) | \(ruleVariant.id) x \(stepVariant.id)"

                        assertCommonFormatting(rendered, context: context)
                        assertAllowedNumbers(rendered, allowedNumbers: input.allowedNumbers, context: context)

                        if let partialText = scenario.expectedPartialSampleText {
                            #expect(rendered.contains(partialText), "Missing partial count \(partialText) in \(context)")
                        }
                        if scenario.name == "missingToday" {
                            #expect(
                                rendered.lowercased().contains("unavailable") || rendered.lowercased().contains("missing"),
                                "Missing today steps not stated plainly in \(context)"
                            )
                        }
                        if scenario.name == "missingAverage" {
                            #expect(
                                rendered.lowercased().contains("unavailable") || rendered.lowercased().contains("missing"),
                                "Missing average not stated plainly in \(context)"
                            )
                        }
                        if action == .rest {
                            assertRestDoesNotPushExercise(rendered, context: context)
                        }
                        assertNoDietWeightExtremeShamingTerms(rendered, context: context)
                    }
                }
            }
        }
    }

    // MARK: - No-Repeat History Rotation

    @Test("Rule and step selection avoids repeating recent IDs within min(variantCount - 1, 5) window")
    func noRepeatHistoryRotation() {
        let ruleInputs: [(TemplateSituation, RecommendationAction, MatchedRule, Bool)] = [
            (.twoConsecutiveWorkoutDays, .rest, .twoConsecutiveWorkoutDays, true),
            (.weeklyTargetMet, .walk, .weeklyTargetMet, true),
            (.noRecentWorkout, .workout, .noRecentWorkout, true),
            (.singleRecentWorkout, .walk, .singleRecentWorkout, true),
            (.profileIncomplete, .workout, .noRecentWorkout, false)
        ]

        let summary = StepSummary(
            todaySteps: 4200,
            todayDistanceMeters: nil,
            sevenDayAverageSteps: 5000,
            sevenDaySampleCount: 7,
            comparison: .belowAverage(deltaSteps: -800, percentDiff: -16)
        )

        for (situation, action, matchedRule, isProfileComplete) in ruleInputs {
            let variants = TemplateCatalog.ruleVariants(for: situation)
            let window = min(variants.count - 1, 5)
            let input = makeInput(
                action: action,
                matchedRule: matchedRule,
                stepSummary: summary,
                isProfileComplete: isProfileComplete
            )

            var history = TemplateHistory()
            var seenOutputs: [String] = []
            var seenRuleIdsInCycle: [String] = []

            for _ in 0..<(variants.count * 2) {
                let (output, nextHistory) = generator.selectReason(for: input, history: history)
                #expect(output.source == .template)
                seenOutputs.append(output.oneLineReason)

                let tracked = nextHistory.recentIdsBySituation[situation.rawValue] ?? []
                #expect(tracked.count <= window)
                if let latestId = tracked.last {
                    seenRuleIdsInCycle.append(latestId)
                }
                history = nextHistory
            }

            // First cycle must visit every distinct variant ID without any repeats.
            let firstCycle = Array(seenRuleIdsInCycle.prefix(variants.count))
            #expect(Set(firstCycle).count == variants.count, "Did not rotate through all rule variants for \(situation.rawValue)")

            // Sliding window of size (window + 1) must have all unique IDs.
            if seenRuleIdsInCycle.count > window {
                for start in 0...(seenRuleIdsInCycle.count - (window + 1)) {
                    let slice = seenRuleIdsInCycle[start..<(start + window + 1)]
                    #expect(Set(slice).count == window + 1, "Repeated rule variant inside window for \(situation.rawValue)")
                }
            }

            // Step variants (2 variants -> alternating) must alternate cleanly across the first 2 draws.
            #expect(seenOutputs[0] != seenOutputs[1])
        }

        // Verify all 5 step comparison kinds rotate without consecutive repeats.
        let stepSummaries: [StepSummary] = [
            StepSummary(todaySteps: nil, todayDistanceMeters: nil, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .missingToday),
            StepSummary(todaySteps: 3000, todayDistanceMeters: nil, sevenDayAverageSteps: nil, sevenDaySampleCount: 0, comparison: .missingAverage),
            StepSummary(todaySteps: 5000, todayDistanceMeters: nil, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .nearAverage(deltaSteps: 0, percentDiff: 0)),
            StepSummary(todaySteps: 4000, todayDistanceMeters: nil, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .belowAverage(deltaSteps: -1000, percentDiff: -20)),
            StepSummary(todaySteps: 6000, todayDistanceMeters: nil, sevenDayAverageSteps: 5000, sevenDaySampleCount: 7, comparison: .aboveAverage(deltaSteps: 1000, percentDiff: 20))
        ]

        for stepSummary in stepSummaries {
            let kind = StepComparisonKind(comparison: stepSummary.comparison)
            let variants = TemplateCatalog.stepVariants(for: kind)
            let input = makeInput(action: .walk, matchedRule: .singleRecentWorkout, stepSummary: stepSummary)
            var history = TemplateHistory()
            var stepIDs: [String] = []

            for _ in 0..<(variants.count * 2) {
                let (_, nextHistory) = generator.selectReason(for: input, history: history)
                let tracked = nextHistory.recentIdsBySituation[kind.historyKey] ?? []
                if let latest = tracked.last {
                    stepIDs.append(latest)
                }
                history = nextHistory
            }

            #expect(Set(stepIDs.prefix(variants.count)).count == variants.count, "Step variants failed to rotate for \(kind.rawValue)")
            for i in 1..<stepIDs.count {
                #expect(stepIDs[i] != stepIDs[i - 1], "Consecutive duplicate step variant for \(kind.rawValue)")
            }
        }
    }

    @Test("ReasonGenerating async convenience uses template source for actionable input and safetyStatic for holds")
    func reasonGeneratingConvenience() async {
        let actionable = makeInput(
            action: .workout,
            matchedRule: .noRecentWorkout,
            stepSummary: StepSummary(
                todaySteps: 4200,
                todayDistanceMeters: nil,
                sevenDayAverageSteps: 5000,
                sevenDaySampleCount: 7,
                comparison: .belowAverage(deltaSteps: -800, percentDiff: -16)
            )
        )
        let out = await generator.generateReason(for: actionable)
        #expect(out.source == .template)
        #expect(out.oneLineReason.count <= 140)

        let hold = makeInput(action: .rest, matchedRule: .painFeedbackHold, stepSummary: actionable.stepSummary)
        let holdOut = await generator.generateReason(for: hold)
        #expect(holdOut.source == .safetyStatic)
        #expect(holdOut.oneLineReason == TemplateCatalog.painFeedbackHoldMessage)
    }

    // MARK: - Helpers

    private func makeInput(
        action: RecommendationAction,
        matchedRule: MatchedRule,
        stepSummary: StepSummary,
        weeklyWorkoutsCompleted: Int = 2,
        weeklyWorkoutTarget: Int = 2,
        dailyStepGoal: Int = 7000,
        isProfileComplete: Bool = true
    ) -> ReasonInput {
        var allowed: Set<Int> = [1, 2, 7, stepSummary.sevenDaySampleCount, weeklyWorkoutsCompleted, weeklyWorkoutTarget, dailyStepGoal]
        if let today = stepSummary.todaySteps {
            allowed.insert(today)
        }
        if let avg = stepSummary.sevenDayAverageSteps {
            allowed.insert(avg)
        }
        switch stepSummary.comparison {
        case .missingToday, .missingAverage:
            break
        case .nearAverage(let delta, let percent),
             .belowAverage(let delta, let percent),
             .aboveAverage(let delta, let percent):
            allowed.insert(delta)
            allowed.insert(abs(delta))
            if let percent {
                allowed.insert(percent)
                allowed.insert(abs(percent))
            }
        }

        return ReasonInput(
            day: testDay,
            action: action,
            matchedRule: matchedRule,
            workedOutYesterday: matchedRule == .twoConsecutiveWorkoutDays || matchedRule == .singleRecentWorkout,
            workedOutTwoDaysAgo: matchedRule == .twoConsecutiveWorkoutDays,
            stepSummary: stepSummary,
            allowedNumbers: allowed,
            weeklyWorkoutsCompleted: weeklyWorkoutsCompleted,
            weeklyWorkoutTarget: weeklyWorkoutTarget,
            dailyStepGoal: dailyStepGoal,
            isProfileComplete: isProfileComplete
        )
    }

    private func assertCommonFormatting(_ text: String, context: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(!trimmed.isEmpty, "Empty output for \(context)")
        #expect(trimmed == text, "Leading/trailing whitespace in \(context)")
        #expect(text.count <= 140, "Exceeded 140 chars (\(text.count)) in \(context): \(text)")

        let lineBreaks = CharacterSet(charactersIn: "\n\r\u{2028}\u{2029}\u{0085}")
        #expect(text.rangeOfCharacter(from: lineBreaks) == nil, "Line break found in \(context)")

        #expect(!text.contains("{"), "Unfilled '{' in \(context)")
        #expect(!text.contains("}"), "Unfilled '}' in \(context)")
        #expect(!text.contains("nil"), "Literal 'nil' in \(context)")
        #expect(!text.contains("NaN"), "Literal 'NaN' in \(context)")
        #expect(!text.contains("  "), "Double space in \(context)")
    }

    private func assertZeroNumericTokens(_ text: String, context: String) {
        let hasDigits = text.rangeOfCharacter(from: .decimalDigits) != nil
        #expect(!hasDigits, "Hold message must not contain numbers in \(context): \(text)")
    }

    private func assertAllowedNumbers(_ text: String, allowedNumbers: Set<Int>, context: String) {
        let normalized = text.replacingOccurrences(
            of: #"(?<=\d),(?=\d{3}(?:,\d{3})*\b)"#,
            with: "",
            options: .regularExpression
        )
        let numberPattern = #"-?\d+(?:[.,]\d+)?(?:[kK]\b|%)?"#
        guard let regex = try? NSRegularExpression(pattern: numberPattern) else { return }
        let range = NSRange(normalized.startIndex..., in: normalized)
        for match in regex.matches(in: normalized, range: range) {
            guard let swiftRange = Range(match.range, in: normalized) else { continue }
            let rawToken = String(normalized[swiftRange])
            let isPercent = rawToken.hasSuffix("%")
            let isKilo = rawToken.hasSuffix("k") || rawToken.hasSuffix("K")
            let rawNum = (isPercent || isKilo) ? String(rawToken.dropLast()) : rawToken
            let cleanNum = rawNum.replacingOccurrences(of: ",", with: ".")
            if isKilo, let d = Double(cleanNum), d.isFinite, (d * 1000.0).rounded() == (d * 1000.0), let val = Int(exactly: d * 1000.0) {
                #expect(allowedNumbers.contains(val), "Unverified k-number '\(rawToken)' in \(context)")
            } else if cleanNum.contains("."), let d = Double(cleanNum), d.isFinite, d.rounded() == d, let val = Int(exactly: d) {
                #expect(allowedNumbers.contains(val), "Unverified decimal '\(rawToken)' in \(context)")
            } else if let val = Int(cleanNum) {
                let ok = allowedNumbers.contains(val) || (isPercent && val < 0 && allowedNumbers.contains(abs(val)))
                #expect(ok, "Unverified number '\(rawToken)' in \(context)")
            } else {
                Issue.record("Unparseable numeric token '\(rawToken)' in \(context)")
            }
        }
    }

    private func assertRestDoesNotPushExercise(_ text: String, context: String) {
        let pushPattern = #"\b(?:go\s+for\s+a\s+(?:run|walk|jog)|go\s+(?:run|running|walk|walking|jog|jogging)|take\s+a\s+walk|start\s+a\s+workout|do\s+a\s+workout|workout\s+today|time\s+for\s+a\s+(?:beginner\s+)?workout|hit\s+the\s+gym|lift\s+weights|train\s+hard|push\s+yourself|keep\s+moving)\b"#
        let regex = try? NSRegularExpression(pattern: pushPattern, options: [.caseInsensitive])
        let range = NSRange(text.startIndex..., in: text)
        let match = regex?.firstMatch(in: text, range: range)
        #expect(match == nil, "Rest output pushed exercise in \(context): \(text)")
    }

    private func assertNoDietWeightExtremeShamingTerms(_ text: String, context: String) {
        let lowered = text.lowercased()
        let forbiddenSubstrings = [
            "diagnos", "prescrib", "medication", "symptom", "disease", "illness", "doctor", "physician",
            "calorie", "deficit", "keto", "diet", "fasting", "macro", "carb", "protein", "meal plan",
            "target weight", "goal weight", "ideal weight", "lose weight", "weight loss", "body fat", "bmi",
            "make up for", "make-up", "burn off", "work off", "slacker", "excuse", "lazy", "missed",
            "extreme", "max out", "until failure", "no pain no gain", "overtrain"
        ]
        for term in forbiddenSubstrings {
            #expect(!lowered.contains(term), "Disallowed term '\(term)' in \(context): \(text)")
        }
    }
}
