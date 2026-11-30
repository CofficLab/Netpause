import XCTest
@testable import Netpause

/// 版本服务：版本解析、重要升级判定与「是否展示欢迎窗」状态机。
///
/// 用独立 UserDefaults suite 隔离，不触碰用户真实偏好。
final class NetpauseVersionServiceTests: XCTestCase {

    private let suiteName = "NetpauseVersionServiceTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: - parseVersion

    private func assertParsed(
        _ version: String,
        major: Int, minor: Int, patch: Int,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let parsed = VersionService().parseVersion(version)
        XCTAssertEqual(parsed.major, major, "major of \(version)", file: file, line: line)
        XCTAssertEqual(parsed.minor, minor, "minor of \(version)", file: file, line: line)
        XCTAssertEqual(parsed.patch, patch, "patch of \(version)", file: file, line: line)
    }

    func testParseVersionWithFullSemver() {
        assertParsed("3.4.0", major: 3, minor: 4, patch: 0)
    }

    func testParseVersionPadsMissingComponentsWithZero() {
        assertParsed("3.4", major: 3, minor: 4, patch: 0)
        assertParsed("3", major: 3, minor: 0, patch: 0)
    }

    /// 非整数组件被丢弃而不是整体清零：纯字母段归零，"v3.4" 只剩 "4"。
    func testParseVersionWithMalformedInput() {
        assertParsed("", major: 0, minor: 0, patch: 0)
        assertParsed("a.b.c", major: 0, minor: 0, patch: 0)
        assertParsed("v3.4", major: 4, minor: 0, patch: 0)
    }

    /// 超出三段的输入取前三段。
    func testParseVersionIgnoresExtraComponents() {
        assertParsed("3.4.0.5", major: 3, minor: 4, patch: 0)
    }

    // MARK: - isSignificantVersionUpdate

    func testMajorBumpIsSignificant() {
        XCTAssertTrue(VersionService().isSignificantVersionUpdate(from: "2.9.9", to: "3.0.0"))
    }

    func testMinorBumpIsSignificant() {
        XCTAssertTrue(VersionService().isSignificantVersionUpdate(from: "3.3.9", to: "3.4.0"))
    }

    func testPatchBumpIsNotSignificant() {
        XCTAssertFalse(VersionService().isSignificantVersionUpdate(from: "3.4.0", to: "3.4.1"))
        // 两位数 patch：3.3.9 → 3.3.10 仍是 patch 级别（minor 不变）。
        XCTAssertFalse(VersionService().isSignificantVersionUpdate(from: "3.3.9", to: "3.3.10"))
    }

    func testSameVersionAndDowngradeAreNotSignificant() {
        XCTAssertFalse(VersionService().isSignificantVersionUpdate(from: "3.4.0", to: "3.4.0"))
        XCTAssertFalse(VersionService().isSignificantVersionUpdate(from: "4.0.0", to: "3.9.9"))
    }

    // MARK: - shouldShowWelcomeWindow（状态机）

    /// 首次安装：无历史版本时展示，并记录当前版本。
    func testFirstInstallShowsWelcomeAndRecordsVersion() {
        let service = VersionService(defaults: defaults)

        XCTAssertTrue(service.shouldShowWelcomeWindow())
        XCTAssertEqual(defaults.string(forKey: "lastShownWelcomeVersion"), service.getCurrentAppVersion())
    }

    /// 同版本二次启动（patch 内重启）不展示。
    func testSameVersionRelaunchDoesNotShowWelcome() {
        let service = VersionService(defaults: defaults)
        XCTAssertTrue(service.shouldShowWelcomeWindow(), "首次应展示")
        XCTAssertFalse(VersionService(defaults: defaults).shouldShowWelcomeWindow(), "记录版本后同版本不再展示")
    }

    /// 存量用户从旧 minor 升级到当前版本：展示，并把记录推进到当前版本。
    func testUpgradeFromOlderMinorShowsWelcomeAndUpdatesRecord() {
        defaults.set("3.3.0", forKey: "lastShownWelcomeVersion")

        let service = VersionService(defaults: defaults)
        XCTAssertTrue(service.shouldShowWelcomeWindow(), "3.3.0 → \(service.getCurrentAppVersion()) 应视为重要更新")
        XCTAssertEqual(defaults.string(forKey: "lastShownWelcomeVersion"), service.getCurrentAppVersion())
    }

    /// 空字符串历史记录视同首次安装。
    func testEmptyStoredVersionBehavesLikeFirstInstall() {
        defaults.set("", forKey: "lastShownWelcomeVersion")

        XCTAssertTrue(VersionService(defaults: defaults).shouldShowWelcomeWindow())
    }

    // MARK: - getCurrentAppVersion

    /// hosted 单测运行在 Netpause.app 里，版本号来自真实 Bundle 且可解析。
    func testCurrentAppVersionIsParseable() {
        let version = VersionService().getCurrentAppVersion()

        XCTAssertFalse(version.isEmpty)
        XCTAssertGreaterThan(VersionService().parseVersion(version).major, 0, "版本号应形如 x.y.z：\(version)")
    }
}
