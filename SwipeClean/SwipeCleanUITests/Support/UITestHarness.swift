import XCTest

enum UITestHarness {
    static func freshLaunch(
        app: XCUIApplication,
        permission: String,
        fakeNowISO8601: String = "2025-01-01T12:00:00Z",
        extraArguments: [String] = [],
        extraEnvironment: [String: String] = [:],
        waitElement: ((XCUIApplication) -> XCUIElement)? = { $0.tabBars.buttons.element(boundBy: 0) },
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        app.terminate()

        var arguments: [String] = [
            "--factory-reset",
            "--use-mock",
            "deterministic",
            "--mock-permission",
            permission
        ]
        arguments.append(contentsOf: extraArguments)

        var environment = extraEnvironment
        environment["SWC_FAKE_NOW"] = fakeNowISO8601

        app.launchArguments = arguments
        app.launchEnvironment = environment
        app.launch()

        if let waitElement {
            let element = waitElement(app)
            XCTAssertTrue(
                element.waitForExistence(timeout: 15),
                "Expected element to appear after launch",
                file: file,
                line: line
            )
        }
    }
}
