@testable import NotchBar
import XCTest

final class NotificationActionsTests: XCTestCase {
    private let meeting = URL(string: "https://meet.google.com/abc-defg-hij")!

    func test_joinURL_readsBackTheLinkStoredOnTheNotification() {
        let userInfo = NotificationActions.userInfo(joinURL: meeting)

        XCTAssertEqual(
            NotificationActions.joinURL(actionIdentifier: NotificationActions.joinAction, userInfo: userInfo),
            meeting
        )
    }

    func test_joinURL_isNil_forAClickOnTheNotificationItself() {
        let userInfo = NotificationActions.userInfo(joinURL: meeting)

        XCTAssertNil(NotificationActions.joinURL(
            actionIdentifier: "com.apple.UNNotificationDefaultActionIdentifier",
            userInfo: userInfo
        ))
    }

    func test_joinURL_isNil_whenTheNotificationCarriesNoLink() {
        XCTAssertNil(NotificationActions.joinURL(actionIdentifier: NotificationActions.joinAction, userInfo: [:]))
    }

    func test_joinURL_opensNothingButHTTPS() {
        let userInfo = [NotificationActions.joinURLKey: "file:///Applications/Calculator.app"]

        XCTAssertNil(NotificationActions.joinURL(actionIdentifier: NotificationActions.joinAction, userInfo: userInfo))
    }
}
