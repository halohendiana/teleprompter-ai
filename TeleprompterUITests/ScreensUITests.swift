import XCTest

final class ScreensUITests: XCTestCase {
    private let script = """
    Halo semuanya, selamat datang kembali di channel saya. Hari ini kita akan membahas cara membuat video yang menarik hanya dengan iPhone.

    Pertama, siapkan naskah yang singkat dan jelas. Kedua, pastikan pencahayaan cukup terang. Ketiga, bicaralah dengan tenang seperti sedang mengobrol dengan teman.

    Kalau video ini bermanfaat, jangan lupa bagikan ke teman kalian.
    """

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(script: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UITEST_SCRIPT": script, "UITEST_MODE": "steady"]
        app.launch()
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func allowPermissions() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 {
            let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK', 'Izinkan'}")).firstMatch
            guard allow.waitForExistence(timeout: 4) else { return }
            allow.tap()
        }
    }

    private func currentWord(_ element: XCUIElement) -> Int {
        Int((element.value as? String ?? "").filter(\.isNumber)) ?? 0
    }

    func testPasteFillsScript() {
        UIPasteboard.general.string = "Naskah dari papan klip"
        let app = launch(script: "")
        XCTAssertFalse(app.buttons["open-studio"].isEnabled)
        app.descendants(matching: .any)["paste"].firstMatch.tap()
        allowPermissions()
        let filled = NSPredicate(format: "value CONTAINS 'Naskah dari papan klip'")
        expectation(for: filled, evaluatedWith: app.textViews["script"])
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.buttons["open-studio"].isEnabled)
    }

    func testStudioInPortraitAndLandscape() {
        let app = launch(script: script)
        capture("1-naskah")
        app.buttons["open-studio"].tap()
        allowPermissions()
        let prompter = app.descendants(matching: .any)["prompter"].firstMatch
        XCTAssertTrue(prompter.waitForExistence(timeout: 5))
        app.buttons["Jalankan teks"].tap()
        sleep(3)
        let first = currentWord(prompter)
        XCTAssertGreaterThan(first, 2)
        capture("2-potret")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCTAssertGreaterThan(prompter.frame.width, prompter.frame.height)
        XCTAssertGreaterThan(currentWord(prompter), first)
        capture("3-lanskap")

        for _ in 0..<8 { app.buttons["Perbesar teks"].tap() }
        capture("4-lanskap-teks-besar")
        app.buttons["Tutup"].tap()
        XCTAssertTrue(app.buttons["open-studio"].waitForExistence(timeout: 5))
    }

    func testFloatingWindowScreen() {
        let app = launch(script: script)
        app.buttons["open-floating"].tap()
        allowPermissions()
        app.buttons["Mulai"].tap()
        XCTAssertTrue(app.buttons["Jeda"].waitForExistence(timeout: 5))
        sleep(3)
        capture("5-melayang")
        let float = app.buttons["Layangkan"]
        if float.isEnabled {
            float.tap()
            sleep(3)
            XCUIDevice.shared.press(.home)
            sleep(3)
            capture("6-di-atas-layar-utama")
        }
    }
}
