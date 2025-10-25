import XCTest

final class SwipeCleanUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPermissionRequestAppearsWhenNotAuthorized() throws {
        UITestHarness.freshLaunch(
            app: app,
            permission: "notDetermined",
            waitElement: { $0.staticTexts["permission_title_label"] }
        )
        SwipeCleanUITestFlows.permissionRequest(app: app, testCase: self)
    }

    func testDuplicatesToSummaryFlow() throws {
        UITestHarness.freshLaunch(app: app, permission: "authorized")
        SwipeCleanUITestFlows.duplicatesToSummary(app: app, testCase: self)
    }

    func testSwipeDeckGestures() throws {
        UITestHarness.freshLaunch(app: app, permission: "authorized")

        let card = app.otherElements["swipe.card"]
        swc_waitFor(element: card)
        let initialIdentifier = card.label

        let queueLabel = app.staticTexts["queue.summary"]
        swc_waitFor(element: queueLabel)
        XCTAssertTrue(queueLabel.label.contains("0"), "Expected empty queue at start, got \(queueLabel.label)")

        SwipeCleanUITestFlows.dragCard(app: app, testCase: self, dx: 0, dy: 220)

        var queueUpdated = false
        for _ in 0..<5 {
            if queueLabel.label.contains("1") {
                queueUpdated = true
                break
            }
            sleep(1)
        }
        XCTAssertTrue(queueUpdated, "Queue summary after down swipe: \(queueLabel.label)")
        let undoToast = app.descendants(matching: .any).matching(identifier: "undo.toast").firstMatch
        let undoButton = app.buttons["undo.button"]
        XCTAssertTrue(undoButton.waitForExistence(timeout: 5))
        if undoToast.exists {
            XCTAssertTrue(undoToast.label.localizedCaseInsensitiveContains("Queue"))
        }

        undoButton.tap()
        XCTAssertFalse(undoButton.waitForExistence(timeout: 2))
        var queueCleared = false
        for _ in 0..<5 {
            if queueLabel.label.contains("0") {
                queueCleared = true
                break
            }
            sleep(1)
        }
        XCTAssertTrue(queueCleared, "Queue summary after undo: \(queueLabel.label)")
        XCTAssertFalse(undoToast.exists)

        SwipeCleanUITestFlows.dragCard(app: app, testCase: self, dx: 220, dy: 0)
        XCTAssertFalse(app.buttons["undo.button"].waitForExistence(timeout: 1))
        XCTAssertFalse(undoToast.exists)
        XCTAssertTrue(queueLabel.label.contains("0"))

        SwipeCleanUITestFlows.dragCard(app: app, testCase: self, dx: -220, dy: 0)
        XCTAssertFalse(app.buttons["undo.button"].waitForExistence(timeout: 1))
        XCTAssertFalse(undoToast.exists)
        XCTAssertTrue(queueLabel.label.contains("0"))

        SwipeCleanUITestFlows.dragCard(app: app, testCase: self, dx: 0, dy: -220)
        XCTAssertTrue(undoButton.waitForExistence(timeout: 5))
        if undoToast.exists {
            XCTAssertTrue(undoToast.label.localizedCaseInsensitiveContains("Favor"))
        }
        undoButton.tap()
        XCTAssertFalse(undoButton.waitForExistence(timeout: 2))
        XCTAssertFalse(undoToast.exists)
    }

    func testPermissionGateLimited() throws {
        UITestHarness.freshLaunch(app: app, permission: "limited")
        SwipeCleanUITestFlows.permissionGateLimited(app: app, testCase: self)
    }
}
