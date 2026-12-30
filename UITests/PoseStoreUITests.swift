import XCTest

final class PoseStoreUITests: XCTestCase {
    func testNavigation() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["chooseIPA"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Esplora"].tap()
        XCTAssertTrue(app.navigationBars["Esplora"].waitForExistence(timeout: 4))
        app.tabBars.buttons["Catalogo"].tap()
        XCTAssertTrue(app.buttons["importCatalog"].waitForExistence(timeout: 4))
        app.tabBars.buttons["Scadenze"].tap()
        XCTAssertTrue(app.navigationBars["Scadenze"].waitForExistence(timeout: 4))
        app.buttons["Configura azioni su iPhone"].tap()
        XCTAssertTrue(app.navigationBars["Azioni su iPhone"].waitForExistence(timeout: 4))
        app.tabBars.buttons["Impostazioni"].tap()
        XCTAssertTrue(app.staticTexts["EnricoPos"].waitForExistence(timeout: 4))
        app.buttons["Scuro"].tap()
        app.tabBars.buttons["Libreria"].tap()
        XCTAssertTrue(app.buttons["chooseIPA"].waitForExistence(timeout: 4))
    }
}
