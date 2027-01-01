import XCTest

final class FitnessAppUITests: XCTestCase {
    @MainActor
    func testEndToEndFlowsAndScreenshots() throws {
        let app = XCUIApplication()
        app.launch()

        // Ensure clean baseline (clear safety check-in / pain pause if active, clear workouts)
        let clearSafetyButton = app.buttons["Clear today's pain or unwell check-in"]
        if clearSafetyButton.waitForExistence(timeout: 2) {
            clearSafetyButton.tap()
        }
        let clearPainButton = app.buttons["Clear pain pause"]
        if clearPainButton.waitForExistence(timeout: 2) {
            clearPainButton.tap()
            let confirm = app.buttons["Confirm clearance"]
            if confirm.waitForExistence(timeout: 2) {
                confirm.tap()
            }
        }

        app.tabBars.buttons["Workouts"].tap()
        while app.buttons["Delete workout"].firstMatch.waitForExistence(timeout: 1) {
            app.buttons["Delete workout"].firstMatch.tap()
        }

        // 1. Today screen (Rule 3: WORKOUT)
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["WORKOUT"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "01-today-workout")

        // 2. Rule 1 safety hold hides primary action button
        app.buttons["Flag pain, chest symptoms, fainting, or feeling unwell"].tap()
        XCTAssertTrue(app.staticTexts["Safety pause"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Log workout"].exists, "Log workout button must be hidden under Rule 1")
        XCTAssertFalse(app.buttons["View workout"].exists, "View workout button must be hidden under Rule 1")
        attachScreenshot(app, name: "02-today-safety-hold")

        app.buttons["Clear today's pain or unwell check-in"].tap()
        let primaryAction = app.buttons["View workout"].exists ? app.buttons["View workout"] : app.buttons["Log workout"]
        XCTAssertTrue(primaryAction.waitForExistence(timeout: 5))

        // 3. Tap primary CTA -> type duration "45" -> dismiss keypad -> switch tab -> verify preserved
        primaryAction.tap()
        let durationField = app.textFields["30"]
        scrollToElement(durationField, in: app)
        XCTAssertTrue(durationField.waitForExistence(timeout: 5))
        durationField.tap()
        durationField.typeText("\u{8}\u{8}45")
        let doneButton = app.buttons["Done"].firstMatch
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5))
        doneButton.tap()

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["PROFILE"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Workouts"].tap()
        scrollToElement(durationField, in: app)
        XCTAssertEqual(durationField.value as? String ?? "", "45")

        // 4. Select yesterday in DatePicker, save workout, verify Today refreshes to WALK
        let datePicker = app.datePickers.firstMatch
        XCTAssertTrue(datePicker.waitForExistence(timeout: 5))
        datePicker.tap()
        let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let dayNumber = Calendar.current.component(.day, from: yesterdayDate)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let yesterdayISO = formatter.string(from: yesterdayDate)

        let monthDayFormatter = DateFormatter()
        monthDayFormatter.locale = Locale(identifier: "en_US")
        monthDayFormatter.dateFormat = "MMMM d"
        let monthDay = monthDayFormatter.string(from: yesterdayDate)

        let dayButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label == %@", monthDay, "\(dayNumber)")).firstMatch
        if dayButton.waitForExistence(timeout: 3) {
            dayButton.tap()
        }
        // Dismiss calendar popover if open
        app.staticTexts["LOG WORKOUT"].tap()

        app.buttons["Save workout"].tap()
        XCTAssertTrue(app.staticTexts[yesterdayISO].waitForExistence(timeout: 5), "Yesterday workout (\(yesterdayISO)) should be saved")
        attachScreenshot(app, name: "03-log-workout")

        // Switch back to Today and verify B4 is fixed (Today updates to WALK)
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["WALK"].waitForExistence(timeout: 5), "Today must refresh to WALK after logging yesterday's workout")
        attachScreenshot(app, name: "04-today-walk")

        // 5. Profile screen: enter decimal-comma weight, dismiss keypad, save
        app.tabBars.buttons["Profile"].tap()
        let weightField = app.textFields["Weight (kg)"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 5))
        weightField.tap()
        if let current = weightField.value as? String, !current.isEmpty, current != "Weight (kg)" {
            weightField.typeText(String(repeating: "\u{8}", count: current.count))
        }
        weightField.typeText("72,5")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Save profile & goals"].tap()
        XCTAssertTrue(app.staticTexts["72.5 kg"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "05-profile-weight")
    }

    @MainActor
    func testClearPainPauseCancelAndConfirm() throws {
        let app = XCUIApplication()
        app.launch()

        // Clean workouts & pain check-in
        app.tabBars.buttons["Today"].tap()
        let clearSafetyButton = app.buttons["Clear today's pain or unwell check-in"]
        if clearSafetyButton.waitForExistence(timeout: 2) {
            clearSafetyButton.tap()
        }

        // Log a workout with Pain feedback
        app.tabBars.buttons["Workouts"].tap()
        while app.buttons["Delete workout"].firstMatch.waitForExistence(timeout: 1) {
            app.buttons["Delete workout"].firstMatch.tap()
        }
        let painChip = app.buttons["Pain"]
        scrollToElement(painChip, in: app)
        XCTAssertTrue(painChip.waitForExistence(timeout: 5))
        painChip.tap()
        let saveWorkoutButton = app.buttons["Save workout"]
        scrollToElement(saveWorkoutButton, in: app)
        saveWorkoutButton.tap()

        // Verify Today shows REST and Clear pain pause
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["REST"].waitForExistence(timeout: 5))
        let clearPainButton = app.buttons["Clear pain pause"]
        XCTAssertTrue(clearPainButton.waitForExistence(timeout: 5))

