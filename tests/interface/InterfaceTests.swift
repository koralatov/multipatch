import XCTest

final class InterfaceTests: XCTestCase {
    @MainActor
    func testPatchWindowsAndKeyboardCommands() throws {
        let app = XCUIApplication()
        app.launch()
        let window = app.windows["MultiPatch"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let action = window.buttons["runPatch"]
        XCTAssertEqual(action.label, "Apply Patch…")
        XCTAssertFalse(action.isEnabled)
        try app.performAccessibilityAudit()

        app.typeKey("o", modifierFlags: .command)
        XCTAssertTrue(window.sheets.firstMatch.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])

        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Create Patch"].click()
        XCTAssertEqual(action.label, "Create Patch…")
        XCTAssertFalse(action.isEnabled)
        XCTAssertTrue(window.buttons["Choose modified file"].exists)
        try app.performAccessibilityAudit()

        app.menuBars.menuBarItems["Help"].click()
        XCTAssertTrue(app.menuItems["MultiPatch Help"].exists)
    }
}
