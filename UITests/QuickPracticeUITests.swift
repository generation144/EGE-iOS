import XCTest

final class QuickPracticeUITests: XCTestCase {
    func testFiveQuestionButtonsAndReturnHome() throws {
        let app = XCUIApplication()
        app.launch()
        let start = app.buttons["practice.quickFive"]
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        start.tap()

        func tap(_ id: String) {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            for _ in 0..<5 where !button.isHittable {
                if button.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
            }
            button.tap()
        }
        let field = app.textFields["practice.input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        // 1 is syntactically valid for all short answers except an ordered pair.
        field.typeText(field.placeholderValue?.contains("точку с запятой") == true ? "1;1" : "1")
        if app.buttons["practice.dismissKeyboard"].isHittable { app.buttons["practice.dismissKeyboard"].tap() }
        tap("practice.check")
        tap("practice.solution")
        tap("practice.retry")
        XCTAssertTrue(field.exists)
        for _ in 0..<5 { tap("practice.skip") }
        tap("practice.done")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }
}