        // Cancel keeps pain pause active
        clearPainButton.tap()
        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.waitForExistence(timeout: 5))
        cancelButton.tap()
        XCTAssertTrue(app.staticTexts["REST"].waitForExistence(timeout: 5))
        XCTAssertTrue(clearPainButton.exists)

        // Confirm clearance removes pain pause
        clearPainButton.tap()
        let confirmButton = app.buttons["Confirm clearance"]
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 5))
        confirmButton.tap()
        XCTAssertFalse(app.buttons["Clear pain pause"].waitForExistence(timeout: 2))

        // Clean up logged workout so simulator state stays tidy
        app.tabBars.buttons["Workouts"].tap()
        while app.buttons["Delete workout"].firstMatch.waitForExistence(timeout: 1) {
            app.buttons["Delete workout"].firstMatch.tap()
        }
    }

    @MainActor
    func testLocalExerciseDetailOpensWithoutExternalLinks() throws {
        let app = XCUIApplication()
        app.launch()

        // Ensure complete profile so Today shows workout plan
        app.tabBars.buttons["Profile"].tap()
        let ageField = app.textFields["Age"]
        XCTAssertTrue(ageField.waitForExistence(timeout: 5))
        if (ageField.value as? String ?? "").isEmpty || (ageField.value as? String ?? "") == "Age" {
            ageField.tap()
            ageField.typeText("30")
            app.buttons["Done"].firstMatch.tap()
        }
        let weightField = app.textFields["Weight (kg)"]
        if (weightField.value as? String ?? "").isEmpty || (weightField.value as? String ?? "") == "Weight (kg)" {
            weightField.tap()
            weightField.typeText("70")
            app.buttons["Done"].firstMatch.tap()
        }
        app.buttons["Save profile & goals"].tap()

        // Ensure no workouts or pain flags block the plan
        app.tabBars.buttons["Workouts"].tap()
        while app.buttons["Delete workout"].firstMatch.waitForExistence(timeout: 1) {
            app.buttons["Delete workout"].firstMatch.tap()
        }
        app.tabBars.buttons["Today"].tap()
        let clearSafetyButton = app.buttons["Clear today's pain or unwell check-in"]
        if clearSafetyButton.waitForExistence(timeout: 2) {
            clearSafetyButton.tap()
        }

        // Open Workouts and verify expandable plan card opens in place and collapses on second tap
        app.tabBars.buttons["Workouts"].tap()
        let squatButton = app.buttons["Expand Bodyweight Squat"].firstMatch
        XCTAssertTrue(squatButton.waitForExistence(timeout: 5))
        squatButton.tap()
        XCTAssertTrue(app.staticTexts["Steps"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Safety note"].waitForExistence(timeout: 5))

        let collapseSquat = app.buttons["Collapse Bodyweight Squat"].firstMatch
        XCTAssertTrue(collapseSquat.waitForExistence(timeout: 5))
        collapseSquat.tap()
        XCTAssertFalse(app.staticTexts["Safety note"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testCaptureM3Tabs() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Weigh-in"].exists, "Weigh-in tab must be removed")
        attachScreenshot(app, name: "m3-today")

        app.tabBars.buttons["Workouts"].tap()
        XCTAssertTrue(app.staticTexts["LOG WORKOUT"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "m3-workouts")

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["PROFILE"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "m3-profile")
    }

    @MainActor
    func testStage4HistoryTrendsAwardsAndCustomSummary() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))

        // Clear safety check-in if active
        let clearSafetyButton = app.buttons["Clear today's pain or unwell check-in"]
        if clearSafetyButton.waitForExistence(timeout: 2) {
            clearSafetyButton.tap()
        }

        // 1. Push HistoryView from Today
        let historyButton = app.buttons["History"]
        XCTAssertTrue(historyButton.waitForExistence(timeout: 5))
        historyButton.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Day"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Week"].exists)
        XCTAssertTrue(app.buttons["Month"].exists)
        app.buttons["Month"].tap()
        attachScreenshot(app, name: "s4-history-month")

        app.navigationBars.buttons.element(boundBy: 0).tap()

        // 2. Push TrendsAwardsView from Today
        let trendsButton = app.buttons["Trends & Milestones"]
        XCTAssertTrue(trendsButton.waitForExistence(timeout: 5))
        trendsButton.tap()
        XCTAssertTrue(app.navigationBars["Trends & Milestones"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["7 days"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["30 days"].exists)
        XCTAssertTrue(app.staticTexts["MILESTONES"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "s4-trends-milestones")

        app.navigationBars.buttons.element(boundBy: 0).tap()

        // 3. Open CustomSummarySheet from Today
        let customizeButton = app.buttons["Customize summary"]
        scrollToElement(customizeButton, in: app)
        XCTAssertTrue(customizeButton.waitForExistence(timeout: 5))
        customizeButton.tap()
        XCTAssertTrue(app.navigationBars["Customize summary"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "s4-custom-summary")

        let saveButton = app.buttons["Save"]
        scrollToElement(saveButton, in: app)
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5))
        saveButton.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 5) {
        var swipes = 0
        while !element.exists && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
