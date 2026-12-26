import XCTest

final class LaunchSmokeTests: XCTestCase {
    func testApplicationLaunchesIntoForeground() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
    }
}
