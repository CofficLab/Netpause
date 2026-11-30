import XCTest
import LumiFactory
import ProviderShell
@testable import Netpause

/// 欢迎窗口路由：版本触发幂等、通知触发与开窗接缝。
@MainActor
final class NetpauseWelcomeRouterTests: XCTestCase {

    private var router: NetpauseWelcomeRouter!
    private var openedWindowIDs: [String]!
    private var shouldShow = false

    override func setUp() {
        super.setUp()
        openedWindowIDs = []
        shouldShow = false
        router = NetpauseWelcomeRouter()
        router.shouldShowWelcome = { [weak self] in self?.shouldShow ?? false }
        router.openWindowHandler = { [weak self] id in self?.openedWindowIDs.append(id) }
    }

    override func tearDown() {
        router = nil
        super.tearDown()
    }

    // MARK: - checkVersionOnce

    /// 首次安装 / 重要升级：checkVersionOnce 打开欢迎窗。
    func testCheckVersionOnceOpensWelcomeWhenSignificant() {
        shouldShow = true

        router.checkVersionOnce()

        XCTAssertEqual(openedWindowIDs, [ShellWindowID.welcome])
    }

    /// 非重要升级：不开窗。
    func testCheckVersionOnceSkipsWhenNotSignificant() {
        shouldShow = false

        router.checkVersionOnce()

        XCTAssertTrue(openedWindowIDs.isEmpty)
    }

    /// 幂等：无论判定结果如何，checkVersionOnce 只生效一次。
    func testCheckVersionOnceIsIdempotent() {
        shouldShow = true
        router.checkVersionOnce()

        shouldShow = false
        router.checkVersionOnce()

        XCTAssertEqual(openedWindowIDs, [ShellWindowID.welcome], "第二次调用不应重复开窗")
    }

    // MARK: - 插件通知触发

    /// `.shouldOpenWelcomeWindow` 通知（插件主动请求）打开欢迎窗。
    ///
    /// 订阅经 `receive(on: RunLoop.main)` 投递，用 expectation 等待主运行泵。
    func testNotificationOpensWelcomeWindow() {
        let delivered = expectation(description: "welcome window opened via notification")
        router.openWindowHandler = { [weak self] id in
            self?.openedWindowIDs.append(id)
            delivered.fulfill()
        }

        NotificationCenter.default.post(name: .shouldOpenWelcomeWindow, object: nil)
        wait(for: [delivered], timeout: 2)

        XCTAssertEqual(openedWindowIDs, [ShellWindowID.welcome])
    }

    /// 通知触发不受 checkVersionOnce 的幂等标记影响（两条触发来源独立）。
    func testNotificationStillOpensAfterVersionCheckRan() {
        shouldShow = false
        router.checkVersionOnce()
        XCTAssertTrue(openedWindowIDs.isEmpty)

        let delivered = expectation(description: "welcome window opened via notification")
        router.openWindowHandler = { [weak self] id in
            self?.openedWindowIDs.append(id)
            delivered.fulfill()
        }
        NotificationCenter.default.post(name: .shouldOpenWelcomeWindow, object: nil)
        wait(for: [delivered], timeout: 2)

        XCTAssertEqual(openedWindowIDs, [ShellWindowID.welcome])
    }
}
