import XCTest

final class SwipeCleanScenarioUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAllScenarios() throws {
        UITestHarness.freshLaunch(app: app, permission: "authorized")
        SwipeCleanUITestFlows.duplicatesToSummary(app: app, testCase: self)

        UITestHarness.freshLaunch(app: app, permission: "limited")
        SwipeCleanUITestFlows.permissionGateLimited(app: app, testCase: self)

        UITestHarness.freshLaunch(
            app: app,
            permission: "notDetermined",
            waitElement: { $0.staticTexts["permission_title_label"] }
        )
        SwipeCleanUITestFlows.permissionRequest(app: app, testCase: self)
    }
}
