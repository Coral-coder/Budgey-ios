import XCTest

/// Walks through the app the way a new user would, typing in real entries through the UI,
/// and saves a screenshot at each stop. Run by .github/workflows/screenshots.yml.
final class ScreenshotTour: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-fresh", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // A receipt photo for the scanner, since the simulator has no camera.
        if let path = ProcessInfo.processInfo.environment["RECEIPT_FIXTURE"]
            ?? Bundle(for: ScreenshotTour.self).path(forResource: "receipt", ofType: "png") {
            app.launchEnvironment["UITEST_RECEIPT"] = path
        }
        // Sample PDF receipt, order email and bank CSV for the import screen.
        if let dir = ProcessInfo.processInfo.environment["IMPORT_FIXTURES"], !dir.isEmpty {
            app.launchEnvironment["UITEST_IMPORT_DIR"] = dir
        }
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            app.launchEnvironment["UITEST_EXPORT_DIR"] = dir
        }
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let el = element(id)
        XCTAssertTrue(el.waitForExistence(timeout: timeout), "Couldn't find \(id)", file: file, line: line)
        el.tap()
    }

    private func type(_ text: String, into id: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.textFields[id]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Couldn't find field \(id)", file: file, line: line)
        field.tap()
        field.typeText(text)
    }

    private func keys(_ amount: String) {
        for ch in amount {
            tap("key." + (ch == "." ? "dot" : String(ch)))
        }
    }

    private func snap(_ name: String) {
        sleep(1)
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    /// Taps through any level-up or badge pop-ups, saving the first one if asked.
    private func dismissCelebrations(snapFirstAs name: String? = nil) {
        var first = true
        while element("celebrate.ok").waitForExistence(timeout: 3) {
            if first, let name { snap(name) }
            first = false
            element("celebrate.ok").tap()
            sleep(1)
        }
    }

    private func addSpend(_ amount: String, _ envelope: String, _ note: String,
                          snapAs: String? = nil, celebration: String? = nil) {
        tap("add.fab")
        tap("chip.\(envelope)")
        type(note + "\n", into: "add.note")
        keys(amount)
        if let snapAs { snap(snapAs) }
        tap("add.save")
        dismissCelebrations(snapFirstAs: celebration)
    }

    func testTour() {
        XCTAssertTrue(app.textFields["onb.name"].waitForExistence(timeout: 20))
        snap("01-hello")
        type("Shellz\n", into: "onb.name")
        keys("2000")
        snap("02-budget")
        tap("onb.next")
        for envelope in ["Groceries", "Eating out", "Transport", "Fun", "Coffee"] {
            tap("starter.\(envelope)")
        }
        snap("03-envelopes")
        tap("onb.done")
        dismissCelebrations()

        // Scan a receipt: Budgey reads it and picks the Groceries envelope.
        tap("add.fab")
        tap("add.scan")
        let fromPhotos = app.buttons["Choose from Photos"].firstMatch
        XCTAssertTrue(fromPhotos.waitForExistence(timeout: 5))
        fromPhotos.tap()
        let result = element("scan.result")
        let read = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] 'Sunny Days'"), object: result)
        let ok = XCTWaiter().wait(for: [read], timeout: 40) == .completed
        snap("04-scan")
        XCTAssertTrue(ok, "Receipt read as: \(result.label)")
        XCTAssertTrue(result.label.contains("Groceries"), "Envelope guess: \(result.label)")
        XCTAssertTrue(app.staticTexts["26.79"].exists, "Total wasn't filled in")
        tap("add.save")
        dismissCelebrations(snapFirstAs: "05-level-up")

        addSpend("4.75", "Coffee", "Oat latte")
        addSpend("18.50", "Eating out", "Ramen night", snapAs: "04-add-spend")
        addSpend("6", "Transport", "Bus fare")
        snap("06-home")

        // Fix a spend after it's logged: open it, make an "Other necessities" envelope and move it there.
        tap("spend.Bus fare")
        XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10), "The spend didn't open for editing")
        tap("add.newEnvelope")
        tap("idea.Other necessities")
        snap("14-new-envelope")
        tap("envelope.save")
        XCTAssertTrue(element("chip.Other necessities").waitForExistence(timeout: 10), "The new envelope isn't on the spend screen")
        snap("15-edit-spend")
        tap("add.save")
        dismissCelebrations()
        let moved = element("spend.Bus fare")
        XCTAssertTrue(moved.waitForExistence(timeout: 10), "The edited spend is missing")
        XCTAssertTrue(moved.label.contains("Other necessities"), "The spend didn't move: \(moved.label)")

        // Money in: set up hourly pay, then log a paycheck from it.
        tap("income.addPay")
        type("Day job", into: "pay.name")
        type("25", into: "pay.amount")
        let monthly = element("pay.monthly")
        XCTAssertTrue(monthly.waitForExistence(timeout: 10), "No monthly estimate for the pay")
        XCTAssertTrue(monthly.label.contains("4,333"), "25/hr at 40 hrs a week read as: \(monthly.label)")
        snap("16-pay")
        tap("pay.save")
        tap("income.log")
        tap("inchip.Day job")
        XCTAssertTrue(app.staticTexts["2000"].waitForExistence(timeout: 5), "A paycheck every 2 weeks didn't fill in $2,000")
        type("Paycheck\n", into: "income.note")
        snap("17-money-in")
        tap("income.save")
        let received = element("income.received")
        XCTAssertTrue(received.waitForExistence(timeout: 10), "The Money in card is missing")
        XCTAssertTrue(received.label.contains("2,000"), "Money in this month reads: \(received.label)")
        XCTAssertTrue(element("income.Paycheck").exists, "The paycheck isn't in today's list")
        snap("18-home-income")

        // Import a PDF receipt, an order email and a bank CSV in one go.
        if ProcessInfo.processInfo.environment["IMPORT_FIXTURES"] != nil {
            tap("home.import")
            let headline = element("import.headline")
            let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'I read'"), object: headline)
            let readOK = XCTWaiter().wait(for: [done], timeout: 60) == .completed
            snap("07-import")
            XCTAssertTrue(readOK, "Import said: \(headline.label)")
            for amount in ["40.61", "30.68", "23.17", "38.60"] {
                let field = app.textFields.matching(NSPredicate(format: "value == %@", amount)).firstMatch
                XCTAssertTrue(field.exists, "Missing imported amount \(amount). Import said: \(headline.label)")
            }
            XCTAssertFalse(app.textFields.matching(NSPredicate(format: "value == '2150.00'")).firstMatch.exists,
                           "The paycheck was read as a spend")
            tap("import.save")
            dismissCelebrations()

            tap("home.settings")
            XCTAssertTrue(element("settings.syncStatus").waitForExistence(timeout: 10))
            snap("13-settings-sync")
            app.buttons["Done"].firstMatch.tap()
        }

        app.tabBars.buttons["Activity"].tap()
        snap("08-activity")

        // Export the spends as an Excel workbook (the test also keeps a CSV copy).
        tap("activity.export")
        let made = element("export.share").waitForExistence(timeout: 20)
        snap("12-export")
        XCTAssertTrue(made, "The export file wasn't made")
        app.buttons["Done"].firstMatch.tap()

        app.tabBars.buttons["Jars"].tap()
        tap("jars.new")
        type("Japan trip\n", into: "goal.name")
        tap("emoji.✈️")
        type("1500", into: "goal.target")
        tap("goal.save")
        tap("jar.Japan trip")
        tap("jar.add")
        keys("320")
        tap("deposit.save")
        dismissCelebrations(snapFirstAs: "10-badge")
        snap("09-jar")

        app.tabBars.buttons["Trophies"].tap()
        snap("11-trophies")
    }
}
