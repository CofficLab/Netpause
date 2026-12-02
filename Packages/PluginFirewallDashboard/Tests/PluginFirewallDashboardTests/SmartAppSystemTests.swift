import Foundation
import Testing
@testable import PluginFirewallDashboard

/// 系统应用目录（`SmartApp.allSystemApps`）与查找逻辑测试。
@Suite("SmartApp 系统应用")
struct SmartAppSystemTests {

    @Test("系统应用目录非空、id 唯一且全部标记为系统应用")
    func systemCatalogInvariants() {
        let apps = SmartApp.allSystemApps
        #expect(!apps.isEmpty)

        let ids = apps.map(\.id)
        #expect(Set(ids).count == ids.count, "系统应用 id 必须唯一，否则列表 key 会冲突")

        for app in apps {
            #expect(app.isSystemApp, "目录内所有条目都应标记为系统应用：\(app.id)")
            #expect(!app.id.isEmpty)
            #expect(!app.name.isEmpty)
        }
    }

    @Test("所有系统进程都有简介")
    func systemAppsHaveSummary() {
        for app in SmartApp.allSystemApps {
            #expect(app.summary != nil, "系统进程应提供简介：\(app.id) (\(app.name))")
            #expect(!app.summary!.isEmpty, "系统进程简介不应为空：\(app.id)")
        }
    }

    @Test("系统应用 id 采用 Apple 标识：无 Bundle 进程用 '.' 前缀，带 Bundle 的用 com.apple.*")
    func systemIdsUseAppleIdentifierConvention() {
        for app in SmartApp.allSystemApps {
            let conforms = app.id.hasPrefix(".") || app.id.hasPrefix("com.apple.")
            #expect(conforms, "系统应用 id 应为 '.' 前缀或 com.apple.*：\(app.id)")
        }
    }

    @Test("identityservicesd 收录为隐藏系统应用")
    func identityServicesHidden() throws {
        let app = try #require(SmartApp.getSystemApp("com.apple.identityservicesd"))
        #expect(app.isSystemApp)
        #expect(app.hidden, "身份服务守护进程不应出现在常规列表")
    }

    @Test("SimulatorTrampoline 收录为隐藏系统应用")
    func simulatorTrampolineHidden() throws {
        let app = try #require(SmartApp.getSystemApp("com.apple.CoreSimulator.SimulatorTrampoline"))
        #expect(app.isSystemApp)
        #expect(app.hidden, "模拟器辅助服务不应出现在常规列表")
    }

    @Test("CoreSimulator 辅助进程全部收录为隐藏系统应用", arguments: [
        "com.apple.CoreSimulator.CoreSimulatorService",
        "com.apple.CoreSimulator.SimLaunchHost-arm64",
        "com.apple.CoreSimulator.SimLaunchHost-x86",
        "com.apple.CoreSimulator.simdiskimaged",
    ])
    func coreSimulatorHelpersHidden(id: String) throws {
        let app = try #require(SmartApp.getSystemApp(id))
        #expect(app.isSystemApp)
        #expect(app.hidden, "模拟器辅助进程不应出现在常规列表：\(id)")
    }

    @Test("getSystemApp 命中已知 id")
    func getSystemAppKnown() throws {
        let known = try #require(SmartApp.allSystemApps.first)
        let found = SmartApp.getSystemApp(known.id)
        let app = try #require(found)
        #expect(app == known)
        #expect(app.isSystemApp)
    }

    @Test("getSystemApp 对未收录但以点开头的 id 回退为隐藏的未知系统应用")
    func getSystemAppUnknownDotted() throws {
        let app = try #require(SmartApp.getSystemApp(".com.not.registered.agent"))
        #expect(app.id == ".com.not.registered.agent")
        #expect(app.name == "Unknown System App")
        #expect(app.isSystemApp)
        #expect(app.hidden, "未知系统应用应隐藏，不进入常规列表")
    }

    @Test("getSystemApp 对不以点开头的未知 id 返回 nil")
    func getSystemAppUnknownPlainReturnsNil() {
        // 非系统 id 应交由调用方走 unknownApp 分支，而不是伪造系统应用。
        #expect(SmartApp.getSystemApp("com.some.thirdparty.app") == nil)
        #expect(SmartApp.getSystemApp("") == nil)
    }

    @Test("samples 与系统应用目录一致")
    func samplesMirrorSystemApps() {
        #expect(SmartApp.samples == SmartApp.allSystemApps)
    }
}
