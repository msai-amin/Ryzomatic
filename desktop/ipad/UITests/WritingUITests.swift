import XCTest

final class WritingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testWriteThenReopen() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        // A private library for this run, kept across the relaunch below.
        app.launchArguments = ["-librarySlot", UUID().uuidString]
        app.launch()
        let sample = app.buttons["Try a sample document"]
        XCTAssertTrue(sample.waitForExistence(timeout: 30))
        keep("1 Empty library")
        sample.tap()

        let write = app.descendants(matching: .any)["Write"].firstMatch
        XCTAssertTrue(write.waitForExistence(timeout: 15))
        expect(write, "0 strokes")
        write.tap()
        let finger = app.descendants(matching: .any)["Draw with finger"].firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 10))

        // With finger drawing off, a finger must scroll and leave no ink.
        stroke(app, y: 0.45)
        sleep(1)
        expect(write, "0 strokes")

        finger.tap()
        stroke(app, y: 0.5)
        stroke(app, y: 0.6)
        expect(write, "2 strokes")
        keep("2 Writing")

        app.buttons["Undo"].firstMatch.tap()
        expect(write, "1 strokes")
        sleep(2)
        app.terminate()
        app.launch()
        XCTAssertTrue(write.waitForExistence(timeout: 30))
        expect(write, "1 strokes")
        keep("3 Reopened")
        app.buttons["Notes and highlights"].firstMatch.tap()
        sleep(1)
        keep("4 Panel")
    }

    private func stroke(_ app: XCUIApplication, y: Double) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: y))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: y + 0.04)))
    }
    private func expect(_ element: XCUIElement, _ value: String) {
        let match = NSPredicate(format: "value BEGINSWITH %@", value)
        let wait = expectation(for: match, evaluatedWith: element)
        if XCTWaiter().wait(for: [wait], timeout: 15) != .completed {
            keep("Failure")
            XCTFail("Expected \(value), found \(String(describing: element.value))")
        }
    }
}
