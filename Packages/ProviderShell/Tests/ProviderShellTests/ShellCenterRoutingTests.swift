import Foundation
import XCTest
@testable import ProviderShell

/// ShellCenter 的窗口路由：设置深链记录、窗口分发与请求工厂。
///
/// 既有 `ShellCenterTests` 覆盖 `requestOpen` 的回调转发；本文件覆盖
/// `openSettings` / `openWindow` 这层「插件侧便捷路由」到宿主请求的翻译。
@MainActor
final class ShellCenterRoutingTests: XCTestCase {

    private func makeCenter() -> (ShellCenter, WindowRequest?) {
        let center = ShellCenter()
        var forwarded: WindowRequest?
        center.onRequestOpen = { forwarded = $0 }
        return (center, forwarded)
    }

    // MARK: - openSettings 深链

    /// 带入口 ID 的深链在打开前写入 lastSettingsEntryID，并翻译为设置窗口请求。
    func testOpenSettingsRecordsDeepLinkEntryIDAndForwardsRequest() {
        let (center, _) = makeCenter()

        center.openSettings(SettingsOpenRequest(entryID: "database"))

        XCTAssertEqual(center.lastSettingsEntryID, "database")
        XCTAssertEqual(center.lastWindowRequest?.windowID, ShellWindowID.settings)
        XCTAssertEqual(center.lastWindowRequest?.title, ShellWindowTitle.settings)
        XCTAssertEqual(center.lastWindowRequest?.entryID, "database")
    }

    /// 无入口的 openSettings 不覆盖既有深链（沿用当前选中项）。
    func testOpenSettingsWithoutEntryIDKeepsPreviousDeepLink() {
        let (center, _) = makeCenter()
        center.openSettings(SettingsOpenRequest(entryID: "database"))

        center.openSettings(SettingsOpenRequest(entryID: nil))

        XCTAssertEqual(center.lastSettingsEntryID, "database", "nil 深链不应清除已记录的入口")
        XCTAssertEqual(center.lastWindowRequest?.entryID, nil, "本次请求本身不带深链参数")
    }

    /// openSettings 转发请求给宿主回调。
    func testOpenSettingsForwardsRequestToHostCallback() throws {
        let (center, _) = makeCenter()

        center.openSettings(entryID: "store")

        let forwarded = try XCTUnwrap(center.lastWindowRequest)
        XCTAssertEqual(forwarded, WindowRequest.settings(entryID: "store"))
    }

    // MARK: - openWindow 分发

    /// settings 窗口 ID 走 openSettings 分支（记录深链入口）。
    func testOpenWindowWithSettingsIDDelegatesToOpenSettings() {
        let (center, _) = makeCenter()

        center.openWindow(windowID: ShellWindowID.settings, entryID: "general")

        XCTAssertEqual(center.lastSettingsEntryID, "general")
        XCTAssertEqual(center.lastWindowRequest?.windowID, ShellWindowID.settings)
    }

    /// 非 settings 窗口 ID 走插件窗口分支：标题为插件窗口，深链原样携带，
    /// 且不触碰设置深链记录。
    func testOpenWindowWithOtherIDUsesPluginWindowTitle() {
        let (center, _) = makeCenter()
        center.openSettings(entryID: "database")

        center.openWindow(windowID: "plugin-window", entryID: "store-overview")

        XCTAssertEqual(center.lastWindowRequest?.windowID, "plugin-window")
        XCTAssertEqual(center.lastWindowRequest?.title, ShellWindowTitle.plugin)
        XCTAssertEqual(center.lastWindowRequest?.entryID, "store-overview")
        XCTAssertEqual(center.lastSettingsEntryID, "database", "插件窗口不应触碰设置深链")
    }

    // MARK: - WindowRequest 工厂

    /// settings 工厂生成设置窗口请求；entryID 默认为 nil。
    func testSettingsWindowRequestFactory() {
        XCTAssertEqual(
            WindowRequest.settings(),
            WindowRequest(windowID: ShellWindowID.settings, title: ShellWindowTitle.settings, entryID: nil)
        )
        XCTAssertEqual(WindowRequest.settings(entryID: "store").entryID, "store")
    }

    // MARK: - requestOpen 回调转发

    /// requestOpen 同时记录请求并转发给宿主回调。
    func testRequestOpenRecordsAndForwardsToHostCallback() throws {
        let (center, _) = makeCenter()
        let request = WindowRequest(windowID: "welcome", title: "Welcome")

        center.requestOpen(request)

        XCTAssertEqual(center.lastWindowRequest, request)
    }
}
