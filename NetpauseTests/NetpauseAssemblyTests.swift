import XCTest
import LumiUI
@testable import Netpause

/// 宿主装配单例：产品默认外观与共享 UI 状态。
@MainActor
final class NetpauseAssemblyTests: XCTestCase {

    /// prepareChromeTheme 安装兜底外壳主题并设置默认 UI 主题
    /// （主题 Provider 就绪前加载页 / 欢迎窗的外观）。
    func testPrepareChromeThemeInstallsFallbackAppearance() {
        NetpauseAssembly.prepareChromeTheme()

        XCTAssertTrue(
            ChromeThemes.current is LumiFallbackChromeTheme,
            "外壳主题应回落到 LumiFallbackChromeTheme，实际为 \(type(of: ChromeThemes.current))"
        )
        XCTAssertTrue(
            currentTheme is LumiDefaultTheme,
            "UI 主题应设置 LumiDefaultTheme，实际为 \(type(of: currentTheme))"
        )
    }

    /// 共享 UI 状态为进程级单例：多次访问同一实例。
    func testSharedUIStateIsStableAcrossAccess() {
        XCTAssertTrue(NetpauseAssembly.ui === NetpauseAssembly.ui)
        XCTAssertTrue(NetpauseAssembly.appProvider === NetpauseAssembly.appProvider)
        XCTAssertTrue(NetpauseAssembly.welcomeRouter === NetpauseAssembly.welcomeRouter)
    }

    /// 会话起始时间在装配时固定（事件统计的会话语义）。
    func testSessionStartDateIsNearAssemblyTime() {
        XCTAssertLessThanOrEqual(NetpauseAssembly.sessionStartDate.timeIntervalSinceNow, 60)
    }
}
