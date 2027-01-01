import UIKit
import XCTest

final class DictionaryFreeUITests: XCTestCase {
    private static let timeout: TimeInterval = 30

    // MARK: Tests

    @MainActor func testLaunchFocusesSearch() {
        let app = launch()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: Self.timeout))
        attach(app, "home")
        // Typing without a tap works only if the field has focus.
        app.typeText("bri")
        XCTAssertTrue(element("result-bridge", in: app).waitForExistence(timeout: Self.timeout))
        attach(app, "results")
    }

    @MainActor func testReturnOpensFirstResult() {
        let app = launch()
        search("bridge\n", in: app)
        assertHeading("bridge", in: app)
    }

    @MainActor func testSavedWordSurvivesRelaunch() {
        var app = launch()
        open("bridge", in: app)
        let save = element("saveButton", in: app)
        XCTAssertEqual(save.label, "Save")
        save.tap()
        XCTAssertTrue(waitUntil { save.label == "Remove from Saved" })
        attach(app, "word-light")

        app.terminate()
        app = launch(reset: false)
        tapToolbarButton("savedButton", in: app)
        let saved = element("saved-bridge", in: app)
        XCTAssertTrue(saved.waitForExistence(timeout: Self.timeout))
        attach(app, "saved")
        saved.tap()
        assertHeading("bridge", in: app)
    }

    @MainActor func testDarkAppearancePersistsAndSystemTakesEffectAtOnce() {
        XCUIDevice.shared.appearance = .light
        var app = launch(appearance: nil)
        tapToolbarButton("settingsButton", in: app)
        tap("Dark", in: app)
        XCTAssertTrue(waitUntil { self.brightness(of: app) < 0.4 }, "Dark did not take effect")

        app.terminate()
        app = launch(appearance: nil)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(waitUntil { self.brightness(of: app) < 0.4 }, "Dark did not persist")
        open("bridge", in: app)
        attach(app, "word-dark")
        app.navigationBars.buttons.firstMatch.tap()

        tapToolbarButton("settingsButton", in: app)
        tap("System", in: app)
        XCTAssertTrue(waitUntil { self.brightness(of: app) > 0.6 }, "System did not take effect")
        attach(app, "settings")
    }

    @MainActor func testAbout() {
        let app = launch()
        tapToolbarButton("settingsButton", in: app)
        tap("aboutButton", in: app)
        let heading = element("aboutHeading", in: app)
        XCTAssertTrue(heading.waitForExistence(timeout: Self.timeout))
        attach(app, "about")
    }

    @MainActor func testLargestTextSize() {
        let app = launch(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        open("bridge", in: app)
        let heading = element("wordHeading", in: app)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(heading.frame.height, 40)
        XCTAssertGreaterThanOrEqual(heading.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(heading.frame.maxX, window.maxX)
        XCTAssertTrue(heading.isHittable)
        attach(app, "word-large-text")
    }

    @MainActor func testSynonymOpensItsPage() {
        let app = launch()
        open("lucid", in: app)
        let synonym = element("link-Synonyms", in: app)
        XCTAssertTrue(synonym.waitForExistence(timeout: Self.timeout))
        let word = synonym.label
        scroll(to: synonym, in: app)
        synonym.tap()
        assertHeading(word, in: app)
    }

    @MainActor func testOffensiveWordHasNoPictures() {
        let app = launch()
        open("bridge", in: app)
        XCTAssertTrue(app.staticTexts["Pictures"].waitForExistence(timeout: Self.timeout))

        app.terminate()
        app.launch()
        open("fuck", in: app)
        XCTAssertTrue(element("offensiveLabel", in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.staticTexts["Verb"].waitForExistence(timeout: Self.timeout))
        XCTAssertFalse(app.staticTexts["Pictures"].exists)
    }

    @MainActor func testNoResults() {
        let app = launch()
        search("zzzzqqq", in: app)
        let message = element("noMatch", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: Self.timeout))
        XCTAssertEqual(message.label, "No match for “zzzzqqq”")
        attach(app, "no-results")
    }

    @MainActor func testContactSheet() {
        let app = launch(extraArguments: ["-contactSheet"])
        // The full database has over 128,000 entries to read first.
        let range = element("contactSheetRange", in: app)
        XCTAssertTrue(range.waitForExistence(timeout: 180))
        let next = app.buttons["Next"]
        var page = 1
        attach(app, "contact-sheet-\(page)")
        while next.exists, page < 60 {
            let previous = range.label
            next.tap()
            XCTAssertTrue(waitUntil { range.label != previous })
            page += 1
            attach(app, "contact-sheet-\(page)")
        }
        XCTAssertFalse(next.exists)
    }

    // MARK: Helpers

    /// `appearance` overrides the stored setting for this launch only.
    @MainActor private func launch(
        reset: Bool = true, appearance: String? = "light", extraArguments: [String] = []
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        if let appearance { app.launchArguments += ["-appearance", appearance] }
        app.launchArguments += extraArguments
        if reset { app.launchArguments.append("-resetLibrary") }
        app.launch()
        return app
    }

    @MainActor private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor private func tap(_ identifier: String, in app: XCUIApplication) {
        let target = element(identifier, in: app)
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout), "\(identifier) is missing")
        target.tap()
    }

    @MainActor private func search(_ text: String, in app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        field.tap()
        field.typeText(text)
    }

    @MainActor private func open(_ word: String, in app: XCUIApplication) {
        search(word, in: app)
        tap("result-\(word)", in: app)
        assertHeading(word, in: app)
    }

    @MainActor private func assertHeading(_ word: String, in app: XCUIApplication) {
        // A nested page keeps the previous one behind it, so look for the heading by its text too.
        let heading = app.staticTexts.matching(identifier: "wordHeading")
            .matching(NSPredicate(format: "label ==[cd] %@", word)).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: Self.timeout), "The page of \(word) did not open")
    }

    /// The search field can hide the toolbar while it has focus.
    @MainActor private func tapToolbarButton(_ identifier: String, in app: XCUIApplication) {
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: Self.timeout))
        let button = element(identifier, in: app)
        if !waitUntil(timeout: 5, { button.exists && button.isHittable }) {
            for label in ["Close", "Cancel", "close", "cancel"] where app.buttons[label].exists {
                app.buttons[label].firstMatch.tap()
                break
            }
        }
        tap(identifier, in: app)
    }

    @MainActor private func scroll(to target: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<15 where !target.isHittable { app.swipeUp() }
    }

    @MainActor private func waitUntil(timeout: TimeInterval = timeout, _ condition: () -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        }
        return condition()
    }

    /// The average brightness of the screen, from 0 to 1.
    @MainActor private func brightness(of app: XCUIApplication) -> Double {
        let side = 16
        guard let image = app.screenshot().image.cgImage,
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
              ) else { return 0.5 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return 0.5 }
        let pixels = UnsafeRawBufferPointer(start: data, count: side * side)
        return pixels.reduce(0) { $0 + Double($1) } / Double(side * side * 255)
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        // A new simulator shows system notifications that would cover the app.
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .otherElements["NotificationShortLookView"].firstMatch
        _ = banner.waitForNonExistence(timeout: Self.timeout)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
