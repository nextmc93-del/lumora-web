import XCTest

/// Prova dell'app vera nel simulatore: primo avvio con download, menu, uscita in background e ritorno, secondo avvio.
final class AvvioTests: XCTestCase {
    private func foto(_ nome: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = nome; a.lifetime = .keepAlways; add(a)
    }
    func testAvvio() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launch()
        sleep(2); foto("01_download")
        for i in 0..<8 { sleep(15); foto("02_avvio_\(i)") }
        XCUIDevice.shared.press(.home); sleep(4)
        app.activate(); sleep(4); foto("03_ritorno")
        app.terminate()
        app.launch()
        for i in 0..<4 { sleep(12); foto("04_secondo_\(i)") }
        XCTAssertEqual(app.state, .runningForeground)
    }
}
