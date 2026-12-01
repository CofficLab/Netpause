import LumiUI
import ProviderFirewall
import ProviderShell
import SwiftUI

/// 菜单栏弹窗的主界面：筛选、应用列表与事件详情。
///
/// 防火墙状态指示与启停按钮已上移到共享头部右侧（`FirewallHeaderAccessory`，
/// 由 `HostStatusBarConfiguration.headerAccessory` 挂载），这里只渲染内容区；
/// 状态栏状态与全部操作在头部呈现，避免弹窗里出现重复的状态行。
struct FirewallMenuBarPopoverView: View {
    let firewall: any FirewallProviding

    @EnvironmentObject private var shell: ShellCenter
    @StateObject private var toastPresenter = ToastPresenter()

    init(firewall: any FirewallProviding) {
        self.firewall = firewall
    }

    var body: some View {
        VStack(spacing: 8) {
            ContentView()
        }
        // 水平内边距只作用于内容区；应用列表在 ContentView 里抵消，
        // 与 Lumi 的菜单栏弹窗一样通栏。
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("netpause.menubar.firewall")
        .overlay(alignment: .bottom) {
            // 操作反馈（规则变更、导出结果、失败原因）在弹窗内直接可见。
            MenuBarToastOverlay(presenter: toastPresenter)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
        }
        .task {
            await toastPresenter.observe(shell.observeToasts())
        }
    }
}
