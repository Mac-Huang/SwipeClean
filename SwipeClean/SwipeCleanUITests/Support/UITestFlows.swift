import XCTest
import CoreGraphics

enum SwipeCleanUITestFlows {
    static func duplicatesToSummary(app: XCUIApplication, testCase: XCTestCase) {
        let duplicatesButton = app.buttons["duplicates.toolbar.button"]
        testCase.swc_waitFor(element: duplicatesButton)
        duplicatesButton.tap()

        let clusterZero = app.descendants(matching: .any)
            .matching(identifier: "duplicates.cluster.0")
            .firstMatch
        testCase.swc_waitFor(element: clusterZero)

        let queueButton = app.descendants(matching: .any)
            .matching(identifier: "action.queueSelected")
            .firstMatch
        testCase.swc_waitFor(element: queueButton)
        queueButton.tap()

        let trashTab = app.tabBars.buttons.element(boundBy: 1)
        testCase.swc_waitFor(element: trashTab, timeout: 10)
        trashTab.tap()

        let grid = app.otherElements["trashReview.grid"]
        testCase.swc_waitFor(element: grid)

        let deleteButton = app.buttons["trash.deleteSelected"]
        testCase.swc_waitFor(element: deleteButton)
        var attempts = 0
        while !deleteButton.isHittable && attempts < 3 {
            app.swipeUp()
            attempts += 1
        }
        testCase.swc_waitFor(element: deleteButton)
        let nonZeroPredicate = NSPredicate(format: "NOT (label ENDSWITH[c] %@)", "0 items")
        let nonZeroExpectation = XCTNSPredicateExpectation(predicate: nonZeroPredicate, object: deleteButton)
        _ = XCTWaiter().wait(for: [nonZeroExpectation], timeout: 5)
        XCTAssertTrue(deleteButton.isEnabled, "Delete button is disabled unexpectedly")
        let buttonFrame = deleteButton.frame
        let appFrame = app.frame
        if appFrame.width > 0, appFrame.height > 0 {
            let normalized = CGVector(dx: buttonFrame.midX / appFrame.width,
                                      dy: buttonFrame.midY / appFrame.height)
            app.coordinate(withNormalizedOffset: normalized).tap()
        } else {
            deleteButton.tap()
        }

        let confirmLabel = NSLocalizedString("trash_confirm_delete", comment: "")
        let confirmPredicate = NSPredicate(format: "identifier == %@ OR label == %@", "trash.confirmDelete", confirmLabel)
        let confirmElement = app.descendants(matching: .any).matching(confirmPredicate).firstMatch
        if confirmElement.waitForExistence(timeout: 10) {
            confirmElement.tap()
        } else if app.alerts.firstMatch.waitForExistence(timeout: 2) || app.sheets.firstMatch.waitForExistence(timeout: 2) {
            let container = app.alerts.firstMatch.exists ? app.alerts.firstMatch : app.sheets.firstMatch
            let confirmButton = container.descendants(matching: .any).matching(confirmPredicate).firstMatch
            testCase.swc_waitFor(element: confirmButton)
            confirmButton.tap()
        } else {
            XCTFail("Confirmation dialog did not appear for delete action:\n\(app.debugDescription)")
        }

        let summaryTitle = app.staticTexts["summary.title"]
        testCase.swc_waitFor(element: summaryTitle, timeout: 20)
        let doneButton = app.buttons["summary.done"]
        testCase.swc_waitFor(element: doneButton)
        doneButton.tap()
    }

    static func permissionGateLimited(app: XCUIApplication, testCase: XCTestCase) {
        let badge = app.staticTexts["perm.limitedBadge"]
        testCase.swc_waitFor(element: badge)

        let manageButton = app.buttons["perm.manageAccess"]
        testCase.swc_waitFor(element: manageButton)
        manageButton.tap()

        let requestFullAccess = app.buttons["perm.requestFullAccess"]
        XCTAssertTrue(requestFullAccess.exists)
    }

    static func permissionRequest(app: XCUIApplication, testCase: XCTestCase) {
        let title = app.staticTexts["permission_title_label"]
        testCase.swc_waitFor(element: title)
    }

    static func dragCard(app: XCUIApplication,
                         testCase: XCTestCase,
                         dx: CGFloat,
                         dy: CGFloat,
                         holdDuration: TimeInterval = 0.05) {
        let card = app.otherElements["swipe.card"]
        testCase.swc_waitFor(element: card)
        let frame = card.frame
        let appFrame = app.frame
        let startVector = CGVector(dx: (frame.midX / appFrame.width), dy: (frame.midY / appFrame.height))
        let endVector = CGVector(dx: ((frame.midX + dx) / appFrame.width), dy: ((frame.midY + dy) / appFrame.height))
        let start = app.coordinate(withNormalizedOffset: startVector)
        let end = app.coordinate(withNormalizedOffset: endVector)
        start.press(forDuration: holdDuration, thenDragTo: end)
    }
}
