import Foundation
import ProviderFirewall
import SwiftUI
import Testing
@testable import PluginFirewallDashboard

/// 菜单栏弹窗头部：防火墙状态指示与启停按钮配件。
@MainActor
@Suite("菜单栏弹窗头部")
struct MenuBarPopoverHeaderTests {

    @Test("配件可由防火墙提供者构造")
    func accessoryConstructsFromProvider() {
        let accessory = FirewallHeaderAccessory(firewall: FakeFirewallProvider())
        _ = accessory
    }
}

/// 防火墙能力假实现。
@MainActor
final class FakeFirewallProvider: FirewallProviding {
    var snapshot: FirewallSnapshot { FirewallSnapshot(state: .stopped) }
    func refresh() async {}
    func installSystemExtension() async {}
    func installFilter() async throws {}
    func start() async throws {}
    func stop() async throws {}
    func repairFilter() async throws {}
    func observe() -> AsyncStream<FirewallSnapshot> {
        AsyncStream { $0.finish() }
    }
}
