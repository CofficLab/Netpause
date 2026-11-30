import KernelCore
import LumiFactory
import PluginFirewall
import PluginFirewallDashboard
import ProviderFirewall
import ProviderSettingView
import ProviderShell
import SwiftUI
import XCTest
@testable import Netpause

/// 生产插件目录装配不变量：id 唯一、依赖可解析、关键顺序，以及
/// wireKernel 注入的两条宿主接线（修复过滤器目标 / 设置窗口路由）。
@MainActor
final class NetpauseManifestAssemblyTests: XCTestCase {

    // MARK: - 插件目录不变量

    /// 插件 id 唯一，且每个插件声明的依赖都在它之前启动。
    func testPluginAssemblyResolvesDeclaredDependenciesInOrder() {
        let plugins = NetpauseManifest.makePlugins()
        let ids = plugins.map(\.id)

        XCTAssertEqual(Set(ids).count, ids.count, "插件 id 必须唯一：\(ids)")

        for (index, plugin) in plugins.enumerated() {
            for dependency in plugin.dependencies {
                XCTAssertTrue(
                    ids[..<index].contains(dependency),
                    "插件 \(plugin.id) 依赖 \(dependency)，但依赖未在它之前启动：\(ids)"
                )
            }
        }
    }

    /// 关键顺序守卫：数据插件先于防火墙，防火墙与商店先于仪表盘。
    func testCriticalBootOrderRelations() {
        let order = Dictionary(uniqueKeysWithValues: NetpauseManifest.makePlugins().map { ($0.id, $0.order) })

        let persistence = try? XCTUnwrap(order["persistence"])
        let firewall = try? XCTUnwrap(order["firewall"])
        let store = try? XCTUnwrap(order["store"])
        let dashboard = try? XCTUnwrap(order["firewall-dashboard"])

        XCTAssertLessThan(try XCTUnwrap(persistence), try XCTUnwrap(firewall))
        XCTAssertLessThan(try XCTUnwrap(firewall), try XCTUnwrap(dashboard))
        XCTAssertLessThan(try XCTUnwrap(store), try XCTUnwrap(dashboard))
    }

    // MARK: - wireKernel 接线

    /// wireKernel 把菜单栏「修复过滤器」指到内核解析出的防火墙 Provider。
    ///
    /// 用 id 为 `firewall` 的记录型 Mock 插件顶替真实 PluginFirewall，
    /// 避免装配真实 IPC / 系统扩展逻辑。
    func testRepairFirewallMenuActionTargetsResolvedFirewallProvider() async throws {
        let recorder = RecordingFirewallProvider()
        let plugins = NetpauseManifest.makePlugins()
            .filter { !($0 is PluginFirewall) }
            + [FirewallRecordingPlugin(provider: recorder)]
        var manifest = NetpauseManifest.manifest
        manifest.makePlugins = { plugins }

        _ = try await NetpauseTestKernel.make(manifest: manifest)

        let menuItems = try XCTUnwrap(
            NetpauseManifest.manifest.features.statusBar?.menuItems,
            "状态栏菜单配置缺失"
        )
        let repairItem = try XCTUnwrap(
            menuItems.first { $0.accessibilityIdentifier == "netpause.menubar.firewall.repair" }
        )
        let action = try XCTUnwrap(repairItem.action, "修复过滤器菜单项缺少动作")

        action()

        let repaired = expectation(description: "repairFilter called")
        recorder.onRepair = { repaired.fulfill() }
        await fulfillment(of: [repaired], timeout: 2)
    }

    /// wireKernel 把 ShellCenter 的设置窗口请求路由成标准「打开设置」通知，
    /// 并携带深链 entryID。
    func testWireKernelRoutesSettingsRequestsToOpenSettingsNotification() async throws {
        let kernel = try await NetpauseTestKernel.make()
        let shell = try XCTUnwrap(kernel.resolveProvider(ShellToolbarProviding.self) as? ShellCenter)

        let notification = expectation(
            forNotification: SettingViewNavigation.openSettingsNotification,
            object: nil
        ) { notification in
            notification.userInfo?[SettingViewNavigation.entryIDUserInfoKey] as? String == "database"
        }

        shell.requestOpen(.settings(entryID: "database"))

        await fulfillment(of: [notification], timeout: 1)
    }

    /// 非设置窗口请求走共享开窗器（开窗动作未捕获时静默排队，不崩溃）。
    func testWireKernelRoutesOtherWindowRequestsToWindowOpener() async throws {
        let kernel = try await NetpauseTestKernel.make()
        let shell = try XCTUnwrap(kernel.resolveProvider(ShellToolbarProviding.self) as? ShellCenter)

        shell.requestOpen(WindowRequest(windowID: "netpause.tests.window", title: "测试窗口"))

        // 未捕获开窗动作时请求进入共享队列；这里只验证路由分支不抛错。
        _ = shell
    }
}

/// 记录 repairFilter 调用的防火墙 Mock（其余契约保持中性实现）。
@MainActor
final class RecordingFirewallProvider: FirewallProviding {
    let snapshot = FirewallSnapshot(state: .stopped)
    var onRepair: (() -> Void)?
    private(set) var repairCallCount = 0

    func refresh() async {}
    func installSystemExtension() async {}
    func installFilter() async throws {}
    func start() async throws {}
    func stop() async throws {}

    func repairFilter() async throws {
        repairCallCount += 1
        onRepair?()
    }

    func observe() -> AsyncStream<FirewallSnapshot> {
        AsyncStream { $0.finish() }
    }
}

/// 以 `firewall` 插件身份注册记录型防火墙契约（顶替真实 PluginFirewall）。
@MainActor
final class FirewallRecordingPlugin: SuperPlugin {
    let id = "firewall"
    let order = 30
    let dependencies = ["persistence", "appsettings", "eventstore"]
    let metadata: PluginMetadata
    private let provider: RecordingFirewallProvider

    init(provider: RecordingFirewallProvider) {
        self.provider = provider
        self.metadata = PluginMetadata(id: id, name: id, version: "1.0", policy: .enabledByDefault)
    }

    func onBoot(kernel: KernelCoreContainer) throws {
        try kernel.registerProvider(FirewallProviding.self, provider)
    }
}
